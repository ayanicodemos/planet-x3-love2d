# Optional Planet X3 Room ID Tracker

By default, Planet X3 (LÖVE2D Port) Multiplayer works **out of the box** with zero server setup via:
1. **LAN Auto-Discovery** (same Wi-Fi / Ethernet — rooms appear automatically, including matching 6-digit Room IDs).
2. **Direct IP / Tailscale / ZeroTier / Radmin VPN** (just type the host's IP).

If you also want players over the internet to join by typing only a **6-digit Room ID** (without sharing IP addresses), you can deploy `worker.js` for free on **Cloudflare Workers**:

1. Create a free Cloudflare Worker and paste `worker.js`.
2. *(Optional)* Bind a KV namespace named `ROOMS` for multi-region lookups.
3. Set `tracker_url` in your Planet X3 settings to your Worker URL (e.g. `https://px3-tracker.yourname.workers.dev`).

The tracker only exchanges the host's `IP:PORT` (~20 bytes) — all match traffic flows directly peer-to-peer via UDP (`lua-enet`).
