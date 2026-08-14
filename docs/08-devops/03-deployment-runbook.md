# Deployment Runbook

**Doc ID:** OPS-003 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0

Operational procedures. Written to be followed at 1am by someone who has forgotten the details —
which, six months from now, is you.

---

## 1. First deployment

**Prerequisites:** a Linux host with Docker, a DNS name pointing at it (or Tailscale), ports 80/443
reachable if using public TLS.

```bash
# 1. Clone
ssh you@host
sudo mkdir -p /opt/paisa && sudo chown "$USER" /opt/paisa
git clone https://github.com/yoginparmar/paisa.git /opt/paisa
cd /opt/paisa

# 2. Generate the secret — do NOT reuse a dev value
echo "PAISA_JWT_SECRET=$(openssl rand -hex 32)" > .env
chmod 600 .env

# 3. Set your domain in the Caddyfile
sed -i "s/paisa.example.com/paisa.yourdomain.com/" Caddyfile

# 4. Start
docker compose up -d

# 5. Verify
curl -s https://paisa.yourdomain.com/api/v1/health | jq
# → {"status":"ok","version":"1.0.0","db":{"connected":true,"migration_head":"…"}}

# 6. Create your user
docker compose exec api python -m scripts.create_user --email you@example.com

# 7. Confirm the backup directory is writable
docker compose exec api python -c \
  "from app.workers.jobs import backup_database; print(backup_database())"
```

### Then build the APK against it

```bash
# On your dev machine
echo "VITE_API_BASE_URL=https://paisa.yourdomain.com/api/v1" > frontend/.env.production

# Bump versions to match the tag
git tag -a v1.0.0 -m "First release" && git push origin v1.0.0
# → the release workflow attaches paisa-1.0.0.apk to the GitHub Release
```

Open the release page on the phone, download, allow "install unknown apps" for the browser once,
install.

---

## 2. Routine release

```
[ ] main is green
[ ] Version bumped in frontend/package.json AND backend/app/core/version.py
[ ] CHANGELOG.md Unreleased section moved under the new version, dated
[ ] Committed and pushed
[ ] git tag -a v1.1.0 -m "…" && git push origin v1.1.0
[ ] Release workflow succeeds (~9 min)
[ ] APK attached to the GitHub Release
[ ] Backend updated (§3)
[ ] APK installed over the previous version; log a real expense; confirm it syncs
```

**Order matters: backend first, then the APK.** The client tolerates an older server for anything
additive; a new client calling an endpoint that does not exist yet does not. Deploying the API
first means the window of mismatch is always in the safe direction.

---

## 3. Backend update

```bash
ssh you@host && cd /opt/paisa

# 1. Manual backup on top of the automatic pre-migration one
docker compose exec api python -c \
  "from app.workers.jobs import backup_database; print(backup_database())"

# 2. Pull
git fetch --tags && git checkout v1.1.0

# 3. Rebuild and restart (migrations run in the entrypoint, after a backup)
docker compose up -d --build

# 4. Verify
docker compose logs -f api | head -50
curl -s https://paisa.yourdomain.com/api/v1/health | jq '.version, .db.migration_head'

# 5. Smoke test from the phone: log an expense, confirm it syncs
```

Expected downtime: 10–30 seconds. Nothing is lost during it — the client queues writes in its
outbox and drains them when the API returns (NFR-030).

---

## 4. Rollback

### Backend

```bash
cd /opt/paisa
docker compose down

# If the failed release included migrations, restore the pre-migration backup
ls -lt /var/lib/docker/volumes/paisa_paisa-data/_data/backups/ | head
docker run --rm -v paisa_paisa-data:/data alpine sh -c \
  "cp /data/backups/paisa-20260814T033000Z.db /data/paisa.db && \
   rm -f /data/paisa.db-wal /data/paisa.db-shm"

git checkout v1.0.0
docker compose up -d --build
curl -s https://paisa.yourdomain.com/api/v1/health | jq
```

Deleting `-wal` and `-shm` is mandatory (BE-003 §6): SQLite would otherwise replay the *previous*
database's write-ahead log over the restored file.

### APK

Install the previous release's APK over the current one. Every APK stays on its GitHub Release
permanently, which is the rollback path.

**Local data survives an APK downgrade** — IndexedDB is keyed by origin, not by app version. But a
downgrade across a *client schema* migration can be lossy, so add a `db.version()` upgrade path
before shipping any Dexie schema change.

---

## 5. Backup and restore

### What is backed up, and where

| Data | Location | Frequency | Retention |
| --- | --- | --- | --- |
| Server DB | `/data/backups/paisa-*.db` | Nightly 03:30 | 14 days |
| Server DB (pre-migration) | same | Every deploy | 14 days |
| Client IndexedDB | Not backed up automatically | — | — |
| User JSON backup | Wherever the user saves it | Manual (F8) | Forever |

**The client's IndexedDB is not automatically backed up.** It does not need to be: once an expense
syncs, the server has it. The gap is expenses created offline that have not yet synced — which is
exactly why the outbox never drops an item (NFR-024) and why dead-letters are surfaced.

### Off-host copies — the step that makes them backups

```bash
# On the host, nightly
0 4 * * * rclone sync /var/lib/docker/volumes/paisa_paisa-data/_data/backups \
                      remote:paisa-backups --max-age 15d
```

A backup on the same disk as the database protects against corruption and mistakes, not against
disk failure or the host disappearing.

### Restore

```bash
docker compose stop api

BK=/var/lib/docker/volumes/paisa_paisa-data/_data/backups/paisa-20260814T033000Z.db
docker run --rm -v paisa_paisa-data:/data -v "$(dirname "$BK")":/bk alpine sh -c \
  "cp /bk/$(basename "$BK") /data/paisa.db && rm -f /data/paisa.db-wal /data/paisa.db-shm"

docker compose start api
docker compose exec api python -m scripts.verify_integrity     # BE-003 §7
curl -s https://paisa.yourdomain.com/api/v1/health | jq
```

