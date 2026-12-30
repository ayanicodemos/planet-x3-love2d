// Free-tier Cloudflare Worker + Durable Object WebSocket Relay for Planet X3 (LÖVE2D Port).
// 100% Free Tier ($0/month): bypasses CGNAT, routers, and firewalls using outbound TCP port 80!
//
// Endpoints:
//   WS  /ws?id=608404&role=host   -> opens host relay tunnel for 6-digit Room ID
//   WS  /ws?id=608404&role=client -> connects client (P2..P4) to the host tunnel

export class RoomRelay {
  constructor(state) {
    this.state = state;
    this.host = null;
    this.clients = new Map();
  }

  async fetch(request) {
    const url = new URL(request.url);
    if (request.headers.get("Upgrade") !== "websocket") {
      return new Response("Expected WebSocket", { status: 426 });
    }
    const role = url.searchParams.get("role") || "client";
    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);
    server.accept();

    if (role === "host") {
      if (this.host) { try { this.host.close(1000, "replaced"); } catch (_) {} }
      this.host = server;
      server.addEventListener("message", (ev) => {
        const txt = typeof ev.data === "string" ? ev.data : "";
        const bar = txt.indexOf("|");
        if (bar < 0) return;
        const dst = txt.slice(0, bar);
        const payload = txt.slice(bar + 1);
        if (dst === "ALL") {
          for (const ws of this.clients.values()) {
            try { ws.send(payload); } catch (_) {}
          }
        } else {
          const ws = this.clients.get(Number(dst));
          if (ws) { try { ws.send(payload); } catch (_) {} }
        }
      });
      server.addEventListener("close", () => {
        if (this.host === server) this.host = null;
        for (const ws of this.clients.values()) {
          try { ws.close(1000, "host closed"); } catch (_) {}
        }
        this.clients.clear();
      });
    } else {
      if (!this.host) {
        server.close(1008, "room not found");
        return new Response(null, { status: 101, webSocket: client });
      }
      let pid = null;
      for (let p = 2; p <= 4; p++) {
        if (!this.clients.has(p)) { pid = p; break; }
      }
      if (!pid) {
        server.close(1008, "room full");
        return new Response(null, { status: 101, webSocket: client });
      }
      this.clients.set(pid, server);
      try { this.host.send("JOIN|" + pid); } catch (_) {}

      server.addEventListener("message", (ev) => {
        const txt = typeof ev.data === "string" ? ev.data : "";
        if (this.host) {
          try { this.host.send("MSG|" + pid + "|" + txt); } catch (_) {}
        }
      });
      server.addEventListener("close", () => {
        if (this.clients.get(pid) === server) {
          this.clients.delete(pid);
          if (this.host) { try { this.host.send("LEAVE|" + pid); } catch (_) {} }
        }
      });
    }

    return new Response(null, { status: 101, webSocket: client });
  }
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const id = (url.searchParams.get("id") || "").replace(/[^0-9]/g, "").slice(0, 6);

    if (url.pathname === "/ws") {
      if (id.length !== 6) return new Response("invalid id", { status: 400 });
      const stub = env.ROOM_RELAY.get(env.ROOM_RELAY.idFromName("room-" + id));
      return stub.fetch(request);
    }

    return new Response("Planet X3 WebSocket Relay OK", { status: 200 });
  },
};
