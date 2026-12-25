// Travel — Edge Function: media-sign
// Issues short-lived (<= 15 min) signed GET URLs for requested media_variants
// after verifying folder membership via user RLS client (NFR-04).

import { createClient } from "npm:@supabase/supabase-js@2.47.0";
import { R2StorageAdapter } from "../_shared/storage_adapter.ts";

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

  const userClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authHeader } },
  });

  const { media_ids, variant = "thumb_sm" } = await req.json().catch(() => ({}));
  if (!Array.isArray(media_ids) || media_ids.length === 0 || media_ids.length > 60) {
    return json({ error: "INVALID_MEDIA_IDS" }, 400);
  }

  // RLS filters out unauthorized folders, trashed items, and blocked uploaders
  const { data: rows, error } = await userClient
    .from("media_variants")
    .select("media_id, variant, object_key")
    .in("media_id", media_ids)
    .eq("variant", variant);

  if (error) return json({ error: "QUERY_FAILED", detail: error.message }, 500);

  const r2 = R2StorageAdapter.fromEnv();
  const signed = await Promise.all(
    (rows ?? []).map(async (row) => {
      const s = await r2.signDownload(row.object_key, 900);
      return { media_id: row.media_id, variant: row.variant, url: s.url, expires_at: s.expiresAt };
    }),
  );

  return json({ items: signed });
});
