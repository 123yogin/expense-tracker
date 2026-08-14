#!/usr/bin/env bash
# One-command local setup. Idempotent — safe to re-run.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "==> Backend"
cd backend

if [ ! -d .venv ]; then
  python3.12 -m venv .venv
fi
# shellcheck disable=SC1091
source .venv/bin/activate
pip install --quiet --upgrade pip
pip install --quiet -r requirements.txt -r requirements-dev.txt

if [ ! -f .env ]; then
  cp .env.example .env
  SECRET="$(openssl rand -hex 32)"
  # Fill in the required secret so the app can actually start (NFR-043).
  if sed --version >/dev/null 2>&1; then
    sed -i "s|^PAISA_JWT_SECRET=.*|PAISA_JWT_SECRET=${SECRET}|" .env
  else
    sed -i '' "s|^PAISA_JWT_SECRET=.*|PAISA_JWT_SECRET=${SECRET}|" .env
  fi
  echo "    generated PAISA_JWT_SECRET in backend/.env"
fi

if [ -d alembic/versions ] && [ -n "$(ls -A alembic/versions 2>/dev/null)" ]; then
  alembic upgrade head
else
  echo "    no migrations yet (expected before M1)"
fi

cd "$ROOT"

echo "==> Frontend"
cd frontend
npm install
[ -f .env ] || cp .env.example .env
if [ -f ../docs/04-api/openapi.yaml ]; then
  npm run gen:api || echo "    client generation skipped"
fi

cd "$ROOT"

cat <<'EOF'

Done. Two terminals:

  cd backend  && source .venv/bin/activate && uvicorn app.main:app --reload --port 8000
  cd frontend && npm run dev

  API docs: http://localhost:8000/docs
  App:      http://localhost:5173

Next: docs/10-delivery/01-roadmap-and-milestones.md — start at M0.
EOF
