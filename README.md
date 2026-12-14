# feature/ui-backend-enhancements
# Partzzo — Mobile Spare-Parts Marketplace

A production-ready, role-based mobile spare-parts marketplace built with **Flutter (Dart)** and **Django + Django REST Framework + MySQL**, supporting **Admin**, **Dealer**, **Workshop**, and **User / Customer** profiles, transactional multi-seller checkout, an Admin CMS, reporting/audit logs, and a pluggable, grounded AI assistant.

---

## Project Structure

```text
partzzoapp/
├── backend/                     # Django + DRF + MySQL REST API
│   ├── partzzo_backend/         # Project settings, URLs, OpenAPI/Swagger
│   ├── core/                    # RBAC permissions, validators, throttling, seed command, tests
│   ├── accounts/                # Custom User, OTP, Admin Login, Password Reset, Addresses
│   ├── sellers/                 # Dealer & Workshop profiles, KYC documents, Seller dashboard
│   ├── vehicles/                # VehicleMake & VehicleModel compatibility catalog
│   ├── catalog/                 # Categories, Brands, Products, Images, Compatibility, Compare
│   ├── orders/                  # Cart, Coupons, Transactional Multi-Seller Checkout, Refunds, Disputes
│   ├── reviews/                 # Verified-purchase Reviews, Wishlist, Support Tickets
│   ├── notifications/           # In-app Notifications & Notification Templates
│   ├── cms/                     # Banners, Pages (Terms/Privacy/Support), FAQs, Announcements, Settings
│   ├── reports/                 # Admin KPIs, AuditLog, SearchLog, CSV Report Exports
│   ├── ai_assistant/            # Replaceable AIProvider (Gemini/OpenAI/Fallback) + grounded services
│   ├── .env.example             # Environment variable template (no real secrets)
│   └── requirements.txt
└── frontend/                    # Flutter Mobile Application
    └── lib/
        ├── core/                # Secure token storage (flutter_secure_storage)
        ├── services/            # Auto-refreshing HTTP/Multipart ApiService
        ├── widgets/             # Reusable UI components, StatusChip, AIBadge, ProductCard
        └── screens/
            ├── auth/            # Regular Login, Separate Admin Portal Login, Signup + KYC, OTP, Reset
            ├── user/            # Home (CMS), Search/AI Search/Compatibility, Product Detail/Compare, Cart/Checkout, Orders, Profile
            ├── seller/          # Shared role-aware Dealer & Workshop dashboard (AI Listing Assistant)
            ├── dealer/          # Dealer entry
            ├── workshop/        # Workshop entry
            └── admin/           # Admin Console (KPIs + AI Insights, Users/KYC, Catalog, Orders, CMS, Settings, Exports)
```

---

## Local Development Setup

### 1. Backend (Django + MySQL)

1. **Create and configure `.env`** in `d:\partzzoapp\backend\`:
   ```powershell
   Copy-Item backend\.env.example backend\.env
   ```
   Update `DB_NAME`, `DB_USER`, `DB_PASSWORD`, `DB_HOST`, and `DB_PORT` to match your MySQL instance (e.g., `localhost:3307`, database `partzoo`).

2. **Install Python dependencies**:
   ```powershell
   cd d:\partzzoapp\backend
   .\venv\Scripts\pip.exe install -r requirements.txt
   ```

3. **Run migrations & seed development data**:
   ```powershell
   .\venv\Scripts\python.exe manage.py migrate
   .\venv\Scripts\python.exe manage.py seed_partzzo
   ```

4. **Start the backend server**:
   ```powershell
   .\venv\Scripts\python.exe manage.py runserver 0.0.0.0:8000
   ```

5. **OpenAPI / Swagger Documentation**:
   - Swagger UI: `http://127.0.0.1:8000/api/docs/`
   - ReDoc: `http://127.0.0.1:8000/api/redoc/`
   - Raw OpenAPI Schema: `http://127.0.0.1:8000/api/schema/`

