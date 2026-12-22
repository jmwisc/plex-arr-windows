# Optional: HTTPS with Nginx Proxy Manager and Let's Encrypt

Instead of `http://192.168.1.50:8989`, open `https://sonarr.media.example.com` with a real,
trusted certificate: no browser warnings, and logins aren't sent in clear text over the network.

This guide keeps everything **LAN-only**: nothing is opened to the internet. Certificates come
from Let's Encrypt through a **DNS challenge**, which proves you own the domain through your DNS
provider's API instead of an inbound connection. Plex doesn't need this: its apps already connect
securely on their own.

## What you need

- **A domain you own** (about $10/year from any registrar). The examples use `example.com` and the
  subdomain `media.example.com`; replace them with yours.
- **DNS hosted at Cloudflare** (the free plan is fine). NPM supports many other DNS providers too;
  only step 2 changes. Cloudflare is the most common and is used below.
- The PC's **fixed LAN IP** (README step 1.6). The examples use `192.168.1.50`.
- **Ports 80 and 443 free on the PC.** Check in PowerShell:
  `Get-NetTCPConnection -LocalPort 80,443 -State Listen -ErrorAction SilentlyContinue`.
  No output means they're free. If something answers (often IIS or "World Wide Web Publishing
  Service"), stop and disable that service first.

## How it works

```
 browser ──https://sonarr.media.example.com──► DNS: *.media.example.com = 192.168.1.50 (the PC)
                                                       │
                                          NPM (ports 80/443, the wildcard certificate)
                                                       │ plain http inside Docker
               ┌──────────────┬──────────────┬─────────┴────┬──────────────┬──────────────┐
         nordlynx:8989  nordlynx:7878  nordlynx:9696   seerr:5055    tdarr:8265   dockhand:3000 ...
```

One **wildcard certificate** (`*.media.example.com`) covers every app, and NPM renews it
automatically before it expires.

---

## 1. DNS records (Cloudflare)

In the Cloudflare dashboard → your domain → **DNS** → **Records**, add:

| Type | Name | Content | Proxy status |
|---|---|---|---|
| A | `*.media` | `192.168.1.50` | **DNS only** (grey cloud) |
| A | `media` | `192.168.1.50` | **DNS only** (grey cloud) |

A private IP in public DNS is fine: the names only work inside your network. Keep the cloud
**grey**: Cloudflare's proxy can't reach a private IP.

Check from the PC (may take a few minutes):

```powershell
Resolve-DnsName sonarr.media.example.com    # should return 192.168.1.50
```

