# Environments & Configuration

**Doc ID:** OPS-002 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0

---

## 1. Environment matrix

| | `dev` | `test` | `prod` |
| --- | --- | --- | --- |
| Backend host | `localhost:8000` | in-process | VPS / home server / NAS |
| Database | `./paisa.db` | `:memory:` | `/data/paisa.db` |
| Frontend | Vite dev server `:5173` | jsdom | Static `dist/` or the APK |
| TLS | No (localhost only) | n/a | **Required** (NFR-040) |
| Interactive API docs | `/docs` | off | **off** |
| Log level | `DEBUG` | `WARNING` | `INFO` |
| Log format | Pretty console | Quiet | JSON |
| Migrations | Manual | Auto per test | Auto on start, after a backup |
| Seed data | Yes | Per-fixture | First run only |
| Rate limiting | Off | Off | On |
| Scheduled jobs | Off | Off | On |

Only three environments. A `staging` environment for a single-user self-hosted app would be a
second thing to maintain in exchange for nothing — `dev` on a real device is the staging.

---

## 2. Backend configuration

Every value is read from the environment via `pydantic-settings`, prefixed `PAISA_`.

| Variable | Type | Default | Required in prod | Notes |
| --- | --- | --- | --- | --- |
| `PAISA_ENVIRONMENT` | `dev\|test\|prod` | `dev` | ✔ | Drives docs, logging, rate limits |
| `PAISA_DATABASE_URL` | str | `sqlite:///./paisa.db` | ✔ | `sqlite:////data/paisa.db` in Docker (4 slashes = absolute) |
| `PAISA_JWT_SECRET` | secret | **none** | ✔ | ≥32 chars; the app refuses to start otherwise (NFR-043) |
| `PAISA_JWT_ALGORITHM` | str | `HS256` | | |
| `PAISA_ACCESS_TOKEN_TTL_SECONDS` | int | `1800` | | 30 min |
| `PAISA_REFRESH_TOKEN_TTL_DAYS` | int | `60` | | Deliberate (NFR-041) |
| `PAISA_CORS_ORIGINS` | csv | `http://localhost:5173,capacitor://localhost` | ✔ | Explicit allowlist, never `*` (NFR-049) |
| `PAISA_LOG_LEVEL` | str | `INFO` | | |
| `PAISA_BACKUP_DIR` | path | `./backups` | ✔ | Must be on a persistent volume |
| `PAISA_BACKUP_RETENTION_DAYS` | int | `14` | | |
| `PAISA_RATE_LIMIT_ENABLED` | bool | `true` | | |
| `PAISA_MIN_CLIENT_VERSION` | str | `1.0.0` | | Drives `426 Upgrade Required` |

### `.env.example`

```bash
# Copy to .env and fill in. NEVER commit .env.
PAISA_ENVIRONMENT=dev
PAISA_DATABASE_URL=sqlite:///./paisa.db

# Generate with: openssl rand -hex 32
PAISA_JWT_SECRET=

PAISA_CORS_ORIGINS=http://localhost:5173,capacitor://localhost,https://localhost
PAISA_LOG_LEVEL=DEBUG
PAISA_BACKUP_DIR=./backups
```

**`PAISA_JWT_SECRET` has no default and is validated at startup** (BE-001 §10). A placeholder
default is how a development secret reaches production; refusing to boot is the only reliable
prevention.

### The CORS origins that actually matter

| Origin | When |
| --- | --- |
| `http://localhost:5173` | Vite dev server |
| `https://localhost` | **The Capacitor Android app** — because `androidScheme: 'https'` |
| `capacitor://localhost` | Capacitor fallback / iOS |
| `https://paisa.example.com` | The deployed web build, if any |

Omitting `https://localhost` is the classic Capacitor CORS failure: everything works in the browser
and every request fails inside the APK, with a console you have to attach `chrome://inspect` to see.

---

## 3. Frontend configuration

Vite exposes only `VITE_`-prefixed variables to the client bundle.

| Variable | dev | prod (web) | prod (APK) |
| --- | --- | --- | --- |
| `VITE_API_BASE_URL` | `http://localhost:8000/api/v1` | `/api/v1` | `https://paisa.example.com/api/v1` |
| `VITE_APP_VERSION` | `dev` | injected at build | injected at build |
| `VITE_ENABLE_DEVTOOLS` | `true` | `false` | `false` |

