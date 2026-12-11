// Serves the static Padhora web app on Cloudflare.
export default {
  async fetch(request, env) {
    return env.ASSETS.fetch(request);
  },
};
