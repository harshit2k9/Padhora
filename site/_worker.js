// Cloudflare Pages Advanced Mode worker.
// Keep the marketing homepage at / and serve the existing web app at /app.
export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    // Internal rewrite: the browser keeps /app in the address bar.
    if (url.pathname === "/app" || url.pathname === "/app/") {
      url.pathname = "/app.html";
      return env.ASSETS.fetch(new Request(url.toString(), request));
    }

    return env.ASSETS.fetch(request);
  },
};
