# Phase 7 monitoring and alerts

The backend exposes system-scoped monitoring and Socket.IO updates for the device-scoped MQTT data introduced in Phase 6. The simulator is the initial data source. Sensor and actuator controls remain on the Mega.

## REST API

Sign in first and use the greenhouse ID from GET /api/systems.

| Route | Result |
|---|---|
| GET /api/systems/:id/status | Device state, last sample time, and stale flag |
| GET /api/systems/:id/sensors/latest | Latest observed sample with its units represented in field names and stale flag |
| GET /api/systems/:id/sensors/history?range=1h | Reading history for 1h, 24h, 7d, or 30d. The default is 24h |
| GET /api/systems/:id/actuators | Reported state, mode, last activation, and fault |
| GET /api/systems/:id/actuators/history | Up to 100 recent actuator events |
| GET /api/systems/:id/alerts | Up to 100 recent alerts |
| PATCH /api/alerts/:id/acknowledge | Acknowledge as owner or operator. Repeating the request preserves the original acknowledgment |

History accepts limit from 1 to 500 and before set to the previous response's nextCursor. Pages are newest received row IDs first. Each point includes observedAt for chart ordering. A missing or inaccessible system returns 404 for a signed-in account. Signed-out requests return 401. A viewer cannot acknowledge alerts.

## Live updates

Connect the Socket.IO client with path /api/socket.io, the session cookie, and an allowed Origin. In browser clients use credentials if the configured UI origin is on a separate port. Emit system:join with the greenhouse ID as a string and check for {ok:true} in the acknowledgment. After joining or reconnecting, fetch a REST snapshot.

The server emits system:update with systemId and kind. Kinds include telemetry, status, actuators/state, events, and alerts. Refresh the relevant REST resource on each update. Every delivery rechecks the session and system membership. The server disconnects a revoked session on the next attempted delivery.

## Alert configuration

The scanner defaults to a 5-second interval, 15-second persistence before opening an alert, and a stale limit of 120 seconds. Set ALERT_SCAN_MS, ALERT_PERSIST_MS, and MONITOR_STALE_MS in the backend .env to change these values. In-flight persistence resets when the process restarts. Open alerts persist in MySQL and deduplicate by device and condition.

Reports cover gateway offline, stale or unavailable readings, reported actuator faults, and pH or TDS outside a validated common plant range. TDS plant alerts require ranges on the firmware's 500 scale. The current seed has no validated TDS targets. Set ALERT_WATER_MIN_PCT, ALERT_WATER_MAX_C, ALERT_AIR_MAX_C, or ALERT_FLOW_MIN_LPM to enable optional operating limits. Leave them blank until a threshold and sensor installation have been verified. Threshold-based alerts use hysteresis to avoid repeated opening near a boundary.

## Local verification

Run from the backend directory:

```powershell
node src/simulate.js normal
node src/simulate.js actuators
node src/simulate.js disconnect
Invoke-RestMethod http://127.0.0.1:3000/api/health
```

A simulator run ends offline. Inspect the device and alert endpoints with an authenticated session. After the persistence interval, the offline condition appears once. A stale alert can appear after the sample ages past MONITOR_STALE_MS plus the persistence interval. Acknowledgment records a user's review. Recovery resolves the underlying condition.

Disposable MySQL and Mosquitto tests passed for signed-out and unassigned access, authorized Socket.IO joins, live telemetry, history pagination, actuator activation and history, low-water hysteresis and deduplication, acknowledgment, actuator faults, offline and stale detection, and logout revocation. The low-water threshold in that test was a simulated operating limit. Chrome and iPhone Safari UI verification comes after the Flutter frontend is available.
