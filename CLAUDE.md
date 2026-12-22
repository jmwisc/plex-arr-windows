# Instructions for Claude: deploying this stack

You're helping someone set up the Plex + *arr stack in this repo on a **Windows** PC with Docker
Desktop. The human guide is `README.md` (install) and `CONNECTING.md` (wiring the apps). Follow them;
this file adds what you need to do it safely and check your work.

## Environment

- Shell is **PowerShell** on Windows (Claude Code on Windows, or the user pasting commands). Use
  PowerShell syntax: `;` not `&&` on Windows PowerShell 5.1, `Select-String` not `grep`,
  `$env:VAR`, backslash paths for Windows, forward slashes inside `.env` and compose.
- The repo is expected at `C:\mediastack` (any folder works; run `docker compose` from it).
- Plex is a **native Windows app**, not a container. Containers reach it at
  `host.docker.internal:32400`.
- Container-to-container addresses: by container name (`sonarr`, `radarr`, `prowlarr`, ...), except
  qBittorrent, which shares the VPN container's network: **`gluetun:8080`**.
- In-container paths: `/data/...` = `DATA_ROOT` on Windows (default `D:\data`).

## Rules

1. **Never print, echo, log or commit secrets.** That's `.env` (VPN credentials) and every app's API
   key and password. To check a value is set, test it without showing it, e.g.
   `(Select-String '^OPENVPN_USER=.+' .env) -ne $null`. Don't `cat`/`Get-Content` the whole `.env`.
2. **The user types secrets themselves** (into `notepad .env` or the web UIs). Don't ask them to paste
   passwords into the chat.
3. **Don't push anything to GitHub** from the user's PC. `.env` must stay local (it's gitignored;
   check with `git status` that it never shows as tracked).
4. Ask before anything destructive: `docker compose down -v`, deleting volumes, deleting anything in
   `DATA_ROOT`, resetting an app.
5. Steps that need a person (you can guide them, not do them): installing WSL/Docker Desktop (admin +
   reboot), Plex sign-in and claiming, choosing the VPN provider and getting its credentials,
   Plex.tv authentication buttons in Sonarr/Radarr/Seerr/Tautulli, choosing indexers.

## Deployment checklist

Work through these, verifying each before moving on.

1. **Prerequisites**
   - `wsl --status` shows default version 2.
   - `docker version` shows both Client and Server (Docker Desktop running).
   - `docker compose version` works.
   - Plex is installed and http://localhost:32400/web loads (`Invoke-WebRequest http://localhost:32400/identity -UseBasicParsing` returns 200).
2. **Config**
   - `.env` exists (copied from `.env.example`), and `TZ`, `DATA_ROOT`, `VPN_SERVICE_PROVIDER`,
     `VPN_TYPE` and the matching credentials are non-empty (check without printing).
   - `docker compose config --quiet` exits 0 (valid compose + env).
   - `scripts\make-folders.ps1` ran; `Test-Path "$DATA_ROOT\media\movies"` is true.
3. **Start**
   - `docker compose pull` then `docker compose up -d`.
   - `docker compose ps`: every service `running`; `gluetun` and `seerr` `healthy`.
4. **VPN**
   - `docker logs gluetun --tail 50` contains `Public IP address is`.
   - `docker exec qbittorrent curl -s https://ipinfo.io/ip` differs from the host's own public IP
     (`(Invoke-RestMethod https://ipinfo.io/ip)`). If they match, **stop**: the VPN isn't working.
5. **Web UIs respond** (`Invoke-WebRequest -UseBasicParsing -Uri http://localhost:<port>` → 200, or a
   redirect to login): 8080, 9696, 8989, 7878, 6767, 5055, 8181 (+ 8686 / 6789 if those profiles are on).
6. **Wiring**: walk the user through `CONNECTING.md` sections 1–10. After the user enters API keys,
   you can verify connections without seeing keys, e.g. Sonarr → Settings → Download Clients → Test,
   or from PowerShell: `docker exec sonarr curl -s -o /dev/null -w "%{http_code}" http://gluetun:8080`
   (expect 200 or 403/401 = reachable).
7. **End-to-end test**: the "Test the whole chain" section of `CONNECTING.md`.
8. **Backup**: run `scripts\backup.ps1` once and confirm `.tar.gz` files appear in `backups\`.

## Useful commands

```powershell
docker compose ps
docker compose logs -f --tail 50 <service>
docker compose restart <service>
docker compose pull; docker compose up -d; docker image prune -f   # update
docker exec qbittorrent curl -s https://ipinfo.io/ip                # VPN IP check
docker logs qbittorrent 2>&1 | Select-String "temporary password"   # first qBittorrent login (the user should read this, not you, if possible)
docker volume ls --filter name=mediastack_                          # settings volumes
```

## Known gotchas

- After `gluetun` restarts, `qbittorrent` loses its network: `docker compose restart qbittorrent`.
- Hardlinks don't work on Windows drives through Docker Desktop, so imports are copies; seeding limits
  in qBittorrent clean up. Not an error.
- Seerr runs as UID 1000. If it logs permission errors:
  `docker compose stop seerr; docker run --rm -v mediastack_seerr-config:/c alpine chown -R 1000:1000 /c; docker compose start seerr`.
- App databases (SQLite) must stay in the named volumes. Don't change them to Windows bind mounts.
- Docker Desktop only runs while a user is signed in; for a headless server, set up auto sign-in.
- If port 8080 (or another) is taken on the PC, change only the left side of the mapping in
  `docker-compose.yml` (e.g. `"8081:8080"`); internal addresses stay the same.
