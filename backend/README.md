# Smart Hydroponic Greenhouse — Backend

Node.js + Express + MQTT.js + MySQL backend.

## What this starter does

- Subscribes to `greenhouse/#` on your existing Mosquitto broker.
- Parses the Mega's comma-separated `DATA`, `INFO`, and `ALERT` messages.
- Stores telemetry readings, events, and alerts in MySQL.
- Exposes telemetry and diagnostic REST endpoints for the future web/mobile application.
- Tracks MQTT connection state and the latest ESP32 system status.

A diagnostic ping verifies the command path through the ESP32 to the Mega and back.

## 1. Requirements

- Node.js 20+
- MySQL 8+
- Your existing Mosquitto broker
- The ESP32 gateway publishing to `greenhouse/telemetry`, `greenhouse/events`, `greenhouse/alerts`, and `greenhouse/system/status`

## 2. Create the database

Log in to MySQL as an administrator and run `database/schema.sql`. For example:

```bash
mysql -u root -p < database/schema.sql
```

The schema creates the `smart_hydroponics` database and a restricted application user. **Change the example database password in the SQL file before running it.** Alternatively, create the database/user yourself and adjust `.env`.

## 3. Configure environment

```bash
cp .env.example .env
```

Edit `.env`:
- `MQTT_PASSWORD`: the password for your existing Mosquitto `greenhouse` user.
- `DB_PASSWORD`: the MySQL application user's password.
- Keep `MQTT_URL=mqtt://127.0.0.1:1883` when the backend runs on the same Mac as Mosquitto.
- If the broker is on another machine, use that machine's reachable IP instead of `127.0.0.1`.

Do not commit `.env` or share passwords.

## 4. Install and run

```bash
npm install
npm run dev
```

For normal execution:

```bash
npm start
```

The server listens on `http://127.0.0.1:3000` by default.

## 5. Test the API

```bash
curl http://127.0.0.1:3000/api/health
curl http://127.0.0.1:3000/api/telemetry/latest
curl "http://127.0.0.1:3000/api/telemetry/history?limit=20"
curl "http://127.0.0.1:3000/api/events?limit=20"
curl "http://127.0.0.1:3000/api/alerts?limit=20"
curl http://127.0.0.1:3000/api/system/status
```

Initially, history endpoints may return empty arrays until new MQTT messages arrive.

## MQTT message format supported

Telemetry example:

```text
DATA,ph=11.94,tds=779.0,waterTemp=17.81,humidity=63.2,airTemp=20.2,heater=ON,light=OFF,lighting=BRIGHT,fan=OFF,pump=OFF,flowLpm=0.00,ldr=76,ledPwm=0,water=UNKNOWN
```

Events and alerts are stored as their original message text, together with topic and timestamp. Telemetry fields that are `UNKNOWN` or not numeric are stored as SQL `NULL` where appropriate.

## API overview

| Method | Endpoint | Purpose |
|---|---|---|
| GET | `/api/health` | API, database, and MQTT health |
| GET | `/api/telemetry/latest` | Most recent telemetry row |
| GET | `/api/telemetry/history?limit=100` | Recent telemetry rows |
| GET | `/api/events?limit=100` | Recent INFO events |
| GET | `/api/alerts?limit=100` | Recent ALERT messages |
| GET | `/api/system/status` | Latest retained ESP32 status and MQTT connection |

## Verify the ESP32–Mega UART link

The backend publishes `PING,<id>` to `greenhouse/commands`. The ESP32 subscribes, writes the command to the Mega over UART, and publishes the Mega's `PONG,<id>` reply to `greenhouse/commands/reply`. Allow the backend to publish commands and subscribe to replies, and the ESP32 to subscribe to commands and publish replies in your Mosquitto ACL. Both messages use QoS 0 and are sent without retention.

Wire the boards for 9600 baud, 8 data bits, no parity, and one stop bit. Use a UART-compatible 5 V / 3.3 V level shifter for the signal lines and connect both grounds.

| Source | Destination |
|---|---|
| Mega D18 (TX1, 5 V) | ESP32 GPIO16 (RX2, 3.3 V) |
| ESP32 GPIO17 (TX2, 3.3 V) | Mega D19 (RX1, 5 V) |
| Mega GND | ESP32 GND |

With both firmware sketches uploaded and the backend running, call the endpoint:

```bash
curl -X POST http://127.0.0.1:3000/api/mega/ping
```

HTTP 200 with `status: "ok"` and a `requestId` confirms a matching reply from the Mega. HTTP 503 means the backend's MQTT command path is unavailable. HTTP 504 means no matching reply arrived within five seconds. HTTP 429 means another ping is in progress. The ping has no effect on greenhouse controls.



## Notes

- The backend subscribes with QoS 0 because the current ESP32 gateway publishes through PubSubClient at QoS 0.
- Messages published while the backend is offline are not guaranteed to be recovered unless the publisher/broker setup is later changed to queue or persist them.
- Use a local development network first. Before exposing the API outside your laptop/network, add authentication, authorization, HTTPS, input/rate limiting, and secure secret management.