```bash
# frontend/.env.example
VITE_API_BASE_URL=http://localhost:8000/api/v1
VITE_ENABLE_DEVTOOLS=true
```

**Anything in `VITE_*` is embedded in the bundle in plain text.** It is readable by anyone who
unzips the APK. No secret ever goes here — there are none in this app, which is a property of the
design (all auth is user-supplied at runtime), not an accident.

### The APK's API URL is baked in at build time

An APK built with `VITE_API_BASE_URL=https://paisa.example.com/api/v1` can only talk to that host.
Changing the backend address requires a new build.

For a home-server deployment, prefer a stable name over an IP:

| Option | Trade-off |
| --- | --- |
| Tailscale / WireGuard hostname | Best: stable name, encrypted, no port forwarding, no public exposure |
| DDNS + Caddy with Let's Encrypt | Public, needs port 80/443 open |
| LAN IP (`http://192.168.1.10:8000`) | Works only at home; needs the cleartext debug manifest; breaks on DHCP change |

---

## 4. Deployment topology

### Option A — Docker Compose (recommended)

```yaml
# docker-compose.yml
services:
  api:
    build: ./backend
    restart: unless-stopped
    environment:
      PAISA_ENVIRONMENT: prod
      PAISA_DATABASE_URL: sqlite:////data/paisa.db
      PAISA_JWT_SECRET: ${PAISA_JWT_SECRET:?PAISA_JWT_SECRET is required}
      PAISA_CORS_ORIGINS: https://localhost,capacitor://localhost,https://paisa.example.com
      PAISA_BACKUP_DIR: /data/backups
    volumes:
      - paisa-data:/data
    ports:
      - "127.0.0.1:8000:8000"        # bound to loopback; the proxy terminates TLS
    healthcheck:
      test: ["CMD", "python", "-c",
             "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://localhost:8000/api/v1/health').status==200 else 1)"]
      interval: 30s
      timeout: 5s
      retries: 3
      start_period: 20s

  proxy:
    image: caddy:2-alpine
    restart: unless-stopped
    ports: ["80:80", "443:443"]
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile:ro
      - caddy-data:/data
    depends_on: [api]

volumes:
  paisa-data:
  caddy-data:
```

```
# Caddyfile — automatic HTTPS, zero configuration
paisa.example.com {
    encode gzip
    reverse_proxy api:8000
    header {
        Strict-Transport-Security "max-age=31536000; includeSubDomains"
        X-Content-Type-Options    "nosniff"
        X-Frame-Options           "DENY"
        Referrer-Policy           "no-referrer"
        -Server
    }
}
```

`ports: 127.0.0.1:8000:8000` binds the API to loopback only, so the container is unreachable from
the network except through the proxy. Publishing `8000:8000` would expose plain HTTP to the whole
LAN and quietly bypass NFR-040.

Caddy is chosen over nginx purely because automatic Let's Encrypt with zero configuration removes an
entire category of certificate-expiry outages.

### Option B — systemd (no Docker)

```ini
# /etc/systemd/system/paisa.service
[Unit]
Description=Paisa API
After=network.target

[Service]
Type=exec
User=paisa
WorkingDirectory=/opt/paisa/backend
EnvironmentFile=/etc/paisa/paisa.env
ExecStartPre=/opt/paisa/backend/.venv/bin/python -m scripts.pre_migrate
ExecStart=/opt/paisa/backend/.venv/bin/uvicorn app.main:app --host 127.0.0.1 --port 8000 --workers 1
Restart=on-failure
RestartSec=5

NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=/var/lib/paisa

[Install]
WantedBy=multi-user.target
```

`--workers 1` is required for SQLite (BE-003 §1). The `Protect*` directives cost nothing and
sharply limit what a compromised process can touch.

---

## 5. Dockerfile

