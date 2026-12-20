# McPanel crossplay on Render — PC Java + mobile/console/Windows Bedrock

One Render **web service** runs:

- **McPanel v1.3.0** — web control panel on Render's HTTPS `$PORT` (console, files, TPS/RAM charts, players, backups, schedules, 2FA)
- **playitd v2.1.1** — outbound tunnels (no Render inbound TCP/UDP needed)
- **Paper** — one Java world, installed and managed from the panel
- **Geyser + Floodgate** — installed from the panel's Plugins tab, so Bedrock players join the same Paper world without a Java account

Players connect through two playit tunnels on the same agent:

| Players | playit tunnel | Local target | Client entry |
|---|---|---|---|
| PC Java Edition | **Minecraft Java** | `127.0.0.1:25565` | Java tunnel address (`host` or `host:port`) |
| iPhone, iPad, Android, Windows, console Bedrock | **Minecraft Bedrock (NetherNet)** | `127.0.0.1:19132` | NetherNet tunnel hostname + port `19132` |

Render only exposes the panel's HTTPS port. Java and Bedrock traffic leaves the container through `playitd`, so there is no router port forwarding and no public game port on Render.

## Cost (Render + playit, December 2026)

- `12c-24g` web service: current price is shown in the Render dashboard
- 20 GB persistent disk at `/data`: **$5/month** (`$0.25/GB/mo`)
- playit: free tier is enough for one agent and two tunnels. The **Minecraft Bedrock (NetherNet)** tunnel is marked experimental and currently free. playit Premium is optional at $3/month if a paid tunnel is needed.

Smaller group option: change `plan: 12c-24g` to `plan: 2c-4g` in `render.yaml` and set the server's memory to `2048`–`2560` MB in McPanel. For 2–4 players, `1c-2g` with a 10 GB disk and `1536` MB server memory is enough.

## Files

| File | Purpose |
|---|---|
| `Dockerfile` | Debian trixie-slim + pinned McPanel v1.3.0 + pinned playitd v2.1.1, SHA-256 verified |
| `docker-entrypoint.sh` | Fixes Render disk ownership, drops to UID 1000, starts `playitd` then McPanel on `:$PORT`, forwards SIGTERM for a clean world save |
| `render.yaml` | Render Blueprint: web service, `12c-24g`, 20 GB disk at `/data`, health check, Geyser env defaults |

The image is `linux/amd64` (both binaries are x86-64).

## Deploy

### 1. Get a playit agent secret

Sign in at playit.gg and either:

- **Link an existing third-party app flow:** playit.gg → **Agents** → **Link an app** → copy the 8-character code; submit it once with the agent's link API:
  ```sh
  curl -sS -X POST https://api.playit.gg/v1/agents/link/submit \
    -H 'Content-Type: application/json' \
    -d '{"code":"XXXXXXXX","agent_details":{"variant_id":"308943e8-faef-4835-a2ba-270351f72aa3","version_major":2,"version_minor":1,"version_patch":1},"platform":"linux"}'
  ```
  Approve the pending request in playit.gg → **Agents**. The response's `agent_secret_key` is the value for `PLAYIT_SECRET_KEY`. (This flow is in playit-agent PR #243, not yet in the v2.1.1 UI.)
- **Or** generate a Docker agent secret at `https://playit.gg/account/setup/wizard/new-account/docker/docker-name`.

Copy the secret. It goes into the Render environment variable `PLAYIT_SECRET_KEY`. Do not commit it.

### 2. Push this folder to GitHub and create the Blueprint

1. Push the repo containing `mcpanel-crossplay/` to GitHub.
2. Render Dashboard → **New** → **Blueprint** → pick the repo.
3. Blueprint Path: `mcpanel-crossplay/render.yaml` → **Apply**.
4. When asked for `PLAYIT_SECRET_KEY`, paste the agent secret from step 1.
5. Wait for the deploy to go live. Render logs show `playitd started` and `mcpanel listening on :10000`.

### 3. Create the panel admin

1. Open `https://<service-name>.onrender.com`.
2. Render → your service → **Logs** → copy the line:
   `First-time setup: open the panel in your browser and enter this code: XXXXX`
3. Enter the code, choose a username and password (8+ characters). Enable 2FA in the panel afterwards.

### 4. Install Paper and crossplay

1. In McPanel: **New server** → type **Paper** → version **26.3** (Geyser 2.12.2 supports Java 26.3; Paper 26.4.x crashes Geyser with `ClassNotFoundException: net.minecraft.commands.synchronization.ArgumentTypeInfos`) → name → memory `18432` on the `12c-24g` plan (`2048`–`2560` on smaller plans) → leave port blank (`25565`) → accept the Minecraft EULA → create.
2. Wait for the download/install task to finish. Do **not** start it yet if you want to finish configuration first.
3. Open the server → **Plugins** → search **ViaVersion** → **Install**. It lets Java 26.4.x clients connect to the 26.3 server while Geyser catches up.
4. Open **Plugins** → **Bedrock players** → **Install**. McPanel downloads the latest Geyser-Spigot and Floodgate-Spigot jars and assigns Bedrock port `19132`.
5. Open **Files** → `server.properties`, and set:
   ```properties
   enforce-secure-profile=false
   view-distance=8
   simulation-distance=6
   ```
   Save. This lets Bedrock players chat and keeps chunk rendering reasonable on phones. Keep `online-mode=true`; Floodgate handles Bedrock logins.