### 2. Sample Development Accounts (from `seed_partzzo`)

| Role | Email | Password | Login Screen |
|---|---|---|---|
| **Admin** | `admin@partzzo.com` | `Admin@12345` | **Admin Portal Sign-In** (`/api/v1/auth/admin/login`) |
| **Dealer (Verified)** | `dealer@partzzo.com` | `Dealer@12345` | Regular Login |
| **Workshop (Verified)** | `workshop@partzzo.com` | `Workshop@12345` | Regular Login |
| **User / Customer** | `user@partzzo.com` | `User@12345` | Regular Login |
| **Dealer (Pending KYC)** | `pending.dealer@partzzo.com` | `Dealer@12345` | Blocked until Admin approves |

### 3. Frontend (Flutter)

```powershell
cd d:\partzzoapp\frontend
flutter pub get
flutter run
```
> **Note**: By default, `ApiService.hostUrl` connects to `http://10.0.2.2:8000` on Android emulators and `http://127.0.0.1:8000` on Web/Windows/iOS. To target a custom host (e.g., physical phone on LAN or staging server), pass:
> ```powershell
> flutter run --dart-define=API_BASE_URL=http://192.168.1.50:8000
> ```

---

## Running Automated Tests

```powershell
cd d:\partzzoapp\backend
.\venv\Scripts\python.exe manage.py test core --verbosity=2
```
The test suite verifies:
- Public Admin registration rejection (`403`)
- Admin blocked from regular login & non-admins blocked from Admin login/APIs (`403`)
- Unverified Dealer/Workshop blocked until Admin approval
- Cross-seller object-level isolation
- Multi-seller checkout, atomic stock deduction, insufficient-stock rejection, and stock restoration on cancellation
- Allowed order status workflow transitions & verified-purchase reviews
- AI natural-language search, compatibility labeling (verified vs inferred), seller listing draft, and automatic fallback when an external AI provider fails.

---

## AI Service Configuration

AI runs strictly on the Django backend (`backend/ai_assistant/`). API keys are never sent to Flutter.

- Default (`AI_PROVIDER=fallback`): Works out-of-the-box with zero external API keys using deterministic typo/synonym normalization, filter extraction, and database-grounded queries.
- Google Gemini: Set `AI_PROVIDER=gemini` and `GEMINI_API_KEY=...` in `backend/.env`.
- OpenAI: Set `AI_PROVIDER=openai` and `OPENAI_API_KEY=...` in `backend/.env`.
- If an external provider times out or errors, Partzzo logs the error without PII and automatically falls back to `HeuristicFallbackProvider`.

---

## Order & Inventory Workflow

1. **Multi-Seller Split**: A single customer checkout creates one master `Order` and one `SellerOrder` per Dealer/Workshop.
2. **Backend Price Authority**: Totals (subtotals, coupon discounts, seller delivery fees, taxes, service charges, platform commissions) are calculated exclusively on Django.
3. **Atomic Stock Reservation**: Checkout locks each `Product` row (`select_for_update()`) inside `transaction.atomic()`, validates stock, deducts quantities, and triggers low-stock notifications.
4. **Allowed Status Transitions**:
   `pending_payment` -> `confirmed` -> `processing` -> `shipped` -> `delivered` (and `cancelled` / `refunded` with atomic stock restoration).

---

## Production Deployment Guide

### Deploy Backend to Render (One-Click Blueprint)

This repository includes [render.yaml](render.yaml) and [backend/build.sh](backend/build.sh):