```dockerfile
FROM python:3.12-slim AS base
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1

FROM base AS deps
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt      # cached unless deps change

FROM base AS runtime
RUN useradd --create-home --uid 10001 paisa
WORKDIR /app
COPY --from=deps /usr/local/lib/python3.12/site-packages /usr/local/lib/python3.12/site-packages
COPY --from=deps /usr/local/bin /usr/local/bin
COPY --chown=paisa:paisa . .

RUN mkdir -p /data && chown paisa:paisa /data
USER paisa                                              # never root
EXPOSE 8000
ENTRYPOINT ["./scripts/entrypoint.sh"]
```

```bash
#!/usr/bin/env sh
# backend/scripts/entrypoint.sh
set -eu

echo "Backing up before migrating…"
python -c "from app.workers.jobs import backup_database; print(backup_database())" || \
  echo "No existing database to back up (first run)"

echo "Running migrations…"
alembic upgrade head

exec uvicorn app.main:app --host 0.0.0.0 --port 8000 --workers 1
```

Dependencies are copied before application code so a code change does not invalidate the pip layer.
The container runs as UID 10001, never root. **The pre-migration backup is in the entrypoint**, so
it cannot be forgotten (NFR-103).

---

## 6. Local development

```bash
# Terminal 1 — backend
cd backend
python3.12 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt -r requirements-dev.txt
cp .env.example .env
python -c "import secrets; print(f'PAISA_JWT_SECRET={secrets.token_hex(32)}')" >> .env
alembic upgrade head
uvicorn app.main:app --reload --port 8000

# Terminal 2 — frontend
cd frontend
npm install
cp .env.example .env
npm run gen:api
npm run dev
```

Or `./scripts/bootstrap.sh`, which does all of the above and seeds sample data.

### Developing against a device

```bash
# 1. Bind the backend to all interfaces
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000

# 2. Point the app at your machine's LAN IP
echo "VITE_API_BASE_URL=http://192.168.1.42:8000/api/v1" > frontend/.env.local

# 3. Add that origin to CORS
#    PAISA_CORS_ORIGINS=...,http://192.168.1.42:5173,https://localhost

# 4. Live-reload on the device
cd frontend && npx cap run android --livereload --external
```
Requires the debug manifest's `usesCleartextTraffic="true"` override (MOB-001 §4).

---

## 7. Configuration precedence

```
1. Process environment variables        (highest — what Docker/systemd inject)
2. .env file
3. Defaults in core/config.py           (lowest)
```

Frontend:
```
1. .env.local        (gitignored — personal overrides)
2. .env.production / .env.development
3. .env
```

`.env.local` is the right place for a LAN IP or a personal tweak; it is gitignored, so it never
leaks into someone else's build or into CI.

---

## 8. Secrets handling

| Secret | dev | prod | CI |
| --- | --- | --- | --- |
| `PAISA_JWT_SECRET` | `.env`, gitignored | Docker env / systemd `EnvironmentFile` (mode 600) | Throwaway literal |
| Android keystore | `~/keys/`, outside the repo | n/a | `ANDROID_KEYSTORE_BASE64` secret |
| Keystore passwords | Password manager | n/a | GitHub Secrets |
| User password | Never stored — Argon2id hash only | Same | n/a |

**Never committed, enforced three ways:** `.gitignore`, `gitleaks` in CI (NFR-048), and a
pre-commit hook.

```gitignore
.env
.env.*
!.env.example
*.jks
*.keystore
keystore.properties
*.db
*.db-wal
*.db-shm
backups/
```

Rotating `PAISA_JWT_SECRET` invalidates every issued token, forcing a re-login on all clients.
Acceptable for one user; do it if the secret is ever exposed, and do not hesitate over the
inconvenience.

---

## 9. Configuration checklist for a new deployment

```
[ ] PAISA_JWT_SECRET generated with `openssl rand -hex 32` (not reused from dev)
[ ] PAISA_ENVIRONMENT=prod
[ ] PAISA_DATABASE_URL points at a PERSISTENT volume
[ ] PAISA_BACKUP_DIR on the same persistent volume
[ ] PAISA_CORS_ORIGINS includes https://localhost  ← the APK will not work without it
[ ] TLS terminating at the proxy; API bound to loopback
[ ] Backups copied off the host (that is what makes them backups)
[ ] Health check passes: curl https://host/api/v1/health
[ ] Restore rehearsed once, from a real backup file, before you need it
```

The last line is the one people skip. An unrehearsed backup is a hypothesis, not a recovery plan.
