# Connecting the apps

Do these in order. Every app is at `http://localhost:<port>` on the server PC.

## Cheat sheet: what talks to what

Containers reach each other by **container name**, not `localhost`. The one exception is qBittorrent:
it lives inside the VPN container, so it's reached at **`gluetun`**. Plex runs on Windows itself,
which containers reach as **`host.docker.internal`**.

| From | To | Host | Port | Needs |
|---|---|---|---|---|
| Sonarr / Radarr / Lidarr | qBittorrent | `gluetun` | `8080` | qBittorrent username + password |
| Sonarr / Radarr / Lidarr | NZBGet | `nzbget` | `6789` | NZBGet username + password |
| Prowlarr | Sonarr | `sonarr` | `8989` | Sonarr API key |
| Prowlarr | Radarr | `radarr` | `7878` | Radarr API key |
| Prowlarr | Lidarr | `lidarr` | `8686` | Lidarr API key |
| Prowlarr | FlareSolverr | `flaresolverr` | `8191` | — |
| Bazarr | Sonarr / Radarr | `sonarr` / `radarr` | `8989` / `7878` | API keys |
| Seerr | Plex | `host.docker.internal` | `32400` | Plex sign-in |
| Seerr | Sonarr / Radarr | `sonarr` / `radarr` | `8989` / `7878` | API keys |
| Tautulli | Plex | `host.docker.internal` | `32400` | Plex sign-in |
| Sonarr / Radarr | Plex (library refresh) | `host.docker.internal` | `32400` | Plex sign-in |

**API keys:** in each app, Settings → General → Security → API Key (Bazarr: Settings → General).
Copy them into a password manager as you go.

**Paths** are the same in every container: `D:\data` on Windows = `/data` in Docker.

| Purpose | Inside the apps | On Windows (for Plex) |
|---|---|---|
| Torrent downloads | `/data/torrents/{movies,tv,music}` | `D:\data\torrents\...` |
| Usenet downloads | `/data/usenet/complete/{movies,tv,music}` | `D:\data\usenet\...` |
| Library | `/data/media/{movies,tv,music}` | `D:\data\media\...` |

---

## 1. qBittorrent (http://localhost:8080)

1. **First login.** Username `admin`. The temporary password is printed in the log:
   ```powershell
   docker logs qbittorrent 2>&1 | Select-String "temporary password"
   ```
2. Tools → Options → **Web UI**: set your own username and password (and save them; Sonarr etc. need
   them). Optionally tick *Bypass authentication for clients in whitelisted IP subnets* and add your
   LAN, e.g. `192.168.1.0/24`.
3. Options → **Downloads**:
   - *Default Save Path*: `/data/torrents`
   - *Keep incomplete torrents in*: leave unticked (simpler).
   - *Default Torrent Management Mode*: **Automatic**.
4. Options → **BitTorrent** → *Seeding Limits*: e.g. *When ratio reaches* `1`, or *seeding time*
   `1440` minutes, *then* **Remove torrent**. Imports are copies on Windows (no hardlinks), so this
   frees the duplicate copy.
5. Don't create categories by hand: Sonarr/Radarr create `tv` / `movies` in step 4.

## 2. NZBGet (optional, http://localhost:6789)

Default login `nzbget` / `tegbzn6789`. Change it under Settings → Security.

- Settings → Paths: *MainDir* `/data/usenet`, *DestDir* `/data/usenet/complete`, *InterDir*
  `/data/usenet/incomplete`.
- Settings → News-servers: your Usenet provider's server, port 563, encryption on, username/password.
- Settings → Categories: `movies`, `tv`, `music` (DestDir empty = `complete/<category>`).

## 3. Prowlarr (http://localhost:9696): indexers

1. First visit: choose *Forms (login page)* authentication and create a username/password.
2. **FlareSolverr:** Settings → Indexers → `+` → FlareSolverr. Tags: `flaresolverr`. Host:
   `http://flaresolverr:8191/`. Save.
3. **Indexers:** Indexers → Add Indexer, pick the ones you use (public ones like *1337x* or *The
   Pirate Bay*, or private trackers you have accounts on; Usenet indexers need accounts too). If an
   indexer says it's protected by Cloudflare, give it the `flaresolverr` tag. Test, Save.
4. Apps are connected in step 5, after Sonarr/Radarr exist.

