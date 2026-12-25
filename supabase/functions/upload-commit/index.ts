// Travel — Edge Function: upload-commit
// Idempotent commit keyed on (folder_id, client_upload_id).
// Verifies actual R2 HEAD object sizes before inserting DB metadata (AGENTS.md #5).

import { createClient } from "npm:@supabase/supabase-js@2.47.0";
import { R2StorageAdapter, type CompletedPart } from "../_shared/storage_adapter.ts";

interface UploadCommitBody {
  media_id: string;
  folder_id: string;
  client_upload_id: string;
  media_type: "photo" | "video";
  content_type: string;
  sha256: string;
  reserved_bytes: number;
  caption?: string;
  blurhash?: string;
  width?: number;
  height?: number;
  duration_ms?: number;
  captured_at?: string;
  keys: { thumb: string; preview?: string | null; original: string };
  multipart?: { upload_id: string; parts: CompletedPart[] };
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

  const userClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authHeader } },
  });
  const { data: { user }, error: authError } = await userClient.auth.getUser();
  if (authError || !user) return json({ error: "UNAUTHORIZED" }, 401);

  const body: UploadCommitBody = await req.json();
  const adminClient = createClient(supabaseUrl, serviceKey);

  // Idempotency: return existing row if client retried commit (NFR-05)
  const { data: existing } = await adminClient
    .from("media_items")
    .select("*")
    .eq("folder_id", body.folder_id)
    .eq("client_upload_id", body.client_upload_id)
    .maybeSingle();

  if (existing) return json({ status: "ALREADY_COMMITTED", media: existing });

  const r2 = R2StorageAdapter.fromEnv();
  try {
    if (body.multipart) {
      await r2.completeMultipart(body.keys.original, body.multipart.upload_id, body.multipart.parts);
    }

    // Verify real stored sizes on R2 via HEAD (never trust client-reported bytes)
    const originalSize = await r2.headSizeBytes(body.keys.original);
    const thumbSize = await r2.headSizeBytes(body.keys.thumb);
    const previewSize = body.keys.preview ? await r2.headSizeBytes(body.keys.preview) : 0;

    if (originalSize <= 0 || thumbSize <= 0) {
      throw new Error("Missing uploaded object on R2");
    }

    const actualTotal = originalSize + thumbSize + previewSize;

    const { data: inserted, error: insertErr } = await adminClient
      .from("media_items")
      .insert({
        id: body.media_id,
        folder_id: body.folder_id,
        uploader_id: user.id,
        client_upload_id: body.client_upload_id,
        media_type: body.media_type,
        caption: body.caption?.slice(0, 300) ?? null,
        sha256: body.sha256,
        blurhash: body.blurhash ?? null,
        width: body.width ?? null,
        height: body.height ?? null,
        duration_ms: body.duration_ms ?? null,
        captured_at: body.captured_at ?? null,
        size_bytes: actualTotal,
      })
      .select()
      .single();

    if (insertErr) throw insertErr;

    const variants = [
      {
        media_id: body.media_id,
        variant: "original",
        object_key: body.keys.original,
        content_type: body.content_type,
        size_bytes: originalSize,
      },
      {
        media_id: body.media_id,
        variant: body.media_type === "video" ? "video_poster" : "thumb_sm",
        object_key: body.keys.thumb,
        content_type: "image/webp",
        size_bytes: thumbSize,
      },
    ];
    if (body.keys.preview && previewSize > 0) {
      variants.push({
        media_id: body.media_id,
        variant: "preview_md",
        object_key: body.keys.preview,
        content_type: "image/webp",
        size_bytes: previewSize,
      });
    }

    const { error: varErr } = await adminClient.from("media_variants").insert(variants);
    if (varErr) throw varErr;

    // Reconcile reserved vs actual size delta if client overstated
    if (body.reserved_bytes > actualTotal) {
      await adminClient.rpc("release_upload_quota", {
        p_folder_id: body.folder_id,
        p_file_size: body.reserved_bytes - actualTotal,
      });
    }

    return json({ status: "COMMITTED", media: inserted }, 201);
  } catch (err) {
    await adminClient.rpc("release_upload_quota", {
      p_folder_id: body.folder_id,
      p_file_size: body.reserved_bytes,
    });
    return json({ error: "COMMIT_FAILED", detail: String(err) }, 500);
  }
});
