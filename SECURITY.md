# 🔐 Security Remediation — ACTION REQUIRED

A multi-perspective review (2026-07-14) found **live secrets present in the working tree**.
Because this folder is synced to OneDrive and the frontend build has already shipped the
Cognito client secret to browsers, **treat every secret below as compromised and rotate it now.**

These are actions only you can take (AWS/Cognito console). The code has already been changed
to stop *using* the browser-side secret; the steps below finish the job.

---

## 1. Rotate compromised credentials (do first)

| Secret | Where it leaked | Action |
|--------|-----------------|--------|
| **AWS IAM access key** (`AKIA…`) | `backend/.env` (`AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY`) | AWS Console → IAM → the user → Security credentials → **deactivate + delete** this key, create a new one. Prefer an **IAM role on the EC2 instance** instead of a static key. |
| **Cognito app-client secret** (`1uj…`) | `backend/.env`, `frontend/.env`, **baked into `frontend/dist/`** | Create a **new public app client with NO secret** (see §2), then delete the old client. |
| **Postgres password** (`expense_…_2024`, redacted) | root `.env`, `docker-compose.yml`, `backend/tests/conftest.py` | Change the DB password; update `.env` only. Pick a strong random value. |
| **Flask secret key** (`expense-tracker-…-2024`, redacted) | root `.env`, `backend/.env` | Replace with a strong random value: `python -c "import secrets; print(secrets.token_hex(32))"` |
| **EC2 SSH private key** | `expense_tracker.pem` (repo root) | Rotate the EC2 key pair (create new key pair, replace `authorized_keys` on the box, retire the old one). Never store the `.pem` inside the project folder. |

---

## 2. Switch the SPA to a public Cognito client (fixes the bundled secret)

The frontend code already supports a **secret-less** client — it only computes `SECRET_HASH`
when `VITE_COGNITO_CLIENT_SECRET` is set. Do this in order so live login never breaks:

1. **Cognito console** → your User Pool → App integration → App clients → **Create app client**
   - Type: **Public client** (Single-page application) — **Generate client secret: OFF**
   - Enable auth flow: `ALLOW_USER_PASSWORD_AUTH` (+ `ALLOW_REFRESH_TOKEN_AUTH`)
2. Update **`frontend/.env`**: set `VITE_COGNITO_CLIENT_ID` to the **new** client id and
   **delete the `VITE_COGNITO_CLIENT_SECRET` line entirely.**
3. Update the backend's `COGNITO_APP_CLIENT_ID` (`backend/.env`) to the new client id and
   delete `COGNITO_APP_CLIENT_SECRET`.
4. **Rebuild the frontend** and **delete the old `frontend/dist/`** (it still contains the old
   secret): `cd frontend && rm -rf dist && npm run build`.
5. Delete the old (secret) app client in Cognito.

> A `console.warn` now fires at runtime if `VITE_COGNITO_CLIENT_SECRET` is ever set again.

---

## 3. Get secrets out of the working tree

The root `.gitignore` already excludes `.env` and `*.pem`, but the files are physically present
in a cloud-synced folder. After rotating:

```bash
# from the project root
rm -f expense_tracker.pem          # keep the rotated key OUTSIDE this folder (e.g. ~/.ssh)
```

- Keep only `*.env.example` files in the project; never real `.env`.
- The `mobile_frontend/` git repo has a remote (`github.com/123yogin/expense-tracker-mobile`).
  It tracks `.env.production` — verify no real secret was ever pushed there:
  `git -C mobile_frontend log -p -- .env.production` and scrub history if needed
  (`git filter-repo` or BFG), then force-push and rotate anything exposed.

---

## 4. Production hardening (follow-up, not emergency)

- Move secrets to **AWS Secrets Manager / SSM Parameter Store**, injected at runtime.
- Rate limiting uses in-memory storage, so it won't hold across restarts or multiple
  processes → back it with **Redis** and apply per-route limits to auth/write endpoints
  (`backend/middleware.py`) before running more than one worker.
- Set a `Content-Security-Policy` header and only send HSTS over HTTPS (`backend/middleware.py`).
- Sanitize CSV export cells against formula injection (`backend/blueprints/export.py`).

---

### Already fixed in code by this pass
- App-crash bug (`GlobalNotifications` import) — web app was failing to render.
- Fake receipt OCR that injected **random amounts** into expenses — now stores photos only.
- Client-secret guard + removal of dead frontend files that displayed auth/token info.
- Deleted the unused "clean architecture" backend layer (was dead code alongside live blueprints).