## 4. Sonarr (http://localhost:8989) and Radarr (http://localhost:7878)

Same steps in each; differences in brackets. First visit: set up a login like Prowlarr.

1. **Media management** (Settings → Media Management, click *Show Advanced*):
   - *Rename Episodes* [*Rename Movies*]: on.
   - *Use Hardlinks instead of Copy*: on (it falls back to copying on Windows; harmless).
   - **Root Folders** → Add: `/data/media/tv` [`/data/media/movies`].
2. **Download client** (Settings → Download Clients → `+` → qBittorrent):
   - Host `gluetun`, Port `8080`, username/password from step 1.
   - Category `tv` [`movies`].
   - Test, Save.
   - NZBGet (optional): host `nzbget`, port `6789`, category `tv` [`movies`].
3. **Quality** (Settings → Profiles): the default *HD-1080p* profile is fine to start. 4K needs a lot
   of disk and transcodes badly; skip it unless the players support it.
4. Copy the **API key** (Settings → General).

**Lidarr** (optional, http://localhost:8686): the same, with root folder `/data/media/music` and
category `music`.

## 5. Prowlarr → apps

In Prowlarr: Settings → Apps → `+`:

| App | Prowlarr Server | App Server | API Key |
|---|---|---|---|
| Sonarr | `http://prowlarr:9696` | `http://sonarr:8989` | Sonarr's |
| Radarr | `http://prowlarr:9696` | `http://radarr:7878` | Radarr's |
| Lidarr | `http://prowlarr:9696` | `http://lidarr:8686` | Lidarr's |

Sync Level: *Full Sync*. Test, Save. Then System → Tasks → *Application Indexer Sync* → run. Each app
now lists the indexers under Settings → Indexers.

## 6. Plex libraries

In Plex (http://localhost:32400/web) → Settings → Libraries → Add Library:

| Type | Folder (Windows path) |
|---|---|
| Movies | `D:\data\media\movies` |
| TV Shows | `D:\data\media\tv` |
| Music | `D:\data\media\music` |

Never point Plex at `D:\data\torrents` (half-finished downloads end up in the library).

In Settings → Library: *Scan my library automatically* on.

## 7. Sonarr/Radarr → Plex (instant library updates)

In Sonarr and Radarr: Settings → Connect → `+` → **Plex Media Server**:
- Host `host.docker.internal`, Port `32400`.
- Click **Authenticate with Plex.tv**, sign in.
- *Update Library*: on. Test, Save.

## 8. Bazarr (http://localhost:6767): subtitles

1. Settings → General: set up a login.
2. Settings → Languages: add a language (e.g. English), create a *Languages Profile* with it, and set
   it as the default for series and movies.
3. Settings → Providers: add a couple, e.g. *OpenSubtitles.com* (free account) and *Podnapisi*.
4. Settings → Sonarr: enable, Address `sonarr`, Port `8989`, API key. Test, Save.
   Settings → Radarr: Address `radarr`, Port `7878`, API key. Test, Save.

## 9. Seerr (http://localhost:5055): requests

1. Sign in with Plex (the server owner's account).
2. Plex server: if it isn't found automatically, enter Hostname `host.docker.internal`, Port `32400`,
   SSL off. Save, then *Sync Libraries* and enable Movies/TV.
3. Radarr: Add Server → Hostname `radarr`, Port `7878`, API key, Test → choose quality profile *HD-1080p*
   and root folder `/data/media/movies`, tick *Default Server*. Save.
4. Sonarr: Hostname `sonarr`, Port `8989`, API key, Test → profile, root folder `/data/media/tv`,
   *Default Server*, *Season Folders* on. Save.
5. Settings → Users: *Import Plex Users*, and decide whether requests need approval.

## 10. Tautulli (http://localhost:8181)

The setup wizard asks for Plex: sign in with Plex, then Plex IP `host.docker.internal`, port `32400`,
SSL off. Verify, finish.

---

## Test the whole chain

1. In Seerr, request a small, popular, old movie.
2. Radarr → Activity → Queue: it should appear within a minute, sent to qBittorrent.
3. qBittorrent: it's downloading in category `movies`.
4. When done, Radarr imports it into `D:\data\media\movies\<Movie (Year)>\` and Plex shows it.

If a step stalls, the README's troubleshooting table covers the usual causes.