> **If it doesn't resolve on your LAN but does on mobile data:** some routers block public names that
> point to private IPs ("DNS rebind protection"). Add an exception for `media.example.com` in the
> router's DNS settings, or create the same records in the router's (or Pi-hole/AdGuard's) local DNS.

## 2. Cloudflare API token

NPM needs a token that can create the temporary DNS record Let's Encrypt checks.

1. Cloudflare → profile icon → **My Profile** → **API Tokens** → **Create Token**.
2. Template **Edit zone DNS**. Under *Zone Resources*: *Include → Specific zone →* your domain.
3. Create, and copy the token. It's shown once. You'll paste it into NPM in step 4 and nowhere else.

The token can only edit DNS for that one domain, but treat it like a password.

## 3. Start NPM

In `C:\mediastack\.env`, add `proxy` to the profiles (e.g. `COMPOSE_PROFILES=proxy` or
`COMPOSE_PROFILES=usenet,proxy`), then:

```powershell
cd C:\mediastack
docker compose up -d
docker compose ps npm        # running
```

Open the admin UI at **http://localhost:81**. Newer versions ask you to create the admin account on
first visit; older ones use `admin@example.com` / `changeme` and make you change both right away.

## 4. Get the wildcard certificate

NPM → **SSL Certificates** → **Add SSL Certificate** → **Let's Encrypt**:

- *Domain Names*: `*.media.example.com` and `media.example.com` (press Enter after each).
- *Use a DNS Challenge*: on. *DNS Provider*: **Cloudflare**.
- *Credentials File Content*: replace the sample token with yours:
  `dns_cloudflare_api_token = <your token>`
- *Propagation Seconds*: leave empty (or `60` if it fails the first time).
- Agree to the terms, **Save**. After 30–90 seconds the certificate appears with its expiry date.

## 5. Proxy hosts

NPM → **Hosts** → **Proxy Hosts** → **Add Proxy Host**, once per app:

| Domain name | Scheme | Forward hostname | Forward port | Websockets |
|---|---|---|---|---|
| `requests.media.example.com` | http | `seerr` | `5055` | on |
| `sonarr.media.example.com` | http | `nordlynx` | `8989` | on |
| `radarr.media.example.com` | http | `nordlynx` | `7878` | on |
| `prowlarr.media.example.com` | http | `nordlynx` | `9696` | on |
| `bazarr.media.example.com` | http | `nordlynx` | `6767` | on |
| `qbit.media.example.com` | http | `nordlynx` | `8080` | off |
| `nzbget.media.example.com` *(optional)* | http | `nordlynx` | `6789` | off |
| `tdarr.media.example.com` | http | `tdarr` | `8265` | on |
| `dockhand.media.example.com` | http | `dockhand` | `3000` | on |

For each one:
- **Details** tab: also tick *Block Common Exploits*.
- **SSL** tab: pick the `*.media.example.com` certificate; tick *Force SSL* and *HTTP/2 Support*.
  Leave *HSTS* off until everything works.
- Save, then open the `https://` address. You should get the app with a padlock.

The forward hostnames are the same as in CONNECTING.md: apps behind the VPN are reached at
`nordlynx`, the others by container name. `LAN_SUBNETS` in `.env` must include `172.16.0.0/12`.

**qBittorrent** may refuse the proxied page ("Unauthorized") because of its host-header check: in
qBittorrent → Options → Web UI, untick *Enable Host header validation* (or add
`qbit.media.example.com` to the allowed domains). If it still complains, also untick *Enable
Cross-Site Request Forgery (CSRF) protection*.

## 6. Tell the apps their new addresses

- **Seerr**: Settings → General → *Application URL* `https://requests.media.example.com`
  (used in emails and notifications). Share this address with family instead of the IP.
- **Sonarr/Radarr/Prowlarr/Bazarr**: nothing to change (they're on their own subdomains, so no URL base).
- The internal connections from CONNECTING.md (`localhost`, `nordlynx`, `host.docker.internal`) stay
  as they are. Only browsers use the new names.

## 7. Check renewal

Let's Encrypt certificates last 90 days. NPM renews them automatically about 30 days before expiry
(SSL Certificates shows the date). If renewal ever fails, the usual cause is a deleted or expired
Cloudflare token: make a new one and edit the certificate's credentials.

---

## Opening something to the internet (not recommended)

Everything above stays inside your network. For access from outside, the safest options are:

- **Plex**: use Plex's own *Remote Access* (Settings → Remote Access). It needs no proxy.
- **Everything else**: a private VPN such as Tailscale on the PC and on your phone, then use the
  same `https://….media.example.com` names. You don't need to forward any ports.

If you still want to publish Seerr directly (port-forward 443 to the PC and set its Cloudflare record
to the public IP), be aware of one catch. On Docker Desktop, NPM sees most connections as coming from
Docker's own network, so **IP-based access lists can't tell LAN visitors from internet visitors**.
Every proxy host would be reachable from the internet. Before forwarding the port, give every host
except Seerr an NPM *Access List* with a username/password (Access Lists → Add → Authorization), and
keep each app's own login turned on. Never forward port 81.

## Troubleshooting

| Problem | Fix |
|---|---|
| `docker compose up` fails: port 80 or 443 "already allocated" / "access forbidden" | Another program has the port. `Get-NetTCPConnection -LocalPort 80,443 -State Listen` and check `OwningProcess` in Task Manager → Details. Stop IIS / "World Wide Web Publishing Service". |
| Certificate request fails | Check the token (Edit zone DNS, right zone), set *Propagation Seconds* to `60`, retry. NPM's log: `docker logs npm --tail 100`. |
| Name doesn't resolve on the LAN | DNS rebind protection on the router (see step 1), or the record is still orange-cloud (proxied). |
| 502 Bad Gateway | Wrong forward host/port (see the table), the app is down (`docker compose ps`), or `LAN_SUBNETS` is missing `172.16.0.0/12` (VPN apps only). |
| Every VPN app gives 502 at once | nordlynx was recreated: `docker compose up -d --force-recreate`. |
| Page loads but buttons/live updates don't work | Turn on *Websockets Support* for that host. |
| Windows Firewall prompt on first start | Allow on **Private** networks only. |
