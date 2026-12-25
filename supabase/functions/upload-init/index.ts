// Travel — Edge Function: upload-init
// Verifies auth + contributor role + starter video caps (Q5) + dedupe (SHA-256)
// Reserves quota atomically via Postgres RPC (S-03) and returns R2 presigned PUT URLs.

import { createClient } from "npm:@supabase/supabase-js@2.47.0";
import { R2StorageAdapter, MIN_MULTIPART_BYTES } from "../_shared/storage_adapter.ts";

const MAX_VIDEO_BYTES = 15 * 1024 * 1024; // 15 MB free cap (ADR-006)
const MAX_VIDEO_DURATION_MS = 15_000;     // 15 s free cap (ADR-006)
const MULTIPART_THRESHOLD_BYTES = 10 * 1024 * 1024; // 10 MB

interface UploadInitBody {
  folder_id: string;
  client_upload_id: string;
  sha256: string;
  media_type: "photo" | "video";
  content_type: string;
  original_size_bytes: number;
  thumb_size_bytes: number;
  preview_size_bytes?: number;
  duration_ms?: number;
}

const json = (data: unknown, status = 200) =>
  new Response(JSON.stringify(data), {
    status,
    headers: { "Content-Type": "application/json" },
  });

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "METHOD_NOT_ALLOWED" }, 405);

  const authHeader = req.headers.get("Authorization");
  if (!authHeader) return json({ error: "UNAUTHORIZED" }, 401);

  const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

  // User-scoped client enforces auth + RLS
  const userClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authHeader } },
  });
  const { data: { user }, error: authError } = await userClient.auth.getUser();
  if (authError || !user) return json({ error: "UNAUTHORIZED" }, 401);

  let body: UploadInitBody;
  try {
    body = await req.json();
  } catch {
    return json({ error: "INVALID_JSON" }, 400);
  }

  // Validate required fields & Q5 starter video caps
  if (!body.folder_id || !body.client_upload_id || !body.sha256 || !body.content_type) {
    return json({ error: "MISSING_FIELDS" }, 400);
  }
  if (body.original_size_bytes <= 0 || body.thumb_size_bytes <= 0) {
    return json({ error: "INVALID_SIZE" }, 400);
  }
  if (body.media_type === "video") {
    if (body.original_size_bytes > MAX_VIDEO_BYTES) {
      return json({ error: "VIDEO_SIZE_CAP_EXCEEDED", max_bytes: MAX_VIDEO_BYTES }, 400);
    }
    if ((body.duration_ms ?? 0) > MAX_VIDEO_DURATION_MS) {
      return json({ error: "VIDEO_DURATION_CAP_EXCEEDED", max_ms: MAX_VIDEO_DURATION_MS }, 400);
    }
  }

  const adminClient = createClient(supabaseUrl, serviceKey);

  // Deduplication check before reserving quota (FR-10)
  const { data: existing } = await adminClient
    .from("media_items")
    .select("id")
    .eq("folder_id", body.folder_id)
    .eq("sha256", body.sha256)
    .is("deleted_at", null)
    .maybeSingle();

  if (existing) {
    return json({ status: "DUPLICATE_SKIPPED", media_id: existing.id }, 200);
  }

  const totalBytes = body.original_size_bytes + body.thumb_size_bytes + (body.preview_size_bytes ?? 0);

  // Atomic quota check + reservation (S-03: row lock + global 9.5 GB breaker)
  const { data: reservation, error: rpcErr } = await userClient.rpc("reserve_upload_quota", {
    p_folder_id: body.folder_id,
    p_file_size: totalBytes,
  });

  if (rpcErr) return json({ error: "QUOTA_CHECK_FAILED", detail: rpcErr.message }, 500);
  if (!reservation?.ok) {
    const code = reservation?.reason === "FORBIDDEN" ? 403 : 409;
    return json({ error: reservation?.reason ?? "QUOTA_EXCEEDED", detail: reservation }, code);
  }

  const mediaId = crypto.randomUUID();
  const ext = body.content_type.split("/")[1]?.replace(/[^a-z0-9]/gi, "") || "bin";
  const baseKey = `folders/${body.folder_id}/media/${mediaId}`;
  const thumbKey = body.media_type === "video" ? `${baseKey}/video_poster.webp` : `${baseKey}/thumb_sm.webp`;
  const previewKey = body.preview_size_bytes ? `${baseKey}/preview_md.webp` : null;
  const originalKey = `${baseKey}/original.${ext}`;

  try {
    const r2 = R2StorageAdapter.fromEnv();
    const thumbPut = await r2.signUpload(thumbKey, "image/webp", body.thumb_size_bytes);
    const previewPut = previewKey && body.preview_size_bytes
      ? await r2.signUpload(previewKey, "image/webp", body.preview_size_bytes)
      : null;

    if (body.original_size_bytes >= MULTIPART_THRESHOLD_BYTES && body.original_size_bytes >= MIN_MULTIPART_BYTES) {
      const { uploadId } = await r2.initMultipart(originalKey, body.content_type);
      return json({
        status: "READY",
        media_id: mediaId,
        reserved_bytes: totalBytes,
        keys: { thumb: thumbKey, preview: previewKey, original: originalKey },
        uploads: {
          thumb: thumbPut,
          preview: previewPut,
          original_multipart: { upload_id: uploadId, recommended_part_bytes: 8 * 1024 * 1024 },
        },
      });
    }

    const originalPut = await r2.signUpload(originalKey, body.content_type, body.original_size_bytes);
    return json({
      status: "READY",
      media_id: mediaId,
      reserved_bytes: totalBytes,
      keys: { thumb: thumbKey, preview: previewKey, original: originalKey },
      uploads: {
        thumb: thumbPut,
        preview: previewPut,
        original: originalPut,
      },
    });
  } catch (err) {
    // Compensating rollback so failed signing never leaks reserved quota (S-03)
    await adminClient.rpc("release_upload_quota", {
      p_folder_id: body.folder_id,
      p_file_size: totalBytes,
    });
    return json({ error: "SIGNING_FAILED", detail: String(err) }, 500);
  }
});
