const JSON_HEADERS = {
  "content-type": "application/json; charset=utf-8",
  "cache-control": "no-store"
};

function json(data, status = 200, extraHeaders = {}) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...JSON_HEADERS, ...extraHeaders }
  });
}

function corsHeaders(request, env) {
  const origin = request.headers.get("Origin");
  const allowed = (env.ALLOWED_ORIGINS || "")
    .split(",")
    .map(value => value.trim())
    .filter(Boolean);

  if (!origin || allowed.includes(origin)) {
    return {
      "access-control-allow-origin": origin || "*",
      "access-control-allow-methods": "GET, OPTIONS",
      "access-control-allow-headers": "content-type",
      "vary": "Origin"
    };
  }
  return {};
}

function isOriginAllowed(request, env) {
  const origin = request.headers.get("Origin");
  if (!origin) return true;
  const allowed = (env.ALLOWED_ORIGINS || "")
    .split(",")
    .map(value => value.trim())
    .filter(Boolean);
  return allowed.includes(origin);
}

export default {
  async fetch(request, env) {
    const headers = corsHeaders(request, env);

    if (request.method === "OPTIONS") {
      if (!isOriginAllowed(request, env)) return json({ error: "Origin not allowed" }, 403);
      return new Response(null, { status: 204, headers });
    }

    if (!isOriginAllowed(request, env)) {
      return json({ error: "Origin not allowed" }, 403);
    }

    const url = new URL(request.url);
    if (request.method !== "GET") {
      return json({ error: "Method not allowed" }, 405, { allow: "GET, OPTIONS", ...headers });
    }

    if (url.pathname === "/health") {
      if (!env.DB) return json({ ok: false, database: "binding_missing" }, 503, headers);
      try {
        const result = await env.DB.prepare("SELECT 1 AS ok").first();
        return json({ ok: result?.ok === 1, service: "ldv-marketplace-api" }, 200, headers);
      } catch {
        return json({ ok: false, database: "unavailable" }, 503, headers);
      }
    }

    if (url.pathname === "/api/products") {
      if (!env.DB) return json({ error: "Database binding unavailable" }, 503, headers);
      const limit = Math.min(Math.max(Number(url.searchParams.get("limit")) || 24, 1), 50);
      try {
        const { results = [] } = await env.DB.prepare(
          "SELECT id, title, description, product_type, price_minor, currency, created_at FROM products WHERE status = 'active' ORDER BY created_at DESC LIMIT ?"
        ).bind(limit).all();
        return json({ products: results }, 200, headers);
      } catch {
        return json({ error: "Catalog temporarily unavailable" }, 503, headers);
      }
    }

    const productMatch = url.pathname.match(/^\/api\/products\/([A-Za-z0-9_-]{1,80})$/);
    if (productMatch) {
      if (!env.DB) return json({ error: "Database binding unavailable" }, 503, headers);
      try {
        const product = await env.DB.prepare(
          "SELECT id, title, description, product_type, price_minor, currency, created_at FROM products WHERE id = ? AND status = 'active'"
        ).bind(productMatch[1]).first();
        if (!product) return json({ error: "Product not found" }, 404, headers);
        return json({ product }, 200, headers);
      } catch {
        return json({ error: "Product temporarily unavailable" }, 503, headers);
      }
    }

    return json({ error: "Not found" }, 404, headers);
  }
};
