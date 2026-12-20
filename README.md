# Minecraft on Render

Verdict first: Render web services only expose HTTP/HTTPS/WebSocket on one port, over TLS, with no raw arbitrary TCP or UDP ingress. Vanilla Minecraft Java (TCP 25565) and Bedrock (UDP 19132) cannot connect directly to it. Game traffic has to leave the container through an outbound tunnel.

| Route | Folder | Client | Cost | Persists world |
|---|---|---|---|---|
| **PC Java + mobile/console/Windows Bedrock crossplay** (McPanel + playitd + Geyser/Floodgate) | `mcpanel-crossplay/` | Standard Minecraft Java **and** Bedrock Edition on one Paper world | $90/mo (`2c-4g` web service + 20 GB disk), playit free tier | Yes, Render disk at `/data` |
| Java only via background worker + playit plugin | `java-playit/` | Standard Minecraft Java launcher | ~$26/mo (`1c-2g` worker + 4 GB disk) | Yes, Render disk at `/data` |
| Free browser client via web service + Eaglercraft | `free-eaglercraft/` | Eaglercraft browser client only, not vanilla Java | $0 | No, ephemeral filesystem |

## Route A - PC Java + mobile Bedrock crossplay (recommended)

Architecture: one paid Render **web service** runs `mcpanel` (web panel on HTTPS `$PORT`), `playitd` (outbound tunnels), and Paper. McPanel installs **Geyser** and **Floodgate** in one click; Bedrock players join the same Paper world without a Java account.

Two playit tunnels on the one agent:
- **Minecraft Java** tunnel → `127.0.0.1:25565` → PC Java players connect with the tunnel address.
- **Minecraft Bedrock (NetherNet)** tunnel → `127.0.0.1:19132` → phone/tablet/Windows/console Bedrock players connect with the tunnel hostname and port `19132`.

Geyser uses NetherNet with playit's NXS signaling (`signaling.mode: nxs`, endpoint `https://nethernet.playit.gg`), supplied as `GEYSER_*` environment variables that McPanel's Paper process inherits. No Geyser config file edits are needed.

Full step-by-step deploy, join addresses, and troubleshooting: [`mcpanel-crossplay/README.md`](mcpanel-crossplay/README.md).

```text
Render web service (2c-4g, 20 GB disk at /data)
  ├─ mcpanel      :$PORT  → https://<service>.onrender.com (panel, files, console, backups)
  ├─ playitd      outbound → playit.gg agent (Java + NetherNet tunnels)
  └─ Paper 26.x   127.0.0.1:25565
       ├─ Geyser   0.0.0.0:19132/udp (NetherNet, NXS → playit)
       └─ Floodgate (Bedrock auth, .Name prefixes)
```

Key points:
- The `render.yaml` Blueprint is at `mcpanel-crossplay/render.yaml`.
- `PLAYIT_SECRET_KEY` is prompted at Blueprint creation. Generate it at `https://playit.gg/account/setup/wizard/new-account/docker/docker-name`.
- After creating the NetherNet tunnel in playit, add its Geyser token as `GEYSER_BEDROCK_SIGNALING_NXS_TOKEN` in Render's Environment tab; the service redeploys and the server auto-starts with it.
- Set `enforce-secure-profile=false` in `server.properties` so Bedrock players can chat.
- Set McPanel's **Address players use** to the Java tunnel address. playit gives the Java and NetherNet tunnels different hostnames, while McPanel assumes one host differing only by port, so share the NetherNet tunnel hostname + port `19132` with Bedrock players directly rather than relying on the panel's auto Bedrock line.
- playit's NetherNet tunnel is experimental and currently free; Premium is optional. One agent and two tunnels fit the free tier.

## Route B - Java Edition only (background worker + playit plugin)

Architecture: Render background worker runs `itzg/minecraft-server` (Paper) with the official playit.gg plugin. The plugin opens an outbound tunnel to playit.gg, registers a public address, and forwards it to the server on loopback. Render never needs inbound TCP.

Cost at the defaults in `java-playit/render.yaml`:
- Worker `1c-2g`: $25/month. This is the realistic minimum for modern Paper with plugins.
- 4 GB disk: $1/month.
- Total: about $26/month. Bump disk to 10 GB ($2.50/mo) if you expect a long-lived world with backups.

Cheaper test tier: switch to `plan: 0.5c-512mb` ($7/mo) and `MEMORY: 320M`. It will boot, but 512 MB total is tight for Paper and may OOM with more than a couple of players. Not recommended for a long-lived server.

### Deploy

1. Push this folder to a GitHub repo. The repo root is `minecraft/`, so the Blueprint path for this service is `java-playit/render.yaml`.
2. Render Dashboard -> New -> Blueprint -> connect the repo -> Blueprint Path `java-playit/render.yaml` -> Apply.
3. Open the worker's Logs. On first boot the playit plugin prints a claim URL:
   `please visit: https://playit.gg/claim/<code>`
