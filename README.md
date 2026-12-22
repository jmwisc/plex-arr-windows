# Plex + *arr stack on Windows with Docker

A home media server on one Windows PC:

| App | What it does | Address after setup |
|---|---|---|
| **Plex** | Plays your library on TVs, phones, browsers | http://localhost:32400/web |
| **Seerr** | Request page: pick a movie/show, it gets added automatically | http://localhost:5055 |
| **Sonarr** | Finds, downloads and organises TV shows | http://localhost:8989 |
| **Radarr** | Same for movies | http://localhost:7878 |
| **Lidarr** *(optional)* | Same for music | http://localhost:8686 |
| **Prowlarr** | Manages indexers (search sites) for all the apps above | http://localhost:9696 |
| **qBittorrent** | Torrent client, behind a VPN with a kill switch | http://localhost:8080 |
| **NZBGet** *(optional)* | Usenet client (needs a paid Usenet provider) | http://localhost:6789 |
| **Bazarr** | Downloads subtitles | http://localhost:6767 |
| **Tautulli** | Plex watch history and stats | http://localhost:8181 |
| **FlareSolverr** | Helper for Prowlarr; no web page | — |

From other devices on the network, replace `localhost` with the PC's IP address.

How they fit together (the full wiring is in **[CONNECTING.md](CONNECTING.md)**):

```
 Seerr ──requests──► Sonarr / Radarr ◄──indexers── Prowlarr (+FlareSolverr)
                         │      ▲
              "download" │      │ "done"
                         ▼      │
                 qBittorrent (inside the VPN: gluetun)
                         │
          D:\data\torrents ──(Sonarr/Radarr move + rename)──► D:\data\media ──► Plex
```

Only use this for content you have the right to download.

> **Using Claude to deploy?** Point it at this repo. [CLAUDE.md](CLAUDE.md) tells it what to do, what
> to check, and which steps need a person.

---

## Design choices (and why)

- **Plex runs natively on Windows, not in Docker.** Docker Desktop on Windows can't give containers
  Intel Quick Sync, and its networking makes Plex's discovery and remote access awkward. The Windows
  app gets hardware transcoding and works out of the box.
- **Only qBittorrent goes through the VPN.** If the VPN drops, gluetun blocks qBittorrent's traffic
  instead of leaking your real IP. Prowlarr, Sonarr etc. stay off the VPN, because many indexers and
  metadata sites block VPN addresses.
- **One data folder for everything** (`D:\data` by default) with downloads and media side by side.
  The apps all see it as `/data`, so paths match everywhere and no "remote path mappings" are needed.
- **App settings live in Docker volumes, not Windows folders.** The apps use SQLite databases, which
  get locked or corrupted on Windows-folder mounts. Back them up with `scripts\backup.ps1`.
- **Optional apps** (Lidarr, NZBGet) are Compose *profiles*, switched on in `.env`.

---

## 1. Prepare Windows

1. **Windows 10 22H2 or Windows 11**, 16 GB RAM recommended, a big drive for media.
2. **Never sleep:** Settings → System → Power → Screen and sleep → *When plugged in, put my device
   to sleep after* → **Never**.
3. **Install WSL2.** In an admin PowerShell: `wsl --install`, then reboot.
4. **Install Docker Desktop** from https://www.docker.com/products/docker-desktop/. In its Settings:
   - General → *Use the WSL 2 based engine* (on), *Start Docker Desktop when you sign in* (on).
   - Resources → leave the defaults (Docker can use half the RAM).
