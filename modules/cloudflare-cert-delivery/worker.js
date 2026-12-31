
export default {
  async fetch(request, env) {
    if (request.method !== 'GET') {
      return new Response('method not allowed', { status: 405 });
    }
    // Two credential forms, same secret: an Authorization Bearer
    // header (used by the publish/renew scripts), or the token as the
    // final path segment, /staging/<token> or /prod/<token> (used by
    // the HAProxy services, whose only configuration channel is a URL
    // variable set through the Railway dashboard).
    const parts = new URL(request.url).pathname.replace(/^\//, '').split('/');
    const key = parts[0];
    if (key !== 'staging' && key !== 'prod') {
      return new Response('not found', { status: 404 });
    }
    const auth = request.headers.get('Authorization') || '';
    const headerToken = auth.startsWith('Bearer ') ? auth.slice(7) : '';
    const pathToken = parts.length === 2 ? parts[1] : '';
    if (!env.BUNDLE_TOKEN || (headerToken !== env.BUNDLE_TOKEN && pathToken !== env.BUNDLE_TOKEN)) {
      return new Response('unauthorized', { status: 401 });
    }
    const val = await env.BUNDLES.get(key);
    if (!val) return new Response('not found', { status: 404 });
    return new Response(val, {
      headers: { 'Content-Type': 'text/plain', 'Cache-Control': 'no-store' },
    });
  },
};
