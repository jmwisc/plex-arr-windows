# Plex + *arr stack on Windows with Docker

A home media server on one Windows PC:

| App | What it does | Address after setup |
|---|---|---|
| **Plex** | Plays your library on TVs, phones, browsers | http://localhost:32400/web |
| **Seerr** | Request page: pick a movie/show, it gets added automatically | http://localhost:5055 |
| **Sonarr** | Finds, downloads and organises TV shows | http://localhost:8989 |
| **Radarr** | Same for movies | http://localhost:7878 |
| **Prowlarr** | Manages indexers (search sites) for Sonarr and Radarr | http://localhost:9696 |
| **qBittorrent** | Torrent client | http://localhost:8080 |
| **NZBGet** *(optional)* | Usenet client (needs a paid Usenet provider) | http://localhost:6789 |
| **Bazarr** | Downloads subtitles | http://localhost:6767 |
| **Tdarr** | Re-encodes the library to H.265 to save disk space | http://localhost:8265 |
| **Dockhand** | Docker web UI; updates all containers automatically every night | http://localhost:3000 |
| **Nginx Proxy Manager** *(optional)* | HTTPS addresses like `https://sonarr.media.example.com` with Let's Encrypt certificates ([NPM.md](NPM.md)) | http://localhost:81 |
| **NordLynx** | NordVPN (WireGuard) tunnel for the download apps; no web page | — |
| **FlareSolverr** | Helper for Prowlarr; no web page | — |

From other devices on the network, replace `localhost` with the PC's IP address.

How they fit together (the full wiring is in **[CONNECTING.md](CONNECTING.md)**):

```
                ┌──────────── NordVPN tunnel (nordlynx) ─────────────┐
 Seerr ─request─┼─► Sonarr / Radarr ◄── Prowlarr (+FlareSolverr)      │
                │       │      ▲                                     │
                │ "get" │      │ "done"         Bazarr (subtitles)   │
                │       ▼      │                                     │
                │   qBittorrent / NZBGet                             │
                └───────┼────────────────────────────────────────────┘
                        ▼
      D:\data\torrents ──(Sonarr/Radarr move + rename)──► D:\data\media ──► Plex
                                                              ▲
                                                Tdarr (shrinks files in place)
```

Only use this for content you have the right to download.

> **Using Claude to deploy?** Point it at this repo. [CLAUDE.md](CLAUDE.md) tells it what to do, what
> to check, and which steps need a person.

---

## Design choices (and why)

- **Plex runs natively on Windows, not in Docker.** Docker Desktop on Windows can't give containers
  Intel Quick Sync, and its networking makes Plex's discovery and remote access awkward. The Windows
  app gets hardware transcoding and works out of the box.
- **The download apps live inside the VPN.** Prowlarr, Sonarr, Radarr, Bazarr, qBittorrent and NZBGet
  share the `nordlynx` container's network. All their internet traffic goes through NordVPN, and if
  the VPN isn't up they have no internet at all (nothing leaks). Because they share one network, they
  reach each other at `localhost:<port>`.
- **One data folder for everything** (`D:\data` by default), downloads and media side by side. The
  apps all see it as `/data`, so paths match everywhere and no "remote path mappings" are needed.
- **App settings live in Docker volumes, not Windows folders.** The apps (and Tdarr) use SQLite
  databases, which get locked or corrupted on Windows-folder mounts. Back them up with
  `scripts\backup.ps1`.
- **Dockhand keeps everything updated** nightly, and can hold back new images that have critical or
  high-severity vulnerabilities.

---

## 1. Prepare Windows

1. **Windows 10 22H2 or Windows 11**, 16 GB RAM recommended, a big drive for media.
2. **Never sleep:** Settings → System → Power → Screen and sleep → *When plugged in, put my device
   to sleep after* → **Never**.
3. **Install WSL2.** In an admin PowerShell: `wsl --install`, then reboot.
4. **Install Docker Desktop** from https://www.docker.com/products/docker-desktop/. In its Settings:
   - General → *Use the WSL 2 based engine* (on), *Start Docker Desktop when you sign in* (on).
   - Resources → leave the defaults.
