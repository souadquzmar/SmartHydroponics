# Phase 8 Flutter web foundation

The Flutter project lives in `mobile`. It has a sign-in screen, session restoration, a protected greenhouse membership screen, and sign-out. The full monitoring and plant-management screens are Phase 9 work.

## Run the app

From the repository root, with MySQL and Mosquitto running:

```powershell
Set-Location mobile
& '../backend/flutter/bin/flutter.bat' pub get
& '../backend/flutter/bin/flutter.bat' build web
Set-Location ../backend
npm.cmd start
```

Open `http://127.0.0.1:3000/` in Chrome. Use a Phase 4 account. Sign-in opens the assigned greenhouse list. Reloading checks the existing session through /api/auth/me. Sign-out revokes the session on the backend. If an account has no membership, the app shows an empty assignment message.

Express serves the compiled app from `mobile/build/web` using the same origin as the REST API. go_router manages hash-based routes and access redirects. The Dart HTTP client sends browser credentials. The server's HttpOnly cookie holds the session token. No JWT is written to browser storage by Flutter.

For Chrome development with hot reload, start the backend with `CORS_ORIGIN=http://localhost:5173` and use:

```powershell
& '../backend/flutter/bin/flutter.bat' run -d chrome --web-hostname localhost --web-port 5173 --dart-define=API_BASE_URL=http://localhost:3000
```

Run that command from `mobile`. Use the same hostname on the UI and API URLs so the browser will send the session cookie. The release build defaults to the page's origin.

## Verification

From `mobile`, run `flutter analyze`, `flutter test`, and `flutter build web` using the installed SDK. The widget test covers sign-in, greenhouse loading, and sign-out with a mock API. A separate test covers restoring a signed-in session.

For iPhone Safari verification, open the same-origin app on a reachable HTTPS development host. The Windows loopback preview serves Chrome on this PC. iPhone verification needs a reachable deployment and an actual iPhone. Native mobile toolchains are unnecessary for this web target.

Verified locally: Flutter analysis, both tests, the release web build, and headless Chrome at a phone-sized viewport. Chrome called the running authentication API and redirected a signed-out visit to the protected greenhouse route. MySQL and MQTT were connected during the check.
