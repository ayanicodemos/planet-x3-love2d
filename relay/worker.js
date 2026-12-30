// Free-tier Cloudflare Worker Room ID Tracker for Planet X3 (LÖVE2D Port).
// Uses Cloudflare Workers + KV (100% Free Tier: 100k reqs/day, 0$/month).
//
// Endpoints:
//   GET /host?id=482917&port=31337&local=192.168.1.5 -> registers public + local IP (TTL 30 min)
//   GET /join?id=482917                              -> returns local IP if same network, else public IP

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const id = (url.searchParams.get("id") || "").replace(/[^0-9]/g, "").slice(0, 6);
    const callerIp = request.headers.get("CF-Connecting-IP") || "127.0.0.1";

    if (url.pathname === "/host") {
      if (id.length !== 6) return new Response("invalid id", { status: 400 });
      const port = parseInt(url.searchParams.get("port") || "31337", 10) || 31337;
      const localIp = (url.searchParams.get("local") || "").replace(/[^0-9.]/g, "");
      const rec = {
        pub_ip: callerIp,
        pub: callerIp + ":" + port,
        loc: localIp ? (localIp + ":" + port) : "",
      };
      await env.ROOMS.put(id, JSON.stringify(rec), { expirationTtl: 1800 });
      return new Response(rec.pub, { status: 200, headers: { "Content-Type": "text/plain" } });
    }

    if (url.pathname === "/join") {
      if (id.length !== 6) return new Response("invalid id", { status: 400 });
      const raw = await env.ROOMS.get(id);
      if (!raw) return new Response("not found", { status: 404 });
      const rec = JSON.parse(raw);
      const best = (rec.pub_ip === callerIp && rec.loc) ? rec.loc : rec.pub;
      return new Response(best, { status: 200, headers: { "Content-Type": "text/plain" } });
    }

    return new Response("Planet X3 Room Tracker OK", { status: 200 });
  },
};
