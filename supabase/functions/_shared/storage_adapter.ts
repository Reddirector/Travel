// Travel — StorageAdapter Seam (Cloudflare R2 S3-compatible implementation)
// Runtime: Supabase Edge Functions (Deno)
// Swap provider (e.g., R2 -> Backblaze B2) by changing env vars or adapter impl.

import {
  AbortMultipartUploadCommand,
  CompleteMultipartUploadCommand,
  CreateMultipartUploadCommand,
  DeleteObjectsCommand,
  HeadObjectCommand,
  PutObjectCommand,
  GetObjectCommand,
  S3Client,
  UploadPartCommand,
} from "npm:@aws-sdk/client-s3@3.700.0";
import { getSignedUrl } from "npm:@aws-sdk/s3-request-presigner@3.700.0";

export const MAX_SIGNED_URL_TTL_SECONDS = 900; // 15 min hard cap (NFR-04)
export const MIN_MULTIPART_BYTES = 5 * 1024 * 1024; // R2 requires >= 5 MiB per part

export interface SignedUrl {
  url: string;
  expiresAt: string;
}

export interface CompletedPart {
  partNumber: number;
  eTag: string;
}

export interface StorageAdapter {
  signUpload(key: string, contentType: string, sizeBytes: number, ttlSeconds?: number): Promise<SignedUrl>;
  signDownload(key: string, ttlSeconds?: number): Promise<SignedUrl>;
  headSizeBytes(key: string): Promise<number>;
  deleteObjects(keys: string[]): Promise<void>;

  // Multipart API (for videos > 10 MB; recommended chunk size 8-10 MB)
  initMultipart(key: string, contentType: string): Promise<{ uploadId: string }>;
  signPartUpload(key: string, uploadId: string, partNumber: number, ttlSeconds?: number): Promise<SignedUrl>;
  completeMultipart(key: string, uploadId: string, parts: CompletedPart[]): Promise<void>;
  abortMultipart(key: string, uploadId: string): Promise<void>;
}

function clampTtl(ttlSeconds: number): number {
  if (ttlSeconds <= 0 || ttlSeconds > MAX_SIGNED_URL_TTL_SECONDS) {
    throw new Error(`Signed URL TTL must be between 1 and ${MAX_SIGNED_URL_TTL_SECONDS} seconds`);
  }
  return ttlSeconds;
}

function assertValidKey(key: string): void {
  if (!key.startsWith("folders/") || key.includes("..")) {
    throw new Error("Invalid object key");
  }
}

export class R2StorageAdapter implements StorageAdapter {
  private readonly client: S3Client;
  private readonly bucket: string;

  constructor(cfg: { accountId: string; accessKeyId: string; secretAccessKey: string; bucket: string }) {
    this.bucket = cfg.bucket;
    this.client = new S3Client({
      region: "auto",
      endpoint: `https://${cfg.accountId}.r2.cloudflarestorage.com`,
      credentials: {
        accessKeyId: cfg.accessKeyId,
        secretAccessKey: cfg.secretAccessKey,
      },
    });
  }

  static fromEnv(): R2StorageAdapter {
    const accountId = Deno.env.get("R2_ACCOUNT_ID");
    const accessKeyId = Deno.env.get("R2_ACCESS_KEY_ID");
    const secretAccessKey = Deno.env.get("R2_SECRET_ACCESS_KEY");
    const bucket = Deno.env.get("R2_BUCKET");
    if (!accountId || !accessKeyId || !secretAccessKey || !bucket) {
      throw new Error("Missing required R2 environment variables");
    }
    return new R2StorageAdapter({ accountId, accessKeyId, secretAccessKey, bucket });
  }

  async signUpload(
    key: string,
    contentType: string,
    sizeBytes: number,
    ttlSeconds = MAX_SIGNED_URL_TTL_SECONDS,
  ): Promise<SignedUrl> {
    assertValidKey(key);
    if (sizeBytes <= 0) throw new Error("sizeBytes must be > 0");
    const ttl = clampTtl(ttlSeconds);
    const cmd = new PutObjectCommand({
      Bucket: this.bucket,
      Key: key,
      ContentType: contentType,
      ContentLength: sizeBytes,
    });
    const url = await getSignedUrl(this.client, cmd, { expiresIn: ttl });
    return { url, expiresAt: new Date(Date.now() + ttl * 1000).toISOString() };
  }

  async signDownload(key: string, ttlSeconds = MAX_SIGNED_URL_TTL_SECONDS): Promise<SignedUrl> {
    assertValidKey(key);
    const ttl = clampTtl(ttlSeconds);
    const cmd = new GetObjectCommand({
      Bucket: this.bucket,
      Key: key,
      ResponseCacheControl: "private, max-age=600",
    });
    const url = await getSignedUrl(this.client, cmd, { expiresIn: ttl });
    return { url, expiresAt: new Date(Date.now() + ttl * 1000).toISOString() };
  }

  async headSizeBytes(key: string): Promise<number> {
    assertValidKey(key);
    const res = await this.client.send(new HeadObjectCommand({ Bucket: this.bucket, Key: key }));
    return res.ContentLength ?? 0;
  }

  async deleteObjects(keys: string[]): Promise<void> {
    if (keys.length === 0) return;
    for (const k of keys) assertValidKey(k);
    await this.client.send(
      new DeleteObjectsCommand({
        Bucket: this.bucket,
        Delete: { Objects: keys.map((Key) => ({ Key })) },
      }),
    );
  }

  async initMultipart(key: string, contentType: string): Promise<{ uploadId: string }> {
    assertValidKey(key);
    const res = await this.client.send(
      new CreateMultipartUploadCommand({
        Bucket: this.bucket,
        Key: key,
        ContentType: contentType,
      }),
    );
    if (!res.UploadId) throw new Error("R2 did not return UploadId");
    return { uploadId: res.UploadId };
  }

  async signPartUpload(
    key: string,
    uploadId: string,
    partNumber: number,
    ttlSeconds = MAX_SIGNED_URL_TTL_SECONDS,
  ): Promise<SignedUrl> {
    assertValidKey(key);
    if (partNumber < 1 || partNumber > 10000) throw new Error("partNumber must be 1..10000");
    const ttl = clampTtl(ttlSeconds);
    const cmd = new UploadPartCommand({
      Bucket: this.bucket,
      Key: key,
      UploadId: uploadId,
      PartNumber: partNumber,
    });
    const url = await getSignedUrl(this.client, cmd, { expiresIn: ttl });
    return { url, expiresAt: new Date(Date.now() + ttl * 1000).toISOString() };
  }

  async completeMultipart(key: string, uploadId: string, parts: CompletedPart[]): Promise<void> {
    assertValidKey(key);
    const sorted = [...parts].sort((a, b) => a.partNumber - b.partNumber);
    await this.client.send(
      new CompleteMultipartUploadCommand({
        Bucket: this.bucket,
        Key: key,
        UploadId: uploadId,
        MultipartUpload: {
          Parts: sorted.map((p) => ({ PartNumber: p.partNumber, ETag: p.eTag })),
        },
      }),
    );
  }

  async abortMultipart(key: string, uploadId: string): Promise<void> {
    assertValidKey(key);
    await this.client.send(
      new AbortMultipartUploadCommand({
        Bucket: this.bucket,
        Key: key,
        UploadId: uploadId,
      }),
    );
  }
}