5. **Install Git** (https://git-scm.com/download/win) if you want to clone this repo; otherwise
   download it as a ZIP from GitHub.
6. **Give the PC a fixed IP** in your router (DHCP reservation), so bookmarks and apps keep working.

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
git clone https://github.com/<owner>/<this-repo>.git mediastack
cd C:\mediastack
copy .env.example .env
notepad .env
```

Fill in:

- `TZ`: your time zone, e.g. `America/New_York`.
- `DATA_ROOT`: where media and downloads go, e.g. `D:/data` (**forward slashes**).
- `COMPOSE_PROFILES`: `music` and/or `usenet` if you want Lidarr / NZBGet.
- `LAN_SUBNETS`: usually `192.168.0.0/16` is fine.
- **VPN settings.** Find your provider in the
  [gluetun wiki](https://github.com/qdm12/gluetun-wiki/tree/main/setup/providers). For NordVPN with
  OpenVPN: `VPN_SERVICE_PROVIDER=nordvpn`, `VPN_TYPE=openvpn`, and `OPENVPN_USER` /
  `OPENVPN_PASSWORD` set to the **service credentials** from the Nord account page (not the normal
  login).

`.env` holds passwords. Don't share it or commit it.

Then create the folders:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\make-folders.ps1
```

This creates:

```
D:\data
├── torrents\  movies  tv  music          ← qBittorrent downloads here
├── usenet\    complete\{movies,tv,music}  incomplete
└── media\     movies  tv  music          ← the library Plex reads
```

## 4. Start it

```powershell
cd C:\mediastack
docker compose pull
docker compose up -d
docker compose ps
```

All containers should say `running` (gluetun and seerr also `healthy`) within a minute or two.
The first time, Windows may ask whether Docker can use the network: allow **Private networks**.

**Check the VPN works:**

```powershell
docker logs gluetun --tail 30            # look for "Public IP address is ..." (the VPN's IP)
docker exec qbittorrent curl -s https://ipinfo.io/ip   # must NOT be your home IP
```

## 5. Connect the apps

Follow **[CONNECTING.md](CONNECTING.md)**, in order. It covers qBittorrent's first login, Prowlarr
indexers, Sonarr/Radarr, Plex libraries, Bazarr, Seerr and Tautulli. Allow about an hour the first time.

## 6. Use it

- Family and friends: share the Plex server with them (Plex → Settings → Manage Library Access),
  then they request things at `http://<pc-ip>:5055` and sign in with their Plex account.
- Requests go Seerr → Sonarr/Radarr → qBittorrent → `D:\data\media` → Plex, usually within minutes
  to hours depending on availability.

---

## Maintenance

| Task | How |
|---|---|
| Update all apps | `cd C:\mediastack; docker compose pull; docker compose up -d; docker image prune -f` |
| Update Plex | Plex updates itself when told to (Settings → General → Update automatically), or reinstall |
| Back up settings | `powershell -ExecutionPolicy Bypass -File scripts\backup.ps1`, then copy `backups\` off the PC |
| See logs | `docker logs <name> --tail 100` (names: `docker compose ps`) |
| Restart one app | `docker compose restart sonarr` |
| Stop / start all | `docker compose stop` / `docker compose start` |

Sonarr, Radarr, Lidarr and Prowlarr also make their own weekly backups (System → Backup).

## Troubleshooting

| Problem | Fix |
|---|---|
| qBittorrent web UI unreachable, or it has no internet | The VPN is down or gluetun restarted. `docker logs gluetun --tail 50` (usually wrong credentials or server). After gluetun restarts, run `docker compose restart qbittorrent`. |
| qBittorrent asks for a password you never set | The first-run password is in `docker logs qbittorrent` (see CONNECTING.md). |
| Seerr won't start / "permission denied" in `docker logs seerr` | `docker compose stop seerr; docker run --rm -v mediastack_seerr-config:/c alpine chown -R 1000:1000 /c; docker compose start seerr` |
| Sonarr/Radarr: "download client unavailable" | Host must be `gluetun`, port `8080` (not `qbittorrent` or `localhost`). |
| Downloads finish but never show up in Plex | Check Sonarr/Radarr → Activity → Queue for an import error. Check the Plex library points at `D:\data\media\...` and the Plex connection in Sonarr/Radarr (CONNECTING.md §7). |
| Imports copy instead of move, using double space | Expected on Windows: Docker Desktop can't hardlink on Windows drives, so files seeding in `torrents\` are copied into `media\`. Set a seeding limit in qBittorrent (CONNECTING.md §1) so torrents are removed when done. |
| Everything is down after a reboot | Someone needs to be signed in for Docker Desktop to start (see step 1). |
| A container shows `unhealthy` or keeps restarting | `docker logs <name> --tail 100`. |

## Files

| File | Purpose |
|---|---|
| `docker-compose.yml` | All containers |
| `.env.example` | Template for `.env` (settings and secrets, never committed) |
| `scripts/make-folders.ps1` | Creates the `D:\data` layout |
| `scripts/backup.ps1` | Backs up all app settings |
| `CONNECTING.md` | Step-by-step wiring of the apps |
| `CLAUDE.md` | Instructions for deploying with Claude |
