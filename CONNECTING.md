# Connecting the apps

Do these in order. Every app is at `http://localhost:<port>` on the server PC.

## Cheat sheet: what talks to what

Prowlarr, Sonarr, Radarr, Bazarr, qBittorrent, NZBGet and FlareSolverr all share the VPN container's
network, so **they reach each other at `localhost`**. Apps outside the VPN (Seerr) reach them at
**`nordlynx`**. Plex runs on Windows itself, which containers reach as **`host.docker.internal`**.

| From | To | Host | Port | Needs |
|---|---|---|---|---|
| Sonarr / Radarr | qBittorrent | `localhost` | `8080` | qBittorrent username + password |
| Sonarr / Radarr | NZBGet | `localhost` | `6789` | NZBGet username + password |
| Prowlarr | Sonarr | `localhost` | `8989` | Sonarr API key |
| Prowlarr | Radarr | `localhost` | `7878` | Radarr API key |
| Prowlarr | FlareSolverr | `localhost` | `8191` | — |
| Bazarr | Sonarr / Radarr | `localhost` | `8989` / `7878` | API keys |
| Sonarr / Radarr | Plex (library refresh) | `host.docker.internal` | `32400` | Plex sign-in |
| Seerr | Plex | `host.docker.internal` | `32400` | Plex sign-in |
| Seerr | Sonarr / Radarr | `nordlynx` | `8989` / `7878` | API keys |

**API keys:** in each app, Settings → General → Security → API Key (Bazarr: Settings → General).
Keep them in a password manager as you go.

**Paths** are the same in every container: `D:\data` on Windows = `/data` in Docker.

| Purpose | Inside the apps | On Windows (for Plex) |
|---|---|---|
| Torrent downloads | `/data/torrents/{movies,tv}` | `D:\data\torrents\...` |
| Usenet downloads | `/data/usenet/complete/{movies,tv}` | `D:\data\usenet\...` |
| Library | `/data/media/{movies,tv}` | `D:\data\media\...` |

---

## 1. qBittorrent (http://localhost:8080)

1. **First login.** Username `admin`. The temporary password is printed in the log:
   ```powershell
   docker logs qbittorrent 2>&1 | Select-String "temporary password"
   ```
2. Tools → Options → **Web UI**: set your own username and password (Sonarr/Radarr need them).
3. Options → **Downloads**:
   - *Default Save Path*: `/data/torrents`
   - *Default Torrent Management Mode*: **Automatic**.
4. Options → **BitTorrent** → *Seeding Limits*: e.g. *When ratio reaches* `1` or *seeding time*
   `1440` minutes, *then* **Remove torrent**. Imports are copies on Windows (no hardlinks), so this
   frees the duplicate.
5. Don't create categories by hand: Sonarr/Radarr create `tv` / `movies` in step 4.