4. Open that URL, sign in to playit.gg, and accept the agent. The plugin stores the resulting `agent-secret` in its config on the persistent disk and creates the Minecraft Java tunnel automatically.
5. In the playit.gg dashboard (or `/playit tunnel list` in the server console) copy the public address, typically `something.gl.joinmc.link` or `something.playit.gg`.
6. Add that address in Minecraft Java Edition -> Multiplayer -> Add Server. No port needed if playit allocates the default one; if a port is shown, use `address:port`.

### Notes

- The `PLUGINS` env pins playit plugin `v1.1.2`. `v1.1.2` adds automatic tunnel management and real player IP forwarding.
- `ONLINE_MODE=true` means only genuine Mojang-authenticated accounts can join.
- To run the console from Render, use the service Shell (paid plans) and attach to the server, or manage via RCON/plugins.
- To back up, snapshot `/data` from the Render disk snapshots (Render takes daily snapshots, 7-day retention) or copy `world` out.
- Switch Paper to Fabric/Vanilla with `TYPE` if you do not want plugins. The playit plugin requires Paper/Spigot.
- This route plays Java only. For Bedrock/mobile players on the same world, use Route A.

## Route C - Free browser Minecraft (Eaglercraft, WSS)

Render's HTTPS port accepts WebSocket upgrades, so a Paper 1.12.2 server with the EaglerXServer plugin can accept Eaglercraft browser clients over `wss://<service>.onrender.com`. Vanilla Java and Bedrock clients cannot use this endpoint.

This is a testing toy: 512 MB RAM, 15-minute idle spin-down, and the world is wiped on spin-down, restart, or redeploy. No persistent disk is possible on Free.

### Deploy

1. Push repo to GitHub.
2. New -> Blueprint -> Blueprint Path `free-eaglercraft/render.yaml`.
3. Wait for the deploy. Open `https://<service-name>.onrender.com` first to wake it; the first boot downloads Paper and plugins and takes a few minutes.
4. Open an Eaglercraft client (e.g. https://eaglercraft.com/play, version 1.12.2) -> Multiplayer -> Add Server -> `wss://<service-name>.onrender.com`.
5. Register in-game with `/register <password>` and `/login <password>` (LoginSecurity).

### Notes

- `render-start.sh` exports Render's injected `PORT` as `SERVER_PORT` so Paper and EaglerXServer bind to the same port Render routes to.
- 512 MB requires the reduced JVM flags already in `render.yaml`: 256M heap cap, SerialGC, capped metaspace/code cache/direct memory, one active CPU, `MALLOC_ARENA_MAX=1`.
- Free services sleep after 15 minutes without inbound traffic. The first player to connect wakes it with about a one-minute delay; the world may be fresh again.
- Community reference setup: https://github.com/Igu2012/eaglerxserver-render

## Platform facts (December 2026)

- Every Render web service gets one public port. Render terminates TLS and forwards HTTP and WebSocket traffic to your app on `PORT` (default `10000`). Other ports are private-network only.
- First-party WebSocket docs: connections must use `wss://` over the public internet, and all public traffic (including WebSocket upgrades) routes to that single port.
- Background workers receive no inbound traffic at all, but can make outbound connections. They have no free tier: cheapest is `0.5c-512mb` at $7/month; `1c-2g` is $25/month.
- Web services on paid plans: `0.5c-512mb` $7/mo, `1c-2g` $25/mo, `2c-4g` $85/mo, `2c-8g` $135/mo, `4c-8g` $175/mo.
- Persistent disks cost $0.25/GB/month, attach only to paid services, are mounted root-owned, cap the service at one instance, and disable zero-downtime deploys. Deploy scripts must chown the mount or run as root.
- Render sends SIGTERM, then SIGKILL after 30 seconds by default; `maxShutdownDelaySeconds` raises this up to 300 seconds.
- Free web services: 0.1 CPU, 512 MB RAM, spin down after 15 minutes without inbound traffic (including WebSocket messages), cold start about one minute, and lose all filesystem changes on spin-down, restart, or redeploy. 750 free instance hours per workspace per month.

Sources:
- https://render.com/docs/web-services
- https://render.com/docs/free
- https://render.com/docs/compute-plans
- https://render.com/docs/disks
- https://render.com/docs/background-workers
- https://render.com/docs/websockets
- https://render.com/docs/blueprint-spec
- https://render.com/pricing
- https://github.com/Revise0592/McPanel
- https://playit.gg/support/use-geyser-with-playit/
- https://geysermc.org/wiki/geyser/setup/

## If Render is not a hard requirement

For a 24/7 Java + Bedrock server, a small VM with raw TCP/UDP is simpler and cheaper: a $5-6/month VPS or Oracle/AWS free-tier instance running Paper with Geyser + Floodgate and a public Java port plus a Bedrock port open for both TCP and UDP. Render makes sense if you specifically want Render-managed deploys and already pay for compute there.
