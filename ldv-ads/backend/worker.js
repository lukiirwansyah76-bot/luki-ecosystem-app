const JSON_HEADERS = { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" };
const CLIENT_FIELDS = ["business_name","contact_name","email","phone","country","preferred_language","website_url","notes"];
const LEAD_FIELDS = ["business_name","contact_name","email","phone","country","source","service_interest","budget_range","status","notes"];
const CAMPAIGN_FIELDS = ["client_id","lead_id","campaign_name","platform","objective","currency","ad_budget_minor","service_fee_minor","start_date","end_date","status","approval_status","notes"];
const SESSION_HOURS = 12;
const encoder = new TextEncoder();

function json(data, status = 200, extra = {}) {
  return new Response(JSON.stringify(data), { status, headers: { ...JSON_HEADERS, ...extra } });
}
function bytesToB64(bytes) {
  let binary = ""; for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}
function b64ToBytes(value) {
  const s = value.replace(/-/g, "+").replace(/_/g, "/");
  return Uint8Array.from(atob(s + "=".repeat((4 - s.length % 4) % 4)), c => c.charCodeAt(0));
}
async function digest(value) {
  return bytesToB64(new Uint8Array(await crypto.subtle.digest("SHA-256", encoder.encode(value))));
}
function randomToken() {
  const b = crypto.getRandomValues(new Uint8Array(32)); return bytesToB64(b);
}
async function passwordHash(password, salt) {
  const material = await crypto.subtle.importKey("raw", encoder.encode(password), "PBKDF2", false, ["deriveBits"]);
  const bits = await crypto.subtle.deriveBits({ name: "PBKDF2", salt, iterations: 310000, hash: "SHA-256" }, material, 256);
  return bytesToB64(new Uint8Array(bits));
}
async function verifyPassword(password, salt, expected) {
  const actual = await passwordHash(password, salt);
  return actual === expected;
}
function cookieValue(request, name) {
  const cookie = request.headers.get("Cookie") || "";
  const match = cookie.split(";").map(v => v.trim()).find(v => v.startsWith(name + "="));
  return match ? decodeURIComponent(match.slice(name.length + 1)) : null;
}
function cookieHeader(token, maxAge = SESSION_HOURS * 3600) {
  return "ldv_ads_session=" + encodeURIComponent(token) + "; Path=/; HttpOnly; Secure; SameSite=Lax; Max-Age=" + maxAge;
}
function clearCookie() {
  return "ldv_ads_session=; Path=/; HttpOnly; Secure; SameSite=Lax; Max-Age=0";
}
function corsHeaders(request, env) {
  const origin = request.headers.get("Origin");
  if (!origin || !env.ADMIN_ORIGIN || origin !== env.ADMIN_ORIGIN) return {};
  return { "access-control-allow-origin": origin, "access-control-allow-credentials": "true", "access-control-allow-methods": "GET,POST,PATCH,DELETE,OPTIONS", "access-control-allow-headers": "Content-Type,X-Setup-Token", "vary": "Origin" };
}
function originAllowed(request, env) {
  const origin = request.headers.get("Origin");
  if (!origin) return false;
  let sameOrigin = false;
  try { sameOrigin = origin === new URL(request.url).origin; } catch {}
  return sameOrigin || (!!env.ADMIN_ORIGIN && origin === env.ADMIN_ORIGIN);
}
function cleanText(value, max = 500) {
  if (value === null || value === undefined || value === "") return null;
  if (typeof value !== "string") throw new Error("Expected text value");
  const v = value.trim(); if (v.length > max) throw new Error("Text is too long"); return v || null;
}
function validatePayload(input, fields, required) {
  if (!input || typeof input !== "object" || Array.isArray(input)) throw new Error("Invalid JSON object");
  const out = {};
  for (const key of fields) {
    if (!(key in input)) continue;
    const value = input[key];
    if (["ad_budget_minor","service_fee_minor"].includes(key)) {
      if (!Number.isSafeInteger(value) || value < 0) throw new Error(key + " must be a non-negative integer");
      out[key] = value;
    } else {
      const max = key === "notes" ? 5000 : key === "business_name" || key === "campaign_name" ? 180 : 500;
      out[key] = cleanText(value, max);
    }
  }
  for (const key of required) if (!out[key]) throw new Error(key + " is required");
  if (out.status) {
    const valid = fields === LEAD_FIELDS ? ["new","contacted","proposal","approved","rejected"] :
      fields === CAMPAIGN_FIELDS ? ["draft","awaiting_approval","active","paused","completed","cancelled"] : [];
    if (!valid.includes(out.status)) throw new Error("Invalid status");
  }
  if (out.preferred_language && !["id","en"].includes(out.preferred_language)) throw new Error("Invalid preferred_language");
  if (out.platform && !["meta","tiktok","google","other"].includes(out.platform)) throw new Error("Invalid platform");
  if (out.approval_status && !["pending","approved","changes_requested"].includes(out.approval_status)) throw new Error("Invalid approval_status");
  if (out.currency && !/^[A-Z]{3}$/.test(out.currency)) throw new Error("Currency must be a 3-letter code");
  for (const key of ["start_date","end_date"]) if (out[key] && !/^\d{4}-\d{2}-\d{2}$/.test(out[key])) throw new Error("Invalid " + key);
  if (out.start_date && out.end_date && out.start_date > out.end_date) throw new Error("end_date must not be before start_date");
  return out;
}
async function log(db, actor, type, id, action) {
  await db.prepare("INSERT INTO activity_log (actor_email, entity_type, entity_id, action) VALUES (?, ?, ?, ?)")
    .bind(actor, type, id, action).run();
}
function fieldsSql(data) {
  const keys = Object.keys(data);
  return { keys, placeholders: keys.map(() => "?").join(", "), values: keys.map(k => data[k]) };
}
async function rateLimit(db, key) {
  const now = Math.floor(Date.now() / 1000), windowStart = now - 900;
  await db.prepare(`INSERT INTO auth_attempts (attempt_key, window_start, attempts) VALUES (?, ?, 1)
    ON CONFLICT(attempt_key) DO UPDATE SET
    attempts = CASE WHEN auth_attempts.window_start < ? THEN 1 ELSE auth_attempts.attempts + 1 END,
    window_start = CASE WHEN auth_attempts.window_start < ? THEN ? ELSE auth_attempts.window_start END`)
    .bind(key, now, windowStart, windowStart, now).run();
  const row = await db.prepare("SELECT attempts, window_start FROM auth_attempts WHERE attempt_key = ?").bind(key).first();
  return !!row && row.window_start >= windowStart && row.attempts <= 8;
}
async function currentAdmin(request, env) {
  const token = cookieValue(request, "ldv_ads_session"); if (!token) return null;
  const tokenHash = await digest(token);
  const row = await env.DB.prepare(`SELECT admins.email, sessions.expires_at FROM admin_sessions sessions
    JOIN admin_users admins ON admins.id = sessions.admin_id
    WHERE sessions.token_hash = ? AND sessions.expires_at > ?`).bind(tokenHash, new Date().toISOString()).first();
  return row ? row.email : null;
}
async function authRoute(request, env, path) {
  if (!env.DB) return json({ error: "Database binding DB is missing" }, 503);
  if (request.method !== "POST" && !(request.method === "GET" && path === "/api/auth/me")) return json({ error: "Method not allowed" }, 405);
  if (request.method !== "GET" && !originAllowed(request, env)) return json({ error: "Origin not allowed" }, 403);
  if (path === "/api/auth/setup" && request.method === "POST") {
    if (!env.ADMIN_BOOTSTRAP_TOKEN) return json({ error: "Bootstrap secret is not configured" }, 503);
    const existing = await env.DB.prepare("SELECT COUNT(*) AS count FROM admin_users").first();
    if (Number(existing?.count || 0) > 0) return json({ error: "Initial setup is already complete" }, 409);
    const supplied = request.headers.get("X-Setup-Token") || "";
    if ((await digest(supplied)) !== (await digest(env.ADMIN_BOOTSTRAP_TOKEN))) return json({ error: "Invalid setup token" }, 401);
    const body = await request.json();
    const email = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
    const password = typeof body.password === "string" ? body.password : "";
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || password.length < 12 || password.length > 200)
      return json({ error: "Use a valid email and a password of 12–200 characters" }, 400);
    const salt = crypto.getRandomValues(new Uint8Array(16));
    const hash = await passwordHash(password, salt);
    const id = "primary";
    await env.DB.prepare("INSERT INTO admin_users (id,email,password_salt,password_hash,created_at) VALUES (?,?,?,?,?)")
      .bind(id,email,bytesToB64(salt),hash,new Date().toISOString()).run();
    return json({ ok: true, message: "Admin created. Sign in to continue." }, 201);
  }
  if (path === "/api/auth/login" && request.method === "POST") {
    const body = await request.json();
    const email = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
    const ip = request.headers.get("CF-Connecting-IP") || "unknown";
    if (!await rateLimit(env.DB, await digest(ip + "|" + email))) return json({ error: "Too many attempts. Try again in 15 minutes." }, 429);
    const admin = await env.DB.prepare("SELECT * FROM admin_users WHERE email = ?").bind(email).first();
    const password = typeof body.password === "string" ? body.password : "";
    const valid = admin && password.length <= 200 && await verifyPassword(password, b64ToBytes(admin.password_salt), admin.password_hash);
    if (!valid) return json({ error: "Email or password is incorrect" }, 401);
    const token = randomToken(), tokenHash = await digest(token);
    const expires = new Date(Date.now() + SESSION_HOURS * 3600 * 1000).toISOString();
    await env.DB.prepare("INSERT INTO admin_sessions (id,admin_id,token_hash,expires_at,created_at) VALUES (?,?,?,?,?)")
      .bind(crypto.randomUUID(),admin.id,tokenHash,expires,new Date().toISOString()).run();
    return json({ ok: true, email: admin.email }, 200, { "set-cookie": cookieHeader(token) });
  }
  if (path === "/api/auth/logout" && request.method === "POST") {
    const token = cookieValue(request, "ldv_ads_session");
    if (token) await env.DB.prepare("DELETE FROM admin_sessions WHERE token_hash = ?").bind(await digest(token)).run();
    return json({ ok: true }, 200, { "set-cookie": clearCookie() });
  }
  if (path === "/api/auth/me" && request.method === "GET") {
    const email = await currentAdmin(request, env);
    return email ? json({ authenticated: true, email }) : json({ authenticated: false }, 401);
  }
  return json({ error: "Not found" }, 404);
}
export default {
  async fetch(request, env) {
    const url = new URL(request.url), path = url.pathname.replace(/\/+$/, "") || "/";
    const cors = corsHeaders(request, env);
    if ((path === "/admin" || path === "/admin/index.html") && request.method === "GET") {
      const page = await fetch("https://raw.githubusercontent.com/lukiirwansyah76-bot/luki-ecosystem-app/ldv-ads-foundation/ldv-ads/admin.html", { headers: { "Accept": "text/html" } });
      if (!page.ok) return new Response("Admin interface is temporarily unavailable.", { status: 502, headers: { "content-type": "text/plain; charset=utf-8", "cache-control": "no-store" } });
      return new Response(await page.text(), { status: 200, headers: {
        "content-type": "text/html; charset=utf-8", "cache-control": "no-store",
        "x-content-type-options": "nosniff", "referrer-policy": "no-referrer",
        "content-security-policy": "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; connect-src 'self'; img-src 'self' data:; base-uri 'none'; form-action 'self'; frame-ancestors 'none'"
      }});
    }
    if (request.method === "OPTIONS") {
      if (!originAllowed(request, env)) return json({ error: "Origin not allowed" }, 403);
      return new Response(null, { status: 204, headers: cors });
    }
    if (!env.DB) return json({ error: "Database binding DB is missing" }, 503, cors);
    try {
      if (path.startsWith("/api/auth/")) {
        const result = await authRoute(request, env, path);
        const headers = new Headers(result.headers); for (const [k,v] of Object.entries(cors)) headers.set(k,v);
        return new Response(result.body, { status: result.status, headers });
      }
      const actor = await currentAdmin(request, env);
      if (!actor) return json({ error: "Unauthorized" }, 401, cors);
      const parts = path.split("/").filter(Boolean);
      if (parts[0] !== "api" || !["clients","leads","campaigns"].includes(parts[1])) return json({ error: "Not found" }, 404, cors);
      const table = parts[1], type = table === "leads" ? "lead" : table === "clients" ? "client" : "campaign";
      const allowed = table === "leads" ? LEAD_FIELDS : table === "clients" ? CLIENT_FIELDS : CAMPAIGN_FIELDS;
      const required = table === "campaigns" ? ["campaign_name","platform"] : ["business_name"];
      const id = parts[2];
      if (["POST","PATCH","DELETE"].includes(request.method) && !originAllowed(request, env)) return json({ error: "Origin not allowed" }, 403, cors);
      if (request.method === "GET" && !id) {
        const limit = Math.min(Math.max(Number(url.searchParams.get("limit") || 100),1),200);
        const result = await env.DB.prepare("SELECT * FROM " + table + " ORDER BY created_at DESC LIMIT ?").bind(limit).all();
        return json({ data: result.results || [] }, 200, cors);
      }
      if (request.method === "GET" && id) {
        const item = await env.DB.prepare("SELECT * FROM " + table + " WHERE id = ?").bind(id).first();
        return item ? json({ data: item }, 200, cors) : json({ error: "Not found" },404,cors);
      }
      if (request.method === "POST" && !id) {
        const input = validatePayload(await request.json(),allowed,required), newId = crypto.randomUUID();
        const {keys,placeholders,values} = fieldsSql(input);
        await env.DB.prepare("INSERT INTO " + table + " (id," + keys.join(",") + ") VALUES (?," + placeholders + ")").bind(newId,...values).run();
        await log(env.DB,actor,type,newId,"created");
        return json({id:newId},201,cors);
      }
      if (request.method === "PATCH" && id) {
        const input = validatePayload(await request.json(),allowed,[]), keys = Object.keys(input);
        if (!keys.length) return json({error:"No valid fields supplied"},400,cors);
        const set = keys.map(k => k + " = ?").join(",");
        const result = await env.DB.prepare("UPDATE " + table + " SET " + set + ", updated_at = strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE id = ?").bind(...keys.map(k=>input[k]),id).run();
        if (!result.meta?.changes) return json({error:"Not found"},404,cors);
        await log(env.DB,actor,type,id,"updated"); return json({ok:true},200,cors);
      }
      if (request.method === "DELETE" && id) {
        const result = await env.DB.prepare("DELETE FROM " + table + " WHERE id = ?").bind(id).run();
        if (!result.meta?.changes) return json({error:"Not found"},404,cors);
        await log(env.DB,actor,type,id,"deleted"); return json({ok:true},200,cors);
      }
      return json({error:"Method not allowed"},405,cors);
    } catch (error) {
      return json({error:error instanceof Error ? error.message : "Request failed"},400,cors);
    }
  }
};
