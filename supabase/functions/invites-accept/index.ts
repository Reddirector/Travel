// Travel — Edge Function: invites-accept
// Validates SHA-256 hashed InviteToken (ADR-009 / Q3), increments uses_count,
// and upserts folder_members atomically via service_role.

import { createClient } from "npm:@supabase/supabase-js@2.47.0";

const json = (data: unknown, status = 200) =>
  new Response(JSON.stringify(data), {
    status,
    headers: { "Content-Type": "application/json" },
  });

async function sha256Hex(input: string): Promise<string> {
  const bytes = new TextEncoder().encode(input);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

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

  const { token } = await req.json().catch(() => ({}));
  if (!token || typeof token !== "string") return json({ error: "MISSING_TOKEN" }, 400);

  const tokenHash = await sha256Hex(token);
  const adminClient = createClient(supabaseUrl, serviceKey);

  const { data: invite, error: invErr } = await adminClient
    .from("invite_tokens")
    .select("*")
    .eq("token_hash", tokenHash)
    .is("revoked_at", null)
    .maybeSingle();

  if (invErr || !invite) return json({ error: "INVALID_TOKEN" }, 404);
  if (new Date(invite.expires_at).getTime() <= Date.now()) return json({ error: "TOKEN_EXPIRED" }, 410);
  if (invite.uses_count >= invite.max_uses) return json({ error: "TOKEN_EXHAUSTED" }, 410);

  const { error: memberErr } = await adminClient
    .from("folder_members")
    .upsert(
      { folder_id: invite.folder_id, user_id: user.id, role: invite.role },
      { onConflict: "folder_id,user_id", ignoreDuplicates: true },
    );
  if (memberErr) return json({ error: "JOIN_FAILED", detail: memberErr.message }, 500);

  await adminClient
    .from("invite_tokens")
    .update({ uses_count: invite.uses_count + 1 })
    .eq("id", invite.id);

  return json({ status: "JOINED", folder_id: invite.folder_id, role: invite.role });
});