6. Open **Settings** → enable **Start with the panel** (`autoStart`). Leave **Address players use** (`joinAddress`) **blank** when the Java and Bedrock tunnels have different hostnames — setting it makes McPanel pass `GEYSER_BEDROCK_SIGNALING_ADVERTISE_ADDRESSES` with the Java host, which breaks Geyser's NetherNet advertising.

Geyser settings come from environment variables in `render.yaml`, which McPanel's child Java process inherits. You do not need to edit `config.yml`:

| Env var | Value | Effect |
|---|---|---|
| `GEYSER_BEDROCK_TRANSPORT` | `nethernet` | NetherNet transport (Bedrock 26.60+) |
| `GEYSER_BEDROCK_SIGNALING_MODE` | `nxs` | External signaling instead of a public TCP port |
| `GEYSER_BEDROCK_SIGNALING_NXS_ENDPOINT` | `https://nethernet.playit.gg` | playit's NXS signaling service |
| `GEYSER_BEDROCK_SIGNALING_STUN_DISCOVERY` | `false` | playit determines the public endpoint |
| `GEYSER_JAVA_AUTH_TYPE` | `floodgate` | Bedrock players need no Java account |
| `GEYSER_BEDROCK_SIGNALING_NXS_TOKEN` | *(added in step 6)* | Secret token for the NetherNet tunnel |

McPanel supplies `GEYSER_BEDROCK_PORT=19132` when it starts the server.

### 5. Create the two playit tunnels

The agent is already online in your playit account after step 2. Go to playit.gg → **Tunnels** → **New tunnel**.

**Tunnel 1 — Java players**

1. Type: **Minecraft Java**
2. Local IP: `127.0.0.1`, local port: `25565`
3. Finish and approve the tunnel if playit marks it "Waiting for approval" (agent-key tunnels start pending until the account owner clicks **Review → Approve**).
4. Copy the public address shown, e.g. `something.tun.ply.gg` (playit publishes a `_minecraft._tcp` SRV record pointing at the assigned port, so Java players can enter the hostname with no port; `host:port` also works). Leave McPanel's **Address players use** blank when the Bedrock tunnel uses a different hostname.

**Tunnel 2 — Bedrock / mobile players**

1. Type: **Minecraft Bedrock (NetherNet)** — specifically this type, not plain "Minecraft Bedrock".
2. Tick the experimental confirmation.
3. Local IP: `127.0.0.1`, local port: `19132`. Leave Proxy Protocol at **None**.
4. Finish. The tunnel page shows a hostname such as `something.tun.ply.gg`. This is the Bedrock server address; players always use port **19132** with it.
5. Click **Configuration help** → **Geyser** tab → copy. The pasted block contains the tunnel's `token` under `signaling.nxs.token`. Copy only the token value.

### 6. Give Geyser the tunnel token and start the server

1. Render Dashboard → your service → **Environment** → add:
   `GEYSER_BEDROCK_SIGNALING_NXS_TOKEN` = the token from step 5.
2. Save. Render redeploys the service. Because **Start with the panel** is on, McPanel restarts the Paper server automatically on the new container; otherwise press **Start** in McPanel.
3. Watch the server **Console** for:
   `Registered with the external signaling service. Players can join at https://something.tun.ply.gg:19132`

If that line is missing, see Troubleshooting.

## Join

**PC (Minecraft Java Edition)**
Multiplayer → Add Server → Server Address: the **Java tunnel** address from Tunnel 1.

**Phone, tablet, Windows or console (Minecraft Bedrock Edition)**
Play → Servers → Add Server →
- Server Address: the **NetherNet tunnel hostname** from Tunnel 2 (e.g. `something.tun.ply.gg`)
- Port: `19132`

Both land in the same Paper world, with shared chat, inventories, builds and mobs. Floodgate prefixes Bedrock names with a dot (e.g. `.Alex`).

## Panel notes

