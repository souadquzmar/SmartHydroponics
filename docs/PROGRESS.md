# Development progress

## Phase 1 — Windows environment setup

Objective: verify the local tools needed for the backend and Android development.

| Check | Actual result |
|---|---|
| Node.js, npm, Git | Node.js 24.14.0, npm 11.9.0, Git 2.47.1 |
| VS Code and Postman | VS Code CLI and Postman 12.16.1 found |
| Existing backend | Express, MQTT.js, MySQL2, CORS and dotenv are already in the lockfile. npm ci installed the dependencies and reported two moderate audit findings. Node syntax checks passed for server.js, routes.js and mqtt.js. |
| Database | The XAMPP installation contains MariaDB 10.4.32. Installed MySQL Community Server 8.4.9 through Windows Package Manager and verified mysql.exe --version. The MySQL84 service was observed running, and the user confirmed SQL login. MySQL Workbench is installed and registered in WinGet. The Workbench connection test is pending. |
| Mobile tooling | Flutter 3.50.1 and Dart 3.14.0 were verified in user-provided Flutter Doctor output. Chrome (web) was detected in Flutter Doctor. The Android Studio download was stopped after the target changed to Chrome and iPhone. Safari verification remains pending until the app is available. |
| MQTT | Installed Eclipse Mosquitto 2.1.4. MQTT.js delivered a QoS 1 message through a temporary broker on localhost port 18883. The test process was stopped afterward. |
| Local configuration | No backend .env file was found. Backend health and hardware integration have not been tested. |

### Setup and verification checklist

- [x] From the repository root, run `Set-Location backend`, then `npm.cmd ci`. Verify with `npm.cmd ls --depth=0`. The Express backend uses dotenv for configuration, CORS for browser access, MQTT.js for broker communication, MySQL2 for database queries, and nodemon for development restarts.
- [x] Configured [MySQL Community Server 8.4](https://dev.mysql.com/downloads/mysql/8.4.html?os=3) and verified SQL login.
- [ ] Open the installed [MySQL Workbench](https://dev.mysql.com/downloads/workbench/) and verify a connection to the local MySQL server. In MySQL Configurator, select a local development instance and choose a password locally. Verify from PowerShell with `& 'C:/Program Files/MySQL/MySQL Server 8.4/bin/mysql.exe' -h 127.0.0.1 -u root -p -e "SELECT VERSION();"` and connect to the same server in Workbench. If port 3306 is in use, check whether XAMPP is running before starting MySQL.
- [x] Installed [Eclipse Mosquitto for Windows](https://mosquitto.org/download/) with `winget install --id EclipseFoundation.Mosquitto --exact` and verified local QoS 1 publish/subscribe. To run it manually during development, open a separate PowerShell terminal and run `& "C:/Program Files/mosquitto/mosquitto.exe" -p 1883 -v`. Verify from a second terminal with `Test-NetConnection 127.0.0.1 -Port 1883`. If the port is busy, check for an existing broker before starting another.
- [x] Installed the VS Code Flutter and Dart extensions with `code.cmd --install-extension Dart-Code.flutter`.
- [x] Installed and verified Flutter 3.50.1 and Dart 3.14.0. The local SDK is installed at backend/flutter and excluded from Git.
- [x] Flutter Doctor detects Chrome (web) on Windows. Start with Flutter web and verify the app in Chrome and iPhone Safari once built. A native iPhone build would require macOS and Xcode.
- [ ] Confirm Phase 1 works before starting Phase 2. Schema migrations, device credentials, and application features belong to later phases.

Use `npm.cmd` and `code.cmd` on Windows PowerShell if execution policy blocks their PowerShell shims. Keep database, Wi-Fi, and broker credentials local.
