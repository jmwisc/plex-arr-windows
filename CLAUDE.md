# Instructions for Claude: deploying this stack

You're helping someone set up the Plex + *arr stack in this repo on a **Windows** PC with Docker
Desktop. The human guide is `README.md` (install) and `CONNECTING.md` (wiring the apps, Tdarr,
Dockhand). Follow them; this file adds what you need to do it safely and check your work.

## Environment

- Shell is **PowerShell** on Windows. Use PowerShell syntax: `;` not `&&` on Windows PowerShell 5.1,
  `Select-String` not `grep`, backslash paths for Windows, forward slashes inside `.env` and compose.
- The repo is expected at `C:\mediastack` (any folder works; run `docker compose` from it).
- Plex is a **native Windows app**, not a container. Containers reach it at
  `host.docker.internal:32400`.
- **Network layout:** `prowlarr`, `sonarr`, `radarr`, `bazarr`, `qbittorrent`, `nzbget`,
  `flaresolverr` use `network_mode: service:nordlynx`. They reach each other at `localhost:<port>`,
  their ports are published on the `nordlynx` service, and `docker exec <app>` still works. `seerr`,
  `tdarr`, `dockhand` are on the normal compose network and reach the VPN apps at `nordlynx:<port>`.
- In-container paths: `/data/...` = `DATA_ROOT` on Windows (default `D:\data`).

## Rules

1. **Never print, echo, log or commit secrets**: `.env` (`NORDVPN_PRIVATE_KEY`,
   `DOCKHAND_POSTGRES_PASSWORD`), the NordVPN access token, and every app's API key and password.
   Check a value is set without showing it, e.g. `[bool](Select-String '^NORDVPN_PRIVATE_KEY=.+' .env)`.
   Never `Get-Content` the whole `.env`, and don't run `docker compose config` without `--quiet`
   (it prints the resolved secrets). `docker inspect nordlynx` also shows the key: avoid it.
2. **The user types secrets themselves**: the NordVPN token goes into `scripts\get-nordvpn-key.ps1`'s
   hidden prompt (run it in the user's own terminal if your tool can't take interactive input); app
   passwords and API keys go into the web UIs. Don't ask for them in the chat.
3. **Don't push anything to GitHub** from the user's PC. `.env` must stay untracked (`git status`).
4. Ask before anything destructive: `docker compose down -v`, deleting volumes, deleting anything in
   `DATA_ROOT`, resetting an app, or enabling Tdarr on a whole library (it rewrites media files).
5. Steps that need a person: installing WSL/Docker Desktop (admin + reboot), Plex sign-in, the
   NordVPN token, Plex.tv sign-in buttons in Sonarr/Radarr/Seerr, choosing indexers, creating the
   Dockhand admin account.

## Deployment checklist

Verify each step before moving on.

1. **Prerequisites**
   - `wsl --status` shows default version 2.
   - `docker version` shows Client and Server; `docker compose version` works.
   - Plex installed: `(Invoke-WebRequest http://localhost:32400/identity -UseBasicParsing).StatusCode` is 200.
2. **Config**
   - `.env` exists; `TZ`, `DATA_ROOT`, `LAN_SUBNETS` set (`LAN_SUBNETS` must include `172.16.0.0/12`).
   - `scripts\get-nordvpn-key.ps1` ran: `NORDVPN_PRIVATE_KEY` non-empty (check without printing).
   - `scripts\make-folders.ps1` ran: `DOCKHAND_POSTGRES_PASSWORD` non-empty, `Test-Path D:\data\media\movies` true.
   - `docker compose config --quiet` exits 0.
3. **Start**: `docker compose pull`, `docker compose up -d`, `docker compose ps`: all `running`,
   `seerr` `healthy`.
4. **VPN**
   - `docker logs nordlynx --tail 50` has no errors.
   - `docker exec qbittorrent curl -s https://ipinfo.io/ip` differs from `(Invoke-RestMethod https://ipinfo.io/ip)`.
     If they match, or the first command fails, **stop and fix the VPN** before anything downloads.
