# Phase 4 local authentication setup

The backend uses bcryptjs for password hashing, jsonwebtoken for signed JWTs, and express-rate-limit for local per-IP credential throttling. Sessions use an 8-hour HttpOnly cookie and a MySQL session record. Logging out revokes that record. Registration creates an account with zero greenhouse memberships. The health endpoint remains public.

## Apply and start

1. From the backend directory, open MySQL as a local administrator. Run these commands at its prompt.

   ```sql
   USE smart_hydroponics;
   SOURCE database/migrations/003_auth_sessions.sql
   ```

2. Generate a signing secret in PowerShell and set AUTH_JWT_SECRET in the ignored backend .env. Keep the output local and use a separate secret per environment.

   ```powershell
   node -e "console.log(require('node:crypto').randomBytes(32).toString('hex'))"
   ```

   AUTH_ORIGIN defaults to http://127.0.0.1:3000. For a local frontend on a separate port, set CORS_ORIGIN to its exact origin, keep the same hostname on both URLs, and send requests with credentials. For Chrome and iPhone Safari deployment, use one HTTPS origin for the web app and API, set AUTH_ORIGIN to it, and set AUTH_SECURE_COOKIE=true. Production mode always requires a Secure cookie. The backend rejects mismatched Origin headers on auth routes and the diagnostic POST.

3. Restart the backend from the backend directory using `npm.cmd start`. Check `GET /api/health` and `GET /api/auth/me`. Expect HTTP 200 from health and HTTP 401 from me until login. HTTP 503 from me indicates missing or too-short AUTH_JWT_SECRET. A missing-table error during login means migration 003 needs to be applied to DB_NAME.

## Postman verification

Import [the Phase 4 collection](../backend/phase4.postman_collection.json). Set the test username and a local temporary test password of 12 or more characters and no more than 72 UTF-8 bytes. Use a new username on each run and keep Postman's cookie jar enabled. Send requests in collection order. The last two access checks need the following explicit grant after the account is registered and the no-access checks pass.

```sql
INSERT INTO system_users (system_id, user_id, role)
SELECT s.id, u.id, 'OWNER'
FROM hydroponic_systems AS s CROSS JOIN users AS u
WHERE s.system_key = 'greenhouse-001' AND u.username = 'your-test-username';
```

Use OWNER only for the intended local owner. VIEWER accounts can read assigned data; OWNER and OPERATOR can use the existing Mega diagnostic ping. Phase 4 binds the legacy unscoped telemetry endpoints to LEGACY_SYSTEM_KEY, which defaults to greenhouse-001. Only deploy these legacy routes with the single greenhouse feed described in Phase 2.

The collection covers validation, duplicate registration, failed and successful login, current user, no membership, successful membership, logout, and signed-out access. The same behavior was exercised with HTTP requests against disposable MySQL, including verification of the stored bcrypt hash, rejection of a forged origin, viewer restrictions, and rejection of a reused logged-out cookie. Browser sessions on Chrome and iPhone Safari will be checked when the app is running on those browsers. The Postman collection is supplied for local execution.
