const JSON_HEADERS = { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" };
const CLIENT_FIELDS = ["business_name","contact_name","email","phone","country","preferred_language","website_url","notes"];
const LEAD_FIELDS = ["business_name","contact_name","email","phone","country","source","service_interest","budget_range","status","notes"];
const CAMPAIGN_FIELDS = ["client_id","lead_id","campaign_name","platform","objective","currency","ad_budget_minor","service_fee_minor","start_date","end_date","status","approval_status","notes"];

function decodeBase64Url(value) { const normalized = value.replace(/-/g, "+").replace(/_/g, "/"); return atob(normalized + "=".repeat((4 - normalized.length % 4) % 4)); }

// Per-isolate JWKS cache; avoids depending on the Workers Cache API.
let jwksCache = { issuer: null, keys: null, expiresAt: 0 };
async function getAccessJwks(issuer, forceRefresh = false) {
  const now = Date.now();
  if (!forceRefresh && jwksCache.issuer === issuer && jwksCache.keys && jwksCache.expiresAt > now) {
    return jwksCache.keys;
  }
  const res = await fetch(issuer + "/cdn-cgi/access/certs");
  if (!res.ok) throw new Error("Unable to retrieve Access signing keys");
  const data = await res.json();
  if (!Array.isArray(data.keys)) throw new Error("Invalid Access signing-key response");
  jwksCache = { issuer, keys: data.keys, expiresAt: now + 5 * 60 * 1000 };
  return data.keys;
}
function response(data, status = 200) {
  return new Response(JSON.stringify(data), { status, headers: JSON_HEADERS });
}
function cleanText(value, max = 500) {
  if (value === null || value === undefined || value === "") return null;
  if (typeof value !== "string") throw new Error("Expected text value");
  const v = value.trim();
  if (v.length > max) throw new Error("Text is too long");
  return v || null;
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
    const validStatuses = fields === LEAD_FIELDS
      ? ["new","contacted","proposal","approved","rejected"]
      : fields === CAMPAIGN_FIELDS
        ? ["draft","awaiting_approval","active","paused","completed","cancelled"]
        : [];
    if (!validStatuses.includes(out.status)) throw new Error("Invalid status");
  }
  if (out.preferred_language && !["id","en"].includes(out.preferred_language)) throw new Error("Invalid preferred_language");
  if (out.platform && !["meta","tiktok","google","other"].includes(out.platform)) throw new Error("Invalid platform");
  if (out.approval_status && !["pending","approved","changes_requested"].includes(out.approval_status)) throw new Error("Invalid approval_status");
  if (out.currency && !/^[A-Z]{3}$/.test(out.currency)) throw new Error("Currency must be a 3-letter code");
  for (const key of ["start_date","end_date"]) if (out[key] && !/^\\d{4}-\\d{2}-\\d{2}$/.test(out[key])) throw new Error("Invalid " + key);
  if (out.start_date && out.end_date && out.start_date > out.end_date) throw new Error("end_date must not be before start_date");
  return out;
}

