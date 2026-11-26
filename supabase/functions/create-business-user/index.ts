// Supabase Edge Function: create-business-user
// Required function secret: SUPABASE_SERVICE_ROLE_KEY (never put this in the APK).
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const json = (status: number, body: unknown) =>
    new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
  if (req.method !== "POST") return json(405, { error: "Method not allowed" });

  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !serviceKey) return json(500, { error: "Server function belum dikonfigurasi." });

  const bearer = req.headers.get("Authorization") ?? "";
  if (!bearer.startsWith("Bearer ")) return json(401, { error: "Login diperlukan." });

  const admin = createClient(url, serviceKey, { auth: { autoRefreshToken: false, persistSession: false } });
  const token = bearer.slice(7);
  const { data: authData, error: authError } = await admin.auth.getUser(token);
  if (authError || !authData.user) return json(401, { error: "Sesi login tidak valid." });

  let body: { username?: string; password?: string; role?: string };
  try { body = await req.json(); } catch { return json(400, { error: "Body JSON tidak valid." }); }
  const username = (body.username ?? "").trim().toLowerCase();
  const password = body.password ?? "";
  const role = body.role ?? "staff";
  if (!/^[a-z0-9._-]{3,30}$/.test(username)) return json(400, { error: "Username harus 3–30 karakter: huruf kecil, angka, titik, _ atau -." });
  if (password.length < 8) return json(400, { error: "Password minimal 8 karakter." });
  if (role !== "admin" && role !== "staff") return json(400, { error: "Role hanya admin atau staff." });

  const { data: memberships, error: membershipError } = await admin
    .from("organization_members").select("organization_id, role")
    .eq("user_id", authData.user.id).limit(1);
  if (membershipError || !memberships?.length) return json(403, { error: "Akun belum terdaftar pada bisnis." });
  const actor = memberships[0];
  if (actor.role !== "owner" && !(actor.role === "admin" && role === "staff"))
    return json(403, { error: "Tidak memiliki izin membuat akun dengan role tersebut." });

  const email = username + "@accounts.stockflow.invalid";
  const { data: created, error: createError } = await admin.auth.admin.createUser({
    email, password, email_confirm: true,
    user_metadata: { username, display_name: username },
  });
  if (createError || !created.user) return json(400, { error: createError?.message ?? "Gagal membuat akun." });

  const { error: addError } = await admin.from("organization_members").insert({
    organization_id: actor.organization_id, user_id: created.user.id, role,
  });
  if (addError) {
    await admin.auth.admin.deleteUser(created.user.id);
    return json(400, { error: addError.message });
  }
  return json(200, { ok: true, username, role });
});
