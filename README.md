# 💰 Expense Tracker

A full-stack personal finance management application with expense tracking, budgeting, income management, smart categorization, and reporting.

## Architecture

```
┌──────────────┐     ┌──────────────┐     ┌──────────────┐
│   React SPA  │────▶│  Flask API   │────▶│  PostgreSQL  │
│  (Vite)      │     │              │     │              │
└──────────────┘     └──────────────┘     └──────────────┘
       │                    │
       │              ┌─────┴─────┐
       │              │ AWS       │
       └──────────────│ Cognito   │
                      │ (Auth)    │
                      └───────────┘
```

### Backend Architecture

```
backend/
├── app.py                    # Application factory
├── config.py                 # Centralized configuration
├── database.py               # Connection pooling & migrations
├── auth.py                   # JWT middleware (AWS Cognito)
├── middleware.py              # Logging, security headers, rate limiting
├── validators.py             # Input validation
├── errors.py                 # Error handlers
│
├── blueprints/               # Route handlers (one per feature)
│   ├── categories.py
│   ├── expenses.py
│   ├── income.py
│   ├── budgets.py
│   ├── reports.py
│   └── ...
│
├── migrations/               # SQL migrations (tracked)
├── tests/                    # Pytest test suite
│   ├── conftest.py
│   └── test_validators.py
│
├── requirements.txt
└── .env.example
```

## Tech Stack

| Component | Technology |
|-----------|-----------|
| Backend | Python 3.12, Flask 3.0 |
| Database | PostgreSQL 16 |
| Auth | AWS Cognito (JWT) |
| Frontend | React 18, Vite, TailwindCSS |
| Mobile | React Native (Expo) |

## Quick Start

### Prerequisites

- Python 3.10+
- Node.js 18+
- PostgreSQL 14+ (or Docker)

#### Backend

```bash
cd backend

# 1. Create virtual environment
python -m venv venv
source venv/bin/activate  # Linux/Mac
# venv\Scripts\activate   # Windows

# 2. Install dependencies
pip install -r requirements.txt

# 3. Configure environment
cp .env.example .env
# Edit .env with your database URL, Cognito config, etc.

# 4. Start development server
python app.py
```

#### Frontend

```bash
cd frontend

# 1. Install dependencies
npm install

# 2. Configure environment
cp .env.example .env
# Edit .env with your API URL and Cognito public config

# 3. Start development server
npm run dev
```

## Environment Configuration

### Backend (.env)

| Variable | Required | Description |
|----------|----------|-------------|
| `DATABASE_URL` | ✅ | PostgreSQL connection string |
| `COGNITO_USER_POOL_ID` | ✅ | AWS Cognito User Pool ID |
| `COGNITO_REGION` | ✅ | AWS region (e.g., `ap-south-1`) |
| `COGNITO_APP_CLIENT_ID` | ✅ | Cognito App Client ID (public, no secret) |
| `FLASK_SECRET_KEY` | ✅ | Random 64-char hex string |
| `FRONTEND_ORIGINS` | ✅ | Comma-separated CORS origins |
| `FLASK_DEBUG` | ❌ | `true` for development (default: `false`) |
| `PORT` | ❌ | API port (default: `5001`) |
| `LOG_LEVEL` | ❌ | `DEBUG`, `INFO`, `WARNING` (default: `INFO`) |

### Frontend (.env)

| Variable | Required | Description |
|----------|----------|-------------|
| `VITE_API_URL` | ✅ | Backend API URL |
| `VITE_COGNITO_USER_POOL_ID` | ✅ | Cognito User Pool ID |
| `VITE_COGNITO_REGION` | ✅ | AWS region |
| `VITE_COGNITO_CLIENT_ID` | ✅ | Cognito App Client ID |

> ⚠️ **NEVER put secrets in frontend .env** — all `VITE_` vars are bundled into client JavaScript.

## Running Tests

```bash
cd backend

# Run all tests
pytest

# Run with coverage
pytest --cov=. --cov-report=html

# Run only unit tests
pytest -m unit

# Run specific test file
pytest tests/test_validators.py -v
```

## API Response Format

All endpoints return a consistent JSON structure:

**Success:**
```json
{
    "success": true,
    "data": { ... },
    "meta": { "page": 1, "per_page": 50, "total": 200, "total_pages": 4 }
}
```

**Error:**
```json
{
    "success": false,
    "error": {
        "code": "VALIDATION_ERROR",
        "message": "Amount must be greater than zero"
    }
}
```

## License

Private project.
