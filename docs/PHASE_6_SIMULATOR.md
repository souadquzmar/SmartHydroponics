# Phase 6 MQTT simulator

This phase exercises the backend with simulated data for the seeded gateway `greenhouse-001`. It uses the device-scoped JSON MQTT topics. The physical firmware continues to use the existing greenhouse topics. Simulator runs publish readings and reported states only.

## Local setup

With MySQL and Mosquitto running, open the MySQL administrator prompt from the backend directory, then run:

```sql
USE smart_hydroponics;
SOURCE database/migrations/005_device_ingestion.sql
SOURCE database/seeds/development.sql
```

Restart the backend. The existing runtime database grants cover the new tables. For a broker with ACLs, allow the simulator identity to write only its own telemetry, status, events, and actuator state topics. Give the backend read access to those topics and retain its existing legacy permissions. To use separate MQTT credentials, set SIM_MQTT_USERNAME and SIM_MQTT_PASSWORD in the ignored backend .env. The default device ID is greenhouse-001. Another ID requires a provisioned active device linked to a greenhouse.

## Run scenarios

From the backend directory in PowerShell:

```powershell
node src/simulate.js normal
node src/simulate.js abnormal-tds
node src/simulate.js disconnect
```

| Scenario | Result |
|---|---|
| normal | Saves an ordinary simulated sample |
| abnormal-ph | Saves a pH of 8.2 |
| abnormal-tds | Saves a TDS of 1300 ppm |
| low-water | Saves a simulated reservoir level of 12 percent |
| hot | Saves water at 32 °C and air at 39 °C |
| invalid | Publishes a string as pH. The backend rejects the sample |
| missing | Omits pH and sends explicit null for TDS. Both are stored as NULL |
| actuators | Records circulation pump ON then OFF and a separate device event |
| duplicate | Sends the same reading ID twice. MySQL saves one row |
| disconnect | Closes the connection abruptly. Mosquitto publishes the retained OFFLINE Last Will |

The scenarios are fixtures and do not define alert thresholds. The simulator reports ONLINE when each run starts and OFFLINE when it ends. The physical Mega firmware still reports water level as unavailable. A simulated percent never implies a physical sensor has been installed.

```sql
SELECT r.message_id, r.observed_at, r.ph, r.tds_ppm, r.water_level_pct
FROM sensor_readings AS r JOIN devices AS d ON d.id = r.device_id
WHERE d.device_key = 'greenhouse-001' ORDER BY r.id DESC LIMIT 10;

SELECT device_key, online_state, status_session_id, status_received_at
FROM devices WHERE device_key = 'greenhouse-001';

SELECT a.actuator_key, e.state, e.observed_at
FROM actuator_events AS e JOIN actuators AS a ON a.id = e.actuator_id
ORDER BY e.id DESC LIMIT 10;
```

## Ingestion behavior

The backend validates the JSON version, topic and payload IDs, registered device, timestamp and measurement types before persistence. Unsupported fields such as EC are rejected. By default a reading more than five minutes away from server UTC is rejected. MQTT_TIMESTAMP_SKEW_MS configures that window. Missing values stay nullable. Device, message and actuator keys make repeated deliveries idempotent. Status updates use the session ID to ignore an old session's OFFLINE after a newer session was recorded.

The simulator sends and the backend subscribes at QoS 1. This development setup uses clean MQTT sessions. Database write errors are logged, and a broker acknowledgment alone does not prove the reading reached MySQL. Check the queries above for end-to-end verification. If no row arrives, check the topic ACL, backend logs, migration 005, device provisioning, and the simulator/server clocks.