**NZBGet** (optional, http://localhost:6789): default login `nzbget` / `tegbzn6789`; change it under
Settings → Security. Settings → Paths: *MainDir* `/data/usenet`, *DestDir* `/data/usenet/complete`,
*InterDir* `/data/usenet/incomplete`. Settings → News-servers: your provider (port 563, encryption on).
Settings → Categories: `movies`, `tv`.

## 2. Prowlarr (http://localhost:9696): indexers

1. First visit: choose *Forms (login page)* authentication and create a username/password.
2. **FlareSolverr:** Settings → Indexers → `+` → FlareSolverr. Tags: `flaresolverr`. Host:
   `http://localhost:8191/`. Save.
3. **Indexers:** Indexers → Add Indexer, pick the ones you use (public ones, private trackers you have
   accounts on, or Usenet indexers). If one says it's behind Cloudflare, give it the `flaresolverr`
   tag. Test, Save.
4. Apps are connected in step 4, after Sonarr/Radarr are set up.

## 3. Sonarr (http://localhost:8989) and Radarr (http://localhost:7878)

Same steps in each; Radarr's values in brackets. First visit: set up a login like Prowlarr.

1. **Media management** (Settings → Media Management, click *Show Advanced*):
   - *Rename Episodes* [*Rename Movies*]: on.
   - *Use Hardlinks instead of Copy*: on (falls back to copying on Windows; harmless).
   - **Root Folders** → Add: `/data/media/tv` [`/data/media/movies`].
2. **Download client** (Settings → Download Clients → `+` → qBittorrent):
   - Host `localhost`, Port `8080`, the username/password from step 1.
   - Category `tv` [`movies`]. Test, Save.
   - NZBGet (optional): host `localhost`, port `6789`, category `tv` [`movies`].
3. **Quality** (Settings → Profiles): *HD-1080p* is a good start. 4K uses a lot of disk.
4. Copy the **API key** (Settings → General).

## 4. Prowlarr → Sonarr/Radarr

In Prowlarr: Settings → Apps → `+`:

| App | Prowlarr Server | App Server | API Key |
|---|---|---|---|
| Sonarr | `http://localhost:9696` | `http://localhost:8989` | Sonarr's |
| Radarr | `http://localhost:9696` | `http://localhost:7878` | Radarr's |

Sync Level *Full Sync*. Test, Save. Then System → Tasks → *Application Indexer Sync* → run. Sonarr
and Radarr now list the indexers under Settings → Indexers.

## 5. Plex libraries

In Plex (http://localhost:32400/web) → Settings → Libraries → Add Library:

| Type | Folder (Windows path) |
|---|---|
| Movies | `D:\data\media\movies` |
| TV Shows | `D:\data\media\tv` |

Never point Plex at `D:\data\torrents` or `D:\data\tdarr-cache`. In Settings → Library: *Scan my
library automatically* on.

## 6. Sonarr/Radarr → Plex (instant library updates)

In Sonarr and Radarr: Settings → Connect → `+` → **Plex Media Server**:
- Host `host.docker.internal`, Port `32400`.
- **Authenticate with Plex.tv**, sign in.
- *Update Library*: on. Test, Save.

## 7. Bazarr (http://localhost:6767): subtitles

1. Settings → General: set up a login.
2. Settings → Languages: add a language, create a *Languages Profile* with it, and make it the default
   for series and movies.
3. Settings → Providers: add a couple, e.g. *OpenSubtitles.com* (free account) and *Podnapisi*.
4. Settings → Sonarr: enable, Address `localhost`, Port `8989`, API key. Test, Save.
   Settings → Radarr: Address `localhost`, Port `7878`, API key. Test, Save.

## Seerr (http://localhost:5055): requests

1. Sign in with Plex (the server owner's account).
2. Plex server: if not found automatically, Hostname `host.docker.internal`, Port `32400`, SSL off.
   Save, *Sync Libraries*, enable Movies and TV.
3. Radarr: Add Server → Hostname **`nordlynx`**, Port `7878`, API key, Test → profile *HD-1080p*,
   root folder `/data/media/movies`, *Default Server*. Save.
4. Sonarr: Hostname **`nordlynx`**, Port `8989`, API key, Test → profile, root folder
   `/data/media/tv`, *Default Server*, *Season Folders* on. Save.
5. Settings → Users: *Import Plex Users*, and decide whether requests need approval.

## 8. Tdarr (http://localhost:8265): shrink the library

Tdarr re-encodes video to H.265 (HEVC), which is typically 40–60% smaller at similar quality. It
replaces each file in place and Plex picks up the new one. Every Plex app plays H.265, but older
devices may need Plex to transcode it.

1. **Node:** on the Home tab the node `InternalNode` should be online. Set its workers: *Transcode
   CPU* `1` (or *Transcode GPU* `1` with NVIDIA), everything else `0` to start.
2. **Libraries** → `+ Library`, once for Movies and once for TV:
   - *Source*: `/data/media/movies` [`/data/media/tv`]. Tick *Folder watch*.
   - *Transcode cache*: `/temp`.
   - *Transcode options*: choose a ready-made flow/plugin stack that converts to HEVC and skips files
     that already are. With an NVIDIA GPU use an NVENC plugin; otherwise a CPU (libx265) one.
   - *Schedule*: only allow overnight hours (e.g. 01:00–07:00), so the PC stays responsive.
3. Start with one library and check a few converted files play well in Plex before enabling the rest.
4. **Health check** results and space saved are on the Home and Statistics tabs.

Sonarr and Radarr notice the file changed and update it on their side; they won't re-download it as
long as the quality profile's cutoff was already met.

## 9. Dockhand (http://localhost:3000): automatic updates

1. First visit: create the admin account.
2. The local Docker is added automatically (environment `local`; if not, Environments → add *Local*
   using the socket `/var/run/docker.sock`). Containers shows the whole stack.
3. **Nightly updates:** Settings → Environments → `local` → *Update check*: enable, schedule e.g.
   `03:30` daily, **auto-update** on, and set the vulnerability rule to hold back images with
   **critical or high** CVEs (those show as *blocked* in Dockhand for a manual look).
4. **The VPN caveat:** when Dockhand updates `nordlynx`, the apps behind it lose their network until
   they're recreated. If they're offline the morning after an update, run
   `docker compose up -d --force-recreate` in `C:\mediastack` (or recreate them in Dockhand).

Don't use Dockhand to delete volumes: they hold every app's settings.

---

## Test the whole chain

1. In Seerr, request a small, popular, old movie.
2. Radarr → Activity → Queue: it appears within a minute, sent to qBittorrent.
3. qBittorrent: downloading in category `movies`.
4. When done, Radarr imports it into `D:\data\media\movies\<Movie (Year)>\` and Plex shows it.
5. Later (overnight), Tdarr re-encodes it; the file shrinks and still plays.

If a step stalls, the README's troubleshooting table covers the usual causes.
