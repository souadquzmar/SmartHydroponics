# Development progress

## Phase 1 â€” Windows environment setup

Objective: verify the local tools needed for the backend and Android development.

| Check | Actual result |
|---|---|
| Node.js, npm, Git | Node.js 24.14.0, npm 11.9.0, Git 2.47.1 |
| VS Code and Postman | VS Code CLI and Postman 12.16.1 found |
| Existing backend | Express, MQTT.js, MySQL2, CORS and dotenv are already in the lockfile. npm ci installed the dependencies and reported two moderate audit findings. Node syntax checks passed for server.js, routes.js and mqtt.js. |
| Database | The XAMPP installation contains MariaDB 10.4.32. Installed MySQL Community Server 8.4.9 through Windows Package Manager and verified mysql.exe --version. The MySQL84 service was observed running, and the user confirmed SQL login. MySQL Workbench is installed and registered in WinGet. The user confirmed Phase 1 completed successfully, including the Workbench check. |
| Mobile tooling | Flutter 3.50.1 and Dart 3.14.0 were verified in user-provided Flutter Doctor output. Chrome (web) was detected in Flutter Doctor. The Android Studio download was stopped after the target changed to Chrome and iPhone. Safari verification remains pending until the app is available. |
| MQTT | Installed Eclipse Mosquitto 2.1.4. MQTT.js delivered a QoS 1 message through a temporary broker on localhost port 18883. The test process was stopped afterward. |
| Local configuration | No backend .env file was found. Backend health and hardware integration have not been tested. |

### Setup and verification checklist