**Rehearse this once, on purpose, before you need it.** Restore into a throwaway volume, confirm the
expense count, then delete it. An unrehearsed backup is a hypothesis.

---

## 6. Disaster recovery

| Scenario | RPO | RTO | Procedure |
| --- | --- | --- | --- |
| Bad migration | 0 | 15 min | §4 rollback |
| DB corruption | ≤24 h | 30 min | §5 restore |
| Host lost entirely | ≤24 h | 2 h | §1 on a new host, then §5 restore from the off-host copy |
| Phone lost | 0 | 30 min | Install the APK on a new device, log in, `/sync/pull` restores everything |
| **Keystore lost** | n/a | **unrecoverable** | See below |
| Both server and phone lost | last user JSON backup | hours | Restore from the F8 backup file |

### Keystore loss

There is no recovery. A new key means a different app identity: every future install requires
uninstalling first, which destroys unsynced local data. This is why the keystore is stored in three
places (MOB-002 §2), and why that is not over-cautious.

### Full rebuild from nothing

```bash
# 1. New host, §1 steps 1–5
# 2. Restore the newest off-host backup (§5)
# 3. Rebuild the APK against the new URL if the domain changed
# 4. Install; the client pulls everything from the server
```

---

## 7. Monitoring

Deliberately minimal. A single-user self-hosted app does not need Prometheus.

| Check | How | Frequency |
| --- | --- | --- |
| API alive | `docker compose` healthcheck | 30 s |
| App-level health | `curl /api/v1/health` from a cron on another machine | 5 min |
| Backup succeeded | Alert if `backup_dir` has no file newer than 36 h | Daily |
| Disk space | Alert below 1 GB free | Daily |
| Cert expiry | Caddy renews automatically; alert if <14 days | Weekly |

```bash
#!/usr/bin/env bash
# scripts/healthcheck.sh — run from cron on a different machine
set -u
URL="https://paisa.yourdomain.com/api/v1/health"
if ! curl -fsS --max-time 10 "$URL" | grep -q '"status":"ok"'; then
  echo "Paisa health check FAILED at $(date -u)" | mail -s "Paisa down" you@example.com
fi
```

**The best monitor is the app itself.** More → About shows last sync time and pending count
(FR-123). If the backend has been down, the pending count is non-zero and you see it the next time
you log an expense — which is daily.

---

## 8. Common operations

### Add a user (multi-user is not supported in v1.0, but the table exists)
```bash
docker compose exec api python -m scripts.create_user --email new@example.com
```

### Reset a password
```bash
docker compose exec api python -m scripts.reset_password --email you@example.com
```

### Force a full client resync
```bash
# On the device: More → About → "Reset sync cursor"
# Next pull fetches everything from the beginning. Local pending writes are preserved.
```

### Inspect the database
```bash
docker compose exec api sqlite3 /data/paisa.db
sqlite> .headers on
sqlite> SELECT COUNT(*), SUM(amount_minor)/100.0 FROM expense WHERE deleted_at IS NULL;
sqlite> PRAGMA integrity_check;
```

### Free disk space after heavy deletion
```bash
docker compose exec api sqlite3 /data/paisa.db "VACUUM;"
```

### Read logs
```bash
docker compose logs --since 1h api | jq 'select(.level=="ERROR")'
docker compose logs api | jq 'select(.request_id=="01J5X8K2M9Q3R7T1V4W6Y8Z0AB")'
```

The second command is why every log line carries a `request_id` (NFR-100) — it turns "something
failed sometime today" into a single correlated trace.

---

## 9. Incident response

```
1. ASSESS      Is data at risk, or only availability?
               Data at risk → stop the API immediately, then think.
               Availability only → you have time; the client works offline (NFR-030).

2. PRESERVE    Take a backup BEFORE attempting any fix, even if it looks corrupt.
               docker compose exec api python -c \
                 "from app.workers.jobs import backup_database; print(backup_database())"

3. DIAGNOSE    docker compose logs --since 30m api | jq 'select(.level=="ERROR")'
               curl -s .../health | jq
               docker compose exec api python -m scripts.verify_integrity

4. DECIDE      Fix forward if the cause is understood and the fix is small.
               Roll back (§4) if not. Rolling back is not a failure; it is the
               reason the previous version still exists.

5. VERIFY      Health endpoint · integrity check · log an expense from the phone.

6. WRITE IT DOWN  A GitHub issue with: what happened, root cause in one sentence,
                  what fixed it, what would have caught it earlier.
```

**Step 1's split matters.** The client works entirely offline, so an unreachable backend is an
inconvenience with no deadline. That removes the time pressure that causes people to make the
data-loss mistake while fixing an availability problem.

---

## 10. Maintenance schedule

| Task | Frequency | Command / action |
| --- | --- | --- |
| Verify a backup exists and is recent | Weekly | `ls -lt backups/ \| head` |
| **Rehearse a restore into a scratch volume** | Quarterly | §5 |
| Review dependency alerts | Weekly (Mon) | Security workflow results |
| Apply OS security updates | Monthly | `apt update && apt upgrade` |
| Rotate `PAISA_JWT_SECRET` | Yearly, or on exposure | Update env, restart, re-login |
| Prune old backups | Automatic | Nightly job, 14-day retention |
| Confirm the keystore backups are still readable | Yearly | Open the encrypted copy |
| Check APK size and cold-start against NFRs | Per release | Device smoke |

The quarterly restore rehearsal and the yearly keystore check are the two that feel unnecessary
right up until the day they are the only thing that matters.
