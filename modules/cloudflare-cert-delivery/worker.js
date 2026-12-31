
export default {
  async fetch(request, env) {
    if (request.method !== 'GET') {
      return new Response('method not allowed', { status: 405 });
    }
    const auth = request.headers.get('Authorization') || '';
    const token = auth.startsWith('Bearer ') ? auth.slice(7) : '';
    if (!env.BUNDLE_TOKEN || token !== env.BUNDLE_TOKEN) {
      return new Response('unauthorized', { status: 401 });
    }
    const key = new URL(request.url).pathname.replace(/^\//, '');
    if (key !== 'staging' && key !== 'prod') {
      return new Response('not found', { status: 404 });
    }
    const val = await env.BUNDLES.get(key);
    if (!val) return new Response('not found', { status: 404 });
    return new Response(val, {
      headers: { 'Content-Type': 'text/plain', 'Cache-Control': 'no-store' },
    });
  },
};