async function verifyAccess(request, env) {
  const assertion = request.headers.get("cf-access-jwt-assertion");
  if (!assertion || !env.ACCESS_TEAM_DOMAIN || !env.ACCESS_AUD) return null;
  const parts = assertion.split(".");
  if (parts.length !== 3) return null;
  const decode = (s) => JSON.parse(decodeBase64Url(s));
  let header, claims;
  try { header = decode(parts[0]); claims = decode(parts[1]); } catch { return null; }
  if (header.alg !== "RS256" || !header.kid) return null;
  const issuer = "https://" + env.ACCESS_TEAM_DOMAIN.replace(/^https?:\/\//, "").replace(/\/$/, "");
  if (claims.iss !== issuer || !Array.isArray(claims.aud) || !claims.aud.includes(env.ACCESS_AUD)) return null;
  const now = Math.floor(Date.now() / 1000);
  if (!claims.exp || claims.exp <= now || (claims.nbf && claims.nbf > now)) return null;
  let keys;
  try {
    keys = await getAccessJwks(issuer);
    // Refresh once to handle signing-key rotation.
    if (!keys.some(k => k.kid === header.kid)) keys = await getAccessJwks(issuer, true);
  } catch { return null; }
  const jwk = keys.find(k => k.kid === header.kid);
  if (!jwk) return null;
  try {
    const key = await crypto.subtle.importKey("jwk", jwk, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["verify"]);
    const data = new TextEncoder().encode(parts[0] + "." + parts[1]);
    const signature = Uint8Array.from(decodeBase64Url(parts[2]), c => c.charCodeAt(0));
    const valid = await crypto.subtle.verify("RSASSA-PKCS1-v1_5", key, signature, data);
    if (!valid) return null;
  } catch { return null; }
  return typeof claims.email === "string" ? claims.email : null;
}

async function log(db, actor, type, id, action) {
  await db.prepare("INSERT INTO activity_log (actor_email, entity_type, entity_id, action) VALUES (?, ?, ?, ?)")
    .bind(actor, type, id, action).run();
}
function fieldsSql(data) {
  const keys = Object.keys(data);
  return { keys, placeholders: keys.map(() => "?").join(", "), values: keys.map(k => data[k]) };
}

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") return new Response(null, { status: 204 });
    const actor = await verifyAccess(request, env);
    if (!actor) return response({ error: "Unauthorized" }, 401);
    if (!env.DB) return response({ error: "Database binding DB is missing" }, 503);
    const url = new URL(request.url);
    const parts = url.pathname.replace(/\/+$/, "").split("/").filter(Boolean);
    if (parts[0] !== "api" || !["clients","leads","campaigns"].includes(parts[1])) return response({ error: "Not found" }, 404);
    const table = parts[1];
    const type = table === "leads" ? "lead" : table === "clients" ? "client" : "campaign";
    const allowed = table === "leads" ? LEAD_FIELDS : table === "clients" ? CLIENT_FIELDS : CAMPAIGN_FIELDS;
    const required = table === "campaigns" ? ["campaign_name","platform"] : ["business_name"];
    const id = parts[2];
    try {
      if (request.method === "GET" && !id) {
        const limit = Math.min(Math.max(Number(url.searchParams.get("limit") || 100), 1), 200);
        const result = await env.DB.prepare("SELECT * FROM " + table + " ORDER BY created_at DESC LIMIT ?").bind(limit).all();
        return response({ data: result.results || [] });
      }
      if (request.method === "GET" && id) {
        const item = await env.DB.prepare("SELECT * FROM " + table + " WHERE id = ?").bind(id).first();
        return item ? response({ data: item }) : response({ error: "Not found" }, 404);
      }
      if (request.method === "POST" && !id) {
        const input = validatePayload(await request.json(), allowed, required);
        const newId = crypto.randomUUID();
        const { keys, placeholders, values } = fieldsSql(input);
        await env.DB.prepare("INSERT INTO " + table + " (id, " + keys.join(", ") + ") VALUES (?, " + placeholders + ")")
          .bind(newId, ...values).run();
        await log(env.DB, actor, type, newId, "created");
        return response({ id: newId }, 201);
      }
      if (request.method === "PATCH" && id) {
        const input = validatePayload(await request.json(), allowed, []);
        const keys = Object.keys(input);
        if (!keys.length) return response({ error: "No valid fields supplied" }, 400);
        const set = keys.map(k => k + " = ?").join(", ");
        const result = await env.DB.prepare("UPDATE " + table + " SET " + set + ", updated_at = strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE id = ?")
          .bind(...keys.map(k => input[k]), id).run();
        if (!result.meta?.changes) return response({ error: "Not found" }, 404);
        await log(env.DB, actor, type, id, "updated");
        return response({ ok: true });
      }
      if (request.method === "DELETE" && id) {
        const result = await env.DB.prepare("DELETE FROM " + table + " WHERE id = ?").bind(id).run();
        if (!result.meta?.changes) return response({ error: "Not found" }, 404);
        await log(env.DB, actor, type, id, "deleted");
        return response({ ok: true });
      }
      return response({ error: "Method not allowed" }, 405);
    } catch (error) {
      return response({ error: error instanceof Error ? error.message : "Request failed" }, 400);
    }
  }
};