- [x] From the repository root, run `Set-Location backend`, then `npm.cmd ci`. Verify with `npm.cmd ls --depth=0`. The Express backend uses dotenv for configuration, CORS for browser access, MQTT.js for broker communication, MySQL2 for database queries, and nodemon for development restarts.
- [x] Configured [MySQL Community Server 8.4](https://dev.mysql.com/downloads/mysql/8.4.html?os=3) and verified SQL login.
- [x] Verified the local connection from MySQL Workbench, per user confirmation.
- [x] Installed [Eclipse Mosquitto for Windows](https://mosquitto.org/download/) with `winget install --id EclipseFoundation.Mosquitto --exact` and verified local QoS 1 publish/subscribe. To run it manually during development, open a separate PowerShell terminal and run `& "C:/Program Files/mosquitto/mosquitto.exe" -p 1883 -v`. Verify from a second terminal with `Test-NetConnection 127.0.0.1 -Port 1883`. If the port is busy, check for an existing broker before starting another.
- [x] Installed the VS Code Flutter and Dart extensions with `code.cmd --install-extension Dart-Code.flutter`.
- [x] Installed and verified Flutter 3.50.1 and Dart 3.14.0. The local SDK is installed at backend/flutter and excluded from Git.
- [x] Flutter Doctor detects Chrome (web) on Windows. Start with Flutter web and verify the app in Chrome and iPhone Safari once built. A native iPhone build would require macOS and Xcode.
- [x] Phase 1 confirmed successful by the user.

Use `npm.cmd` and `code.cmd` on Windows PowerShell if execution policy blocks their PowerShell shims. Keep database, Wi-Fi, and broker credentials local.

## Phase 2 â€” Architecture and communication design

The current firmware and schema were inspected. See [Phase 2 design](PHASE_2_DESIGN.md) for MQTT and UART contracts, the relational model, REST and Socket.IO behavior, and the review checklist. Confirmed one greenhouse and TDS-only nutrient concentration reporting. Phase 2 approved by the user.

## Phase 3 â€” Database and backend foundation

Migrations, a single-greenhouse development seed, and the environment template are ready. Disposable MySQL and Mosquitto verification passed. See [Phase 3 local setup](PHASE_3_SETUP.md) for the SQL commands and expected health response. The user confirmed that the local migrations and seed succeeded. A follow-up request to the running local API confirmed database OK and MQTT connected. Phase 3 is complete. Phase 4 is next.

## Phase 4 â€” Authentication and greenhouse access

Authentication, revocable JWT cookie sessions, and membership protection are implemented. The disposable MySQL HTTP checks passed. The migration was applied locally, the running backend can read the session table, the health endpoint reports database OK and MQTT connected, and a signed-out request returns HTTP 401. See [Phase 4 setup and Postman verification](PHASE_4_AUTH.md). Phase 5 started on request. Postman and browser checks remain pending.

## Phase 5 â€” Plant management

The catalog and greenhouse selections are implemented and disposable MySQL HTTP checks passed. Local activation was verified through the five image references, table grant, signed-out HTTP 401 and healthy database/MQTT connections. Phase 6 started after user confirmation to continue. See [Phase 5 setup](PHASE_5_PLANTS.md).

## Phase 6 â€” MQTT and hardware simulation

The simulator, device-scoped MQTT ingestion, and migration 005 are active locally. All ten scenarios passed against disposable MySQL and Mosquitto. A local normal sample with TDS 750 ppm was verified in MySQL. See [Phase 6 simulator](PHASE_6_SIMULATOR.md). Phase 7 is live monitoring and alerts.

## Phase 7 â€” Live monitoring and alerts

System-scoped monitoring, Socket.IO, and alert evaluation are implemented. Disposable MySQL and Mosquitto integration tests passed. See [Phase 7 monitoring](PHASE_7_MONITORING.md) for endpoint and configuration details.

## Phase 8 â€” Flutter web foundation

Flutter web runs locally in the same origin as the API. Analysis, two Flutter tests, the production web build, and a headless Chrome check passed. Chrome rendered the protected route at a phone-sized viewport, called the live auth API, and redirected the signed-out session to sign-in. See [Phase 8 web setup](PHASE_8_WEB.md). iPhone Safari testing awaits a reachable deployment. Phase 9 is the full screen implementation.

## Phase 9 â€” Greenhouse screens

Phase 9 screens are implemented and active locally. Flutter analysis, five tests, the JavaScript build, and authenticated Chrome checks passed. The UI includes the dashboard, plant selection, sensor history, read-only actuator activity, alerts and acknowledgment, account settings, and registration. Two simulated circulation pump events were verified in local MySQL. See [Phase 9 screen guide](PHASE_9_SCREENS.md). Real iPhone Safari verification remains pending. Phase 10 is the advisory AI assistant.

## Phase 10 â€” Advisory greenhouse assistant

The assistant is active locally in mock mode. Disposable MySQL tests verified system and session isolation, persisted turns, grounded simulator data, the external provider request shape, and failure handling against a local stub. Flutter analysis, six tests, the JavaScript release build, and an authenticated Chrome check passed. See [Phase 10 assistant guide](PHASE_10_ASSISTANT.md). A live external provider and real iPhone Safari remain unverified. Phase 11 is hardware integration.

## Phase 11 â€” Physical hardware integration

Physical gateway mapping and legacy-to-dashboard ingestion are active locally. The Mega and both ESP32 Wi-Fi builds passed. A disposable MQTT smoke test verified the dashboard API with representative firmware messages. See [Phase 11 bench checklist](PHASE_11_HARDWARE.md). Windows detected virtual and Bluetooth ports only. Physical checks remain blocked until the boards are connected and an authenticated broker is reachable from the ESP32.

The user subsequently confirmed the boards were connected and the local app worked. Phase 12 verified stored physical readings. The diagnostic round trip and offline operation still need a live bench check.

## Phase 12 â€” System tests

The local web entry point, signed-out access checks, database, backend syntax, and all six Flutter tests passed. The configured broker was unreachable. A follow-up confirmed MQTT diagnostic behavior with an isolated broker and test responder. The unused temporary HTTP hardware routes were removed and verified to return HTTP 404. See [the system test results](PHASE_12_SYSTEM_TESTS.md) for evidence and remaining checks.

## Phase 13 â€” Deployment preparation and demonstration

The [deployment and demonstration checklist](PHASE_13_DEPLOYMENT.md) is prepared. The local Flutter JavaScript release build passed. Deployment and iPhone Safari verification are pending.