5. **Web UIs respond** (status 200, or a redirect/401 for a login page): 8080, 9696, 8989, 7878, 6767,
   5055, 8265, 3000 (+ 6789 with the usenet profile, 81 with the proxy profile). Use
   `Invoke-WebRequest -UseBasicParsing -Uri http://localhost:<port> -MaximumRedirection 0 -ErrorAction SilentlyContinue`.
6. **Cross-network check**: `docker exec seerr wget -q -O /dev/null -S http://nordlynx:8989 2>&1 | Select-String HTTP`
   returns a status line. If it times out, `LAN_SUBNETS` is missing `172.16.0.0/12`.
7. **Wiring**: walk the user through `CONNECTING.md` 1–7 and Seerr. Each app has a **Test** button;
   have the user press it and tell you the result.
8. **Tdarr** (§8): set up on one library first; confirm a converted file plays in Plex before the rest.
9. **Dockhand** (§9): nightly update check with auto-update and the critical/high hold.
10. **End-to-end test**: "Test the whole chain" in `CONNECTING.md`.
11. **Backup**: run `scripts\backup.ps1` once; `.tar.gz` files appear in `backups\`.

## Optional: Nginx Proxy Manager (`NPM.md`)

Only if the user wants HTTPS names. Profile `proxy`; container `npm`, admin UI `http://localhost:81`.

- **Needs from the user:** their domain, DNS at Cloudflare (or another NPM-supported provider), the
  PC's fixed LAN IP, and a Cloudflare API token (Edit zone DNS, one zone). The token is a secret: the
  user pastes it into NPM's certificate form themselves. Never put it in `.env`, the repo, or the chat.
- **Before starting:** ports 80/443 free:
  `Get-NetTCPConnection -LocalPort 80,443 -State Listen -ErrorAction SilentlyContinue` returns nothing.
- **Checks:**
  - `Resolve-DnsName sonarr.<sub>.<domain>` returns the PC's LAN IP (if not: grey-cloud records,
    router DNS rebind protection).
  - After the user creates the certificate and proxy hosts:
    `(Invoke-WebRequest https://sonarr.<sub>.<domain> -UseBasicParsing -MaximumRedirection 0 -ErrorAction SilentlyContinue).StatusCode`
    returns 200/302/401 with no certificate error.
- Forward hosts: VPN apps → `nordlynx:<port>`; `seerr:5055`, `tdarr:8265`, `dockhand:3000`.
- **Don't open ports on the router** or make anything public unless the user explicitly asks, and
  then follow NPM.md's "Opening something to the internet" section (password Access Lists on every
  host except Seerr; Docker Desktop hides client IPs, so IP allow-lists don't work). Never expose port 81.

## Useful commands

```powershell
docker compose ps
docker compose logs -f --tail 50 <service>
docker compose restart <service>
docker compose up -d --force-recreate            # after nordlynx was recreated/updated
docker exec qbittorrent curl -s https://ipinfo.io/ip
docker volume ls --filter name=mediastack_
```

## Known gotchas

- **nordlynx recreated → VPN apps offline.** Containers using `network_mode: service:nordlynx` keep a
  reference to the old container. Fix: `docker compose up -d --force-recreate`. Happens after
  Dockhand updates nordlynx or nordlynx is recreated; a plain restart of nordlynx is usually fine.
- **`restart: unless-stopped` on nordlynx is essential**; without it nothing behind it starts after a
  reboot.
- Hardlinks don't work on Windows drives through Docker Desktop, so imports are copies; qBittorrent's
  seeding limit removes the duplicate. Not an error.
- Seerr runs as UID 1000. Permission errors:
  `docker compose stop seerr; docker run --rm -v mediastack_seerr-config:/c alpine chown -R 1000:1000 /c; docker compose start seerr`.
- App and Tdarr databases (SQLite) must stay in named volumes. Don't change them to Windows bind mounts.
- `dockhand-db` is pinned to `postgres:16-alpine`. Don't bump the major version (needs dump/restore).
- Docker Desktop on Windows can't pass Intel/AMD GPUs to containers; Tdarr GPU encoding is NVIDIA-only
  (uncomment the `deploy:` block in `docker-compose.yml`).
- Docker Desktop only runs while a user is signed in; for a headless server, set up auto sign-in.
- If a port is taken on the PC, change only the left side of the mapping (e.g. `"8081:8080"`).
