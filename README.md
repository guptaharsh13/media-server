# Home Media Server Stack

A fully automated home media server using Docker Compose, following [TRaSH Guides](https://trash-guides.info/) best practices for hardlinks and atomic moves. All torrent and indexer traffic is routed through a PIA VPN tunnel.

## How It Works

The stack has two networking zones. Understanding this upfront makes all the configuration make sense.

```
                        ┌─── VPN Tunnel (Gluetun) ───────────────────────────┐
 YOU (browser)          │                                                    │
   │                    │   qBittorrent ──── all torrent traffic             │
   │  localhost:8080 ───┤   Prowlarr    ──── all indexer queries             │
   │  localhost:9696 ───┤   FlareSolverr ─── Cloudflare bypass              │
   │  localhost:8191 ───┤                                                    │
   │                    │   These three share Gluetun's network.             │
   │                    │   They talk to each other via localhost.            │
   │                    │   Everything else reaches them via hostname         │
   │                    │   "gluetun" (not their own container name).        │
   │                    └────────────────────────────────────────────────────┘
   │
   │                    ┌─── Regular Network (media_network) ───────────────┐
   │  localhost:8096 ───┤   Jellyfin    ──── media server                   │
   │  localhost:7878 ───┤   Radarr      ──── movie automation               │
   │  localhost:8989 ───┤   Sonarr      ──── TV show automation             │
   │  localhost:6767 ───┤   Bazarr      ──── subtitle automation            │
   │  localhost:5055 ───┤   Jellyseerr  ──── media requests                 │
   │                    │                                                    │
   │                    │   These use their own container name as hostname.  │
   │                    └────────────────────────────────────────────────────┘
```

**The key rule**: when one service needs to connect to another, ask yourself --
is the target behind the VPN? If yes, use `gluetun` as the hostname. If no, use
the target's own container name. Services *inside* the VPN talk to each other
via `localhost` (they share a network namespace).

## Quick Start

### Prerequisites

- Docker and Docker Compose v2+
- A [Private Internet Access](https://www.privateinternetaccess.com/) subscription

### 1. Run the setup script

```bash
chmod +x setup.sh && ./setup.sh
```

### 2. Configure your `.env` file

```bash
nano .env
```

Set these values (at minimum):

| Variable | What to put | Where to find it |
|---|---|---|
| `PUID` / `PGID` | Your user/group ID | Run `id` in your terminal |
| `TZ` | Your timezone | [List of timezones](https://en.wikipedia.org/wiki/List_of_tz_database_time_zones) |
| `PIA_USER` | PIA OpenVPN username | [PIA account page](https://www.privateinternetaccess.com/account/overview) (not your website login) |
| `PIA_PASSWORD` | PIA OpenVPN password | Same page as above |
| `PIA_REGION` | VPN server region | e.g. `Netherlands`, `Switzerland`, `CA Toronto` |

### 3. Start the stack

```bash
docker compose up -d
```

Wait about 60 seconds for the VPN to establish, then verify everything is running:

```bash
docker compose ps
```

All containers should show `(healthy)`. If `gluetun` is unhealthy, see [Troubleshooting](#troubleshooting).

### 4. Verify the VPN

```bash
docker exec gluetun wget -qO- https://ipinfo.io
```

This should show a PIA IP address (e.g. Amsterdam), **not** your real IP.

## Post-Setup Configuration

Configure each service in order. Each step depends on the previous one.

---

### Step 1 -- qBittorrent

Open [http://localhost:8080](http://localhost:8080)

**Get your temporary password:**

```bash
docker logs qbittorrent 2>&1 | grep 'temporary password'
```

**Configure:**

1. Log in with username `admin` and the temporary password
2. Go to Settings (gear icon)
3. **Downloads tab**: set Default Save Path to `/data/torrents`
4. **Connection tab**: set Listening Port to the VPN forwarded port:

```bash
docker exec gluetun cat /tmp/gluetun/forwarded_port
```

5. Change your password under Web UI tab

---

### Step 2 -- Prowlarr (indexer manager)

Open [http://localhost:9696](http://localhost:9696)

**Add FlareSolverr** (Cloudflare bypass):

1. Settings --> Indexers --> Add --> FlareSolverr
2. Set the URL to:

| Field | Value |
|---|---|
| Host | `http://localhost:8191` |

> Both Prowlarr and FlareSolverr live inside the VPN, so they reach each other on `localhost`.

**Add your indexers:**

1. Indexers --> Add Indexer
2. Search for and configure your preferred trackers

**Connect to Radarr and Sonarr:**

1. Settings --> Apps --> Add Application --> Radarr

| Field | Value |
|---|---|
| Prowlarr Server | `http://gluetun:9696` |
| Radarr Server | `http://radarr:7878` |
| API Key | Copy from Radarr: Settings --> General --> API Key |

2. Repeat for Sonarr:

| Field | Value |
|---|---|
| Prowlarr Server | `http://gluetun:9696` |
| Sonarr Server | `http://sonarr:8989` |
| API Key | Copy from Sonarr: Settings --> General --> API Key |

> The "Prowlarr Server" field is the URL that Radarr/Sonarr will use to reach Prowlarr. Since Prowlarr is behind the VPN, they must use `gluetun:9696` -- not `localhost`. Prowlarr reaches Radarr/Sonarr by their container names because `FIREWALL_OUTBOUND_SUBNETS` allows outbound traffic to the Docker network.

---

### Step 3 -- Radarr (movies) & Sonarr (TV)

Open [http://localhost:7878](http://localhost:7878) (Radarr) and [http://localhost:8989](http://localhost:8989) (Sonarr)

Do the following in **both** Radarr and Sonarr:

**Add qBittorrent as download client:**

1. Settings --> Download Clients --> Add --> qBittorrent

| Field | Value |
|---|---|
| Host | `gluetun` |
| Port | `8080` |
| Username | `admin` |
| Password | The password you set in Step 1 |

> qBittorrent is behind the VPN, so Radarr/Sonarr reach it via hostname `gluetun`, not `qbittorrent`.

2. Click "Test" to verify the connection, then Save.

**Set root folder:**

1. Settings --> Media Management --> Root Folders --> Add Root Folder
2. Set to `/data/media/movies` (Radarr) or `/data/media/tv` (Sonarr)

**Import quality profiles** (recommended):

Follow [TRaSH Guides for Radarr](https://trash-guides.info/Radarr/radarr-setup-quality-profiles/) and [TRaSH Guides for Sonarr](https://trash-guides.info/Sonarr/sonarr-setup-quality-profiles/).

---

### Step 4 -- Jellyfin (media server)

Open [http://localhost:8096](http://localhost:8096)

1. Complete the setup wizard (create an admin account)
2. Add media libraries:
   - Movies --> `/data/media/movies`
   - TV Shows --> `/data/media/tv`
3. (Linux with Intel iGPU) Enable hardware acceleration: Dashboard --> Playback --> Transcoding --> Intel Quick Sync (QSV)

---

### Step 5 -- Jellyseerr (media requests)

Open [http://localhost:5055](http://localhost:5055)

1. Connect to Jellyfin:

| Field | Value |
|---|---|
| Jellyfin URL | `http://jellyfin:8096` |

2. Connect to Radarr:

| Field | Value |
|---|---|
| Hostname | `http://radarr:7878` |
| API Key | Copy from Radarr: Settings --> General --> API Key |

3. Connect to Sonarr:

| Field | Value |
|---|---|
| Hostname | `http://sonarr:8989` |
| API Key | Copy from Sonarr: Settings --> General --> API Key |

---

### Step 6 -- Bazarr (subtitles)

Open [http://localhost:6767](http://localhost:6767)

1. Settings --> Radarr: hostname `radarr`, port `7878`, API key from Radarr
2. Settings --> Sonarr: hostname `sonarr`, port `8989`, API key from Sonarr
3. Settings --> Providers: add your preferred subtitle providers (e.g. OpenSubtitles)

---

## Hostname Quick Reference

When configuring connections **between** services, use this table:

| You're configuring | Connecting to | Hostname to use | Why |
|---|---|---|---|
| Radarr / Sonarr | qBittorrent | `gluetun` port `8080` | qBittorrent is behind the VPN |
| Radarr / Sonarr | Prowlarr | `gluetun` port `9696` | Prowlarr is behind the VPN |
| Prowlarr (Apps) | "Prowlarr Server" | `gluetun` port `9696` | This is how Radarr/Sonarr reach back to Prowlarr |
| Prowlarr | FlareSolverr | `localhost` port `8191` | Both are inside the VPN (shared namespace) |
| Prowlarr | Radarr | `radarr` port `7878` | Radarr is on the regular network |
| Prowlarr | Sonarr | `sonarr` port `8989` | Sonarr is on the regular network |
| Jellyseerr | Jellyfin | `jellyfin` port `8096` | Both are on the regular network |
| Jellyseerr | Radarr | `radarr` port `7878` | Both are on the regular network |
| Jellyseerr | Sonarr | `sonarr` port `8989` | Both are on the regular network |
| Bazarr | Radarr | `radarr` port `7878` | Both are on the regular network |
| Bazarr | Sonarr | `sonarr` port `8989` | Both are on the regular network |

## Directory Structure

```
.
├── .env                    # Environment variables (credentials, paths, timezone)
├── docker-compose.yml      # Service definitions
├── setup.sh                # One-time setup script
├── config/                 # Persistent app configs (auto-created)
│   ├── gluetun/
│   ├── jellyfin/
│   ├── radarr/
│   ├── sonarr/
│   ├── prowlarr/
│   ├── bazarr/
│   ├── jellyseerr/
│   └── qbittorrent/
└── data/                   # Media and downloads (single mount point)
    ├── torrents/           # qBittorrent downloads
    └── media/
        ├── movies/         # Organized movie library
        └── tv/             # Organized TV library
```

### Why a single `/data` mount?

All *Arr apps and qBittorrent share the same `/data` volume. When Radarr moves a completed download from `/data/torrents/` to `/data/media/movies/`, the operation is an **instant hardlink** (same filesystem) instead of a slow copy + delete. This saves disk space and eliminates transfer wait times.

## Useful Commands

```bash
docker compose up -d              # Start all services
docker compose down               # Stop all services
docker compose ps                 # Check health status
docker compose logs -f radarr     # Follow logs for a service
docker compose restart sonarr     # Restart a single service
docker compose pull && docker compose up -d   # Update all images
```

**VPN-specific:**

```bash
# Check VPN IP (should show PIA, not your ISP)
docker exec gluetun wget -qO- https://ipinfo.io

# Check PIA forwarded port
docker exec gluetun cat /tmp/gluetun/forwarded_port

# View VPN logs
docker compose logs -f gluetun
```

## Hardware Acceleration

> Only relevant on Linux hosts with an Intel iGPU. macOS Docker runs in a VM and cannot passthrough GPU hardware.

Uncomment the `devices` and `group_add` lines in the Jellyfin section of `docker-compose.yml`. Verify the device exists:

```bash
ls -la /dev/dri
getent group render | cut -d: -f3   # Update group_add if GID differs from 109
```

## Troubleshooting

**Gluetun is unhealthy / VPN not connecting**
Check logs first: `docker compose logs gluetun`. Common causes:
- Wrong credentials -- `PIA_USER`/`PIA_PASSWORD` in `.env` are your **OpenVPN credentials** from the [PIA account page](https://www.privateinternetaccess.com/account/overview), not your website login.
- Subscription expired -- verify PIA is active.
- Region unavailable -- try a different `PIA_REGION` (e.g. `Switzerland`, `CA Toronto`).

**Radarr/Sonarr can't connect to qBittorrent or Prowlarr**
The hostname must be `gluetun`, not `qbittorrent` or `prowlarr`. These services share the VPN container's network, so they're only reachable via the `gluetun` hostname. Also verify `LAN_SUBNET` covers the Docker network:

```bash
docker network inspect media_network | grep Subnet
```

**qBittorrent login not working**
Since v4.6.1+, the default password is auto-generated on first start. Retrieve it:

```bash
docker logs qbittorrent 2>&1 | grep 'temporary password'
```

**Torrent speeds are slow**
PIA dynamically assigns a forwarded port. Make sure qBittorrent is using it:

```bash
docker exec gluetun cat /tmp/gluetun/forwarded_port
```

Set this port in qBittorrent: Settings --> Connection --> Listening Port.

**Hardlinks not working (slow file moves)**
Both source and destination must be on the same filesystem. Verify that `/data/torrents` and `/data/media` resolve to the same physical mount.

**Permissions issues**
Ensure `PUID` and `PGID` in `.env` match your user: run `id` in your terminal.