- **Bedrock address line in McPanel:** McPanel assumes Java and Bedrock share one hostname and only differ by port (`25565` vs `19132`); playit gives the two tunnels different hostnames (`something.tun.ply.gg` vs `something-else.tun.ply.gg`). Keep **Address players use** blank so the panel's Bedrock hostname line is the only wrong one; ignore it and give Bedrock players the NetherNet tunnel hostname + `19132`. (Setting `joinAddress` makes the panel's Java line right but makes Geyser advertise the wrong host over NetherNet, so don't.)
- **Whitelist:** If you turn the whitelist on, add Bedrock players from the server console with `fwhitelist add <BedrockGamertag>` (no leading dot). Java players use `/whitelist add <name>` or the Players tab.
- **Bedrock operators:** use `/op .<Gamertag>` in the console.
- **Backups:** McPanel's Backups tab handles manual/scheduled backups on the `/data` disk. Use a 6-hour schedule and keep 7 scheduled backups; manual backups are always kept. Render also snapshots the disk daily with 7-day retention.
- **World version changes:** Paper world and config data is versioned. Never downgrade an active world from a newer Paper build. Back up first, set `level-name` to a new folder so Paper creates a clean world, and regenerate `config/paper-global.yml` and `config/paper-world-defaults.yml` on the target version. The old world folder can remain on disk as an inactive archive.
- **Updates:** Plugin/version updates can be done from McPanel's Plugins tab. Geyser updates matter because Bedrock updates often; McPanel's Plugins tab pulls the latest Geyser/Floodgate builds.
- **Redeploys:** Disk-backed services get Render's default 30-second SIGTERM grace period (Render rejects `maxShutdownDelaySeconds` on services with a disk). The entrypoint forwards SIGTERM; McPanel stops servers and saves worlds immediately. Very large worlds can still hit the 30-second cutoff — keep backups on.
- **Panel exposure:** the panel is public on `https://<service>.onrender.com`. Use a strong password and enable TOTP 2FA. `PLAYIT_SECRET_KEY` and `GEYSER_BEDROCK_SIGNALING_NXS_TOKEN` are secrets; keep them in Render env vars only.

## Troubleshooting

| Symptom | Check |
|---|---|
| `PLAYIT_SECRET_KEY is not set` in Render logs | Add the playit agent secret to the Render service's Environment and redeploy. |
| playit dashboard shows the agent offline | Re-check `PLAYIT_SECRET_KEY`; check Render logs for `playitd error`. |
| Geyser fails to enable with `ClassNotFoundException: net.minecraft.commands.synchronization.ArgumentTypeInfos` | Use Paper 26.3 (Geyser's supported Java version) and add ViaVersion for 26.4.x Java clients. |
| `Loading a newer configuration than is supported` or `Deserialized chunk ... produced null` | The world/config came from a newer Paper version. Back up, stop the server, choose a new `level-name`, and regenerate the two Paper YAML files under `config/` on Paper 26.3. Do not reuse the newer world. |
| Geyser warns `Only private/shared or local addresses are advertised` with playit NetherNet | This warning is benign for the **Minecraft Bedrock (NetherNet)** tunnel. playit's signaling handles the public endpoint; players still use the tunnel hostname and port `19132`. |
| Geyser logs `Could not register with the external signaling service ... (403 registration_disabled)` | The value in `GEYSER_BEDROCK_SIGNALING_NXS_TOKEN` is an agent secret or wrong key, not the NetherNet tunnel token. Copy the token from the tunnel's **Configuration help → Geyser** tab. |
| playitd logs `InvalidAgentKey` / `The configured playit secret is no longer valid` | `PLAYIT_SECRET_KEY` is revoked or not an agent secret. Generate a fresh Docker agent key in the playit wizard and update the Render env var. |
| Console never prints `Registered with the external signaling service` | Confirm `GEYSER_BEDROCK_SIGNALING_NXS_TOKEN` is set in Render and the server was restarted after adding it. Confirm env vars from `render.yaml` exist. Update Geyser from the Plugins tab. |
| Bedrock gets a "Door" error / cannot connect | Tunnel type must be **Minecraft Bedrock (NetherNet)**, local port `19132`, client using the NetherNet hostname with port `19132`, Geyser transport `nethernet`. |
| Bedrock joins but cannot chat | Set `enforce-secure-profile=false` in `server.properties` and restart the server. |
| Bedrock player is told they are not whitelisted | Run `fwhitelist add <BedrockGamertag>` in the console, or turn the whitelist off in McPanel. |
| Java cannot connect | Use the exact Java tunnel address, including its port if playit shows one. Confirm the Paper server is running and tunnel's local target is `127.0.0.1:25565`. |
| Panel pages feel slow | Check Render's region/network latency separately from game TPS. The panel's HTML is dynamic; static CSS/JS is cacheable for one year. |
| The JVM is OOM-killed | Lower the McPanel memory setting and leave several GB for the JVM, plugins, McPanel and playitd. On `12c-24g`, `18432` MB leaves about 6 GB outside the Java heap. |

## Sources

- McPanel v1.3.0: https://github.com/Revise0592/McPanel (NetherNet `GEYSER_*` env handling in `internal/mc/instance.go`; Geyser/Floodgate install in `internal/geyser/geyser.go`)
- playit agent v2.1.1: https://github.com/playit-cloud/playit-agent/releases/tag/v2.1.1
- playit Geyser guide: https://playit.gg/support/use-geyser-with-playit/
- playit NetherNet / NXS notes: https://github.com/playit-cloud/playit-agent/releases/tag/v1.2.0
- Geyser setup (NetherNet): https://geysermc.org/wiki/geyser/setup/
- Geyser 2.12.2 config/env overrides: https://github.com/GeyserMC/Geyser/blob/master/core/src/main/java/org/geysermc/geyser/configuration/EnvironmentOverrides.java
- Render Blueprint spec (disk ownership, `maxShutdownDelaySeconds`, plans): https://render.com/docs/blueprint-spec and https://render.com/docs/disks
