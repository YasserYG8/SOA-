// Development proxy for `ng serve`: requests to http://localhost:4200/api/... and /brand/... are sent to the
// cars API on port 8082, and each one prints a line in the ng serve terminal, like a Next.js dev server.
//
// Start with:  npm start -- --proxy-config proxy.conf.mjs
//
// `ng build` does not use this file. The app itself still calls http://localhost:8082 (see
// src/environments/); to send the app's own requests through the proxy too, set apiURL to '/api' and
// apiURLBrand to '/brand' in environment.development.ts.

const target = 'http://localhost:8082';

// Print one line per request when the API answers, or when it cannot be reached.
function logRequests(proxy) {
  proxy.on('proxyReq', (_proxyReq, req) => {
    req.startedAt = Date.now();
  });
  proxy.on('proxyRes', (proxyRes, req) => {
    const ms = Date.now() - (req.startedAt ?? Date.now());
    console.log(`[proxy] ${req.method} ${req.url} -> ${proxyRes.statusCode} in ${ms}ms`);
  });
  proxy.on('error', (err, req) => {
    console.error(`[proxy] ${req.method} ${req.url} failed: ${err.message} (is cars_proj running on 8082?)`);
  });
}

export default {
  '/api': { target, changeOrigin: true, configure: logRequests },
  // A regular expression, so the Angular page /brands is not sent to the API.
  '^/brand(/|\\?|$)': { target, changeOrigin: true, configure: logRequests },
};
