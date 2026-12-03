# Phase 3 local setup

The backend already uses Express, dotenv, MQTT.js and MySQL2. Phase 3 adds a repeatable SQL foundation and sets pooled MySQL sessions to UTC. No npm dependency changes are required.

## Apply the database files

From `C:/Users/Msys/Desktop/hydroponics/backend` in PowerShell, open the MySQL client. Use an administrator account for schema changes.

```powershell
& 'C:/Program Files/MySQL/MySQL Server 8.4/bin/mysql.exe' -h 127.0.0.1 -u root -p
```

Run the following in the **mysql prompt**, one statement at a time. `001` installs the existing tables in the selected database, `002` extends them for system access, TDS telemetry, plants, actuators, alerts and chat, and the development seed provisions one simulator gateway and five plant names. The seed includes no account credentials or plant thresholds.

```sql
CREATE DATABASE IF NOT EXISTS smart_hydroponics
  CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE smart_hydroponics;
SOURCE database/migrations/001_legacy_baseline.sql
SOURCE database/migrations/002_system_foundation.sql
SOURCE database/seeds/development.sql
SELECT system_key, name FROM hydroponic_systems;
SELECT d.device_key, d.online_state, s.system_key
FROM devices AS d JOIN hydroponic_systems AS s ON s.id = d.system_id;
SELECT slug FROM plants ORDER BY slug;
SELECT @@session.time_zone;
SHOW INDEX FROM sensor_readings WHERE Key_name = 'idx_readings_history';
```

Expect one seeded greenhouse and simulator gateway, five plant names in a fresh schema, a UTC offset of `+00:00`, and an index ordered by device, observation time and ID. If `SOURCE` cannot find the file, confirm you launched the client from `backend`. Stop and review the error if a SQL statement fails.

On a fresh local installation, provision an application account and grant only runtime access. Keep the generated password local.

```sql
CREATE USER 'hydroponics_app'@'127.0.0.1' IDENTIFIED BY RANDOM PASSWORD;
GRANT SELECT, INSERT, UPDATE ON smart_hydroponics.* TO 'hydroponics_app'@'127.0.0.1';
```

If that account already exists, use the existing credentials and verify its grants. Existing legacy devices stay unassigned unless explicitly mapped. The seed provisions the simulator identity for development.

## Start and check the backend

From `backend` in PowerShell, copy `.env.example` to `.env` if the file is absent. Fill in the application DB username and password and the credentials for your local Mosquitto listener. The template keeps the API on loopback. Start the broker separately, then run the backend.

```powershell
if (!(Test-Path .env)) { Copy-Item .env.example .env }
npm.cmd ci
npm.cmd start
```

In another PowerShell terminal, run:

```powershell
Invoke-RestMethod http://127.0.0.1:3000/api/health
```

Expect `api: ok`, `database: ok`, and `mqtt: connected` with a reachable broker and valid credentials. `lastMqttMessageAt` can be null until a message arrives. If MySQL returns access denied, verify the account, host and grants in Workbench. If MQTT stays disconnected, check the broker listener and credentials in `.env`. No physical hardware is needed for this check.

## Verification performed

- MySQL 8.4.9 accepted both migrations and the seed twice in a disposable database.
- The seed produced one greenhouse, one linked simulator gateway, and five plants.
- Duplicate telemetry message IDs for the same device and orphan device references were rejected.
- The history index and UTC settings on migration and runtime sessions were verified.
- The existing API returned HTTP 200 with database OK and MQTT connected against disposable MySQL and Mosquitto instances.
- The user’s MySQL database was left for local setup and confirmation. Phase 4 adds bcrypt, JWT sessions, and per-system authorization after Phase 3 is confirmed.