5. **Install Git** (https://git-scm.com/download/win), or download this repo as a ZIP from GitHub.
6. **Give the PC a fixed IP** in your router (DHCP reservation), so bookmarks and apps keep working.
7. **A NordVPN subscription.**

> Docker Desktop and Plex only run while a user is signed in. For a dedicated server, set Windows to
> sign in automatically (`netplwiz`, or Sysinternals Autologon) and lock the screen afterwards.

## 2. Install Plex

1. Download **Plex Media Server for Windows** from https://www.plex.tv/media-server-downloads/
   and install it. It opens http://localhost:32400/web; sign in with (or create) a Plex account and
   name the server.
2. Skip adding libraries for now (the folders are created in step 3).
3. With Plex Pass and a supported GPU: Settings → Transcoder → *Use hardware acceleration when
   available* (on).

## 3. Get the stack and fill in `.env`

In PowerShell:

```powershell
cd C:\
git clone https://github.com/jmwisc/plex-arr-windows.git mediastack
cd C:\mediastack
copy .env.example .env
notepad .env
```

Set `TZ` (e.g. `America/New_York`), `DATA_ROOT` (e.g. `D:/data`, **forward slashes**), and
`COMPOSE_PROFILES` (`usenet` for NZBGet, `proxy` for Nginx Proxy Manager; comma-separated). Leave the other values as they are. Save and close.

**NordVPN key:** NordLynx needs your account's WireGuard private key, which NordVPN only gives out
through its API:

1. Go to https://my.nordaccount.com → NordVPN → **Set up NordVPN manually** → **Generate new token**
   (30 days is fine; the key keeps working after the token expires). Copy the token.
2. Run this and paste the token when asked (it's hidden as you type):
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts\get-nordvpn-key.ps1
   ```
   It writes the key into `.env` without showing it.

**Folders** (also generates Dockhand's database password into `.env`):

```powershell
powershell -ExecutionPolicy Bypass -File scripts\make-folders.ps1
```

```
D:\data
├── torrents\     movies  tv               ← qBittorrent downloads here
├── usenet\       complete\{movies,tv}  incomplete
├── media\        movies  tv               ← the library Plex reads
└── tdarr-cache\                           ← Tdarr's scratch space
```

`.env` now holds secrets. Don't share it or commit it.

## 4. Start it

```powershell
cd C:\mediastack
docker compose pull
docker compose up -d
docker compose ps
```

All containers should say `running` (seerr also `healthy`) within a minute or two.
The first time, Windows may ask whether Docker can use the network: allow **Private networks**.

**Check the VPN works:**

```powershell
docker logs nordlynx --tail 30                         # should end without errors
docker exec qbittorrent curl -s https://ipinfo.io/ip   # must NOT be your home IP
(Invoke-RestMethod https://ipinfo.io/ip)               # your home IP, for comparison
```

## 5. Connect the apps

Follow **[CONNECTING.md](CONNECTING.md)**, in order: qBittorrent, Prowlarr, Sonarr/Radarr, Plex,
Bazarr, Seerr, then Tdarr and Dockhand. Allow about an hour the first time.

## 6. Optional: HTTPS addresses

To use names like `https://requests.media.example.com` with trusted Let's Encrypt certificates
instead of `http://<ip>:<port>`, follow **[NPM.md](NPM.md)**. You need a domain with DNS at
Cloudflare (or another supported provider); nothing gets opened to the internet.

## 7. Use it

- Family and friends: share the Plex server with them (Plex → Settings → Manage Library Access),
  then they request things at `http://<pc-ip>:5055` and sign in with their Plex account.
- Requests go Seerr → Sonarr/Radarr → qBittorrent → `D:\data\media` → Plex, usually within minutes
  to hours depending on availability. Tdarr later shrinks the files overnight.

---

## Maintenance

| Task | How |
|---|---|
| Updates | Automatic, nightly, by Dockhand (CONNECTING.md §9). By hand: `docker compose pull; docker compose up -d; docker image prune -f` |
| Update Plex | Settings → General → *Update automatically*, or reinstall |
| Back up settings | `powershell -ExecutionPolicy Bypass -File scripts\backup.ps1`, then copy `backups\` off the PC |
| See logs | `docker logs <name> --tail 100`, or Dockhand → Containers → Logs |
| Restart one app | `docker compose restart sonarr` |
| Stop / start all | `docker compose stop` / `docker compose start` |

Sonarr, Radarr and Prowlarr also make their own weekly backups (System → Backup).

## Troubleshooting

| Problem | Fix |
|---|---|
| Prowlarr/Sonarr/Radarr/Bazarr/qBittorrent all unreachable or offline | The VPN container is down or was recreated (e.g. by an update). `docker logs nordlynx --tail 50`. Then `docker compose up -d --force-recreate` so the apps reattach to the new nordlynx. |
| nordlynx logs mention the key or "unauthorized" | Run `scripts\get-nordvpn-key.ps1` again with a fresh token, then `docker compose up -d --force-recreate`. |
| qBittorrent asks for a password you never set | The first-run password is in `docker logs qbittorrent` (see CONNECTING.md). |
| Seerr can't reach Sonarr/Radarr | Hostname must be `nordlynx` (not `sonarr`). Check `LAN_SUBNETS` in `.env` includes `172.16.0.0/12`, then `docker compose up -d --force-recreate`. |
| Seerr won't start / "permission denied" in `docker logs seerr` | `docker compose stop seerr; docker run --rm -v mediastack_seerr-config:/c alpine chown -R 1000:1000 /c; docker compose start seerr` |
| Downloads finish but never show up in Plex | Sonarr/Radarr → Activity → Queue shows the import error. Check the Plex library points at `D:\data\media\...` and the Plex connection in Sonarr/Radarr (CONNECTING.md §6). |
| Imports copy instead of move, using double space | Expected on Windows: Docker Desktop can't hardlink on Windows drives, so files still seeding in `torrents\` are copied into `media\`. The seeding limit in qBittorrent (CONNECTING.md §1) removes the extra copy. |
| Tdarr is very slow / the PC is busy all day | CPU encoding is slow. Limit Tdarr to night hours and 1 worker (CONNECTING.md §8), or use an NVIDIA GPU. |
| Everything is down after a reboot | Someone needs to be signed in for Docker Desktop to start (see step 1). |

## Files

| File | Purpose |
|---|---|
| `docker-compose.yml` | All containers |
| `.env.example` | Template for `.env` (settings and secrets, never committed) |
| `scripts/get-nordvpn-key.ps1` | Fetches the NordLynx private key into `.env` |
| `scripts/make-folders.ps1` | Creates the `D:\data` layout and Dockhand's DB password |
| `scripts/backup.ps1` | Backs up all app settings |
| `CONNECTING.md` | Step-by-step wiring of the apps, Tdarr and Dockhand |
| `NPM.md` | Optional HTTPS with Nginx Proxy Manager and Let's Encrypt |
| `CLAUDE.md` | Instructions for deploying with Claude |