1. Go to [Render Dashboard](https://dashboard.render.com/) -> **New +** -> **Blueprint**.
2. Connect your GitHub repository (`partzoo`) and select your branch (`feature/ui-backend-enhancements` or `main`).
3. Render automatically provisions:
   - **`partzzo-api`** (Django + Gunicorn Web Service, health check at `/api/v1/health`, Swagger docs at `/api/docs/`)
   - **`partzzo-db`** (Managed PostgreSQL database wired via `DATABASE_URL`, or replace `DATABASE_URL` with your external MySQL `DB_*` variables)
4. Once live (e.g. `https://partzzo-api.onrender.com`), point Flutter to your hosted backend:
   ```powershell
   flutter run --dart-define=API_BASE_URL=https://partzzo-api.onrender.com
   # Or build a release APK:
   flutter build apk --release --dart-define=API_BASE_URL=https://partzzo-api.onrender.com
   ```
5. *(Recommended)* Set `SEED_DEMO_DATA=false` after the first deploy, and configure `STORAGE_BACKEND=s3` or `gcs` for persistent media uploads.

### Manual Production Checklist

1. **Environment**: Set `DJANGO_DEBUG=False`, a strong random `DJANGO_SECRET_KEY`, explicit `DJANGO_ALLOWED_HOSTS`, and strict `CORS_ALLOWED_ORIGINS`.
2. **HTTPS**: Enable `SECURE_SSL_REDIRECT=True`, `SESSION_COOKIE_SECURE=True`, `CSRF_COOKIE_SECURE=True` behind Nginx / Cloud Load Balancer with TLS.
3. **Database**: Provision managed MySQL 8+ (Cloud SQL / RDS) with `utf8mb4` and automated backups; run `python manage.py migrate`.
4. **Media Storage**: Set `STORAGE_BACKEND=s3` (AWS S3) or `STORAGE_BACKEND=gcs` (Google Cloud Storage) with bucket credentials in environment variables.
5. **Static Files & App Server**:
   ```bash
   python manage.py collectstatic --noinput
   gunicorn partzzo_backend.wsgi:application --bind 0.0.0.0:8000 --workers 4
   ```
6. **Admin Provisioning**: Create production admins exclusively via `python manage.py createsuperuser` or the protected Admin Console. Never expose public Admin signup.
7. **Third-Party Integrations (Optional)**:
   - Payment Gateway: Replace the simulated capture in `orders/services.py` (`execute_checkout`) with Razorpay/Stripe webhook verification.
   - Email / Push / SMS: Configure SMTP (`EMAIL_BACKEND=django.core.mail.backends.smtp.EmailBackend`), `FCM_SERVER_KEY`, and `SMS_API_KEY` in `.env`.
=======
# Automobile Parts Network Platform 🚗🛠️

An interconnected B2B and B2C marketplace designed to streamline the procurement of automobile parts locally within Qatar. This platform bridges the gap between local parts shops, automobile workshops, and everyday retail customers through dynamic pricing tiers, third-party logistics (3PL) integration, and automated notification systems.

---

## 🏗️ System Architecture

This repository is organized into a monorepo structure containing both the mobile application frontend and the API backend.

*   **[`/frontend`](./frontend/)**: Cross-platform mobile application built with Flutter (Dart).
*   **[`/backend`](./backend/)**: RESTful API and core business logic built with Python and MySQL.

## ✨ Core Platform Modules

1.  **End-Customer Portal (B2C):** Public-facing retail interface with standard pricing and real-time order tracking.
2.  **Workshop Portal (B2B):** Secure, password-protected portal granting access to wholesale pricing and the ability to submit custom requests for unlisted parts.
3.  **Parts Shop Portal (Sellers):** Inventory management, dynamic pricing tier controls, and custom order quoting.
4.  **Logistics & Notifications:** Automated payment webhooks and API integrations with external B2B delivery channels (3PL).

---

## 🗺️ Roadmap (Qatar Phase 1)

*   **Months 1-6 (Development):** UI development, API integrations, and core feature mapping.
*   **Months 7-8 (Testing):** System integration testing, focusing on pricing tier security and 3PL data flows.
*   **Months 9-10 (Audits):** Penetration testing on payment gateways and database load testing.
*   **Months 11-12 (Deployment):** UAT, staging deployment, and production launch.

*For specific setup instructions, please refer to the README files within the `frontend` and `backend` directories.*
## main
