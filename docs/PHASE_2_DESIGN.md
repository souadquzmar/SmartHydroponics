# Phase 2 design

## Current interfaces

The Mega runs local control and interlocks. UART uses 9600 baud, 8N1, common ground and 5 V/3.3 V level shifting. Mega D18/TX1 connects to ESP32 GPIO16/RX2, and ESP32 GPIO17/TX2 connects to Mega D19/RX1. The Mega emits newline-delimited DATA, INFO and ALERT frames. The ESP32 can forward PING with a 16-character lowercase hexadecimal request ID and relay the matching Mega PONG. See the [current bridge instructions](../backend/README.md).

The current MQTT subscriber handles CSV-style messages under greenhouse/# and a singleton status row. The current REST routes serve development telemetry, events, status, and a diagnostic ping. The new contracts below target the simulator first. Keep the legacy path available for local bench work and map it to an explicitly provisioned system before exposing its data through the new API.

The Mega reports TDS on a 500-scale approximation. Its EC helper estimates mS/cm as TDS divided by 500, and the UART frame contains TDS only. The greenhouse reports TDS in ppm. The simulator, MQTT payload, API, and dashboard use TDS for nutrient concentration. Plant compatibility and alerts use sourced TDS ranges on a compatible scale. A missing or incompatible reference yields an unknown result. The LDR value is a raw count. Flow uses L/min. The integrated firmware marks reservoir level unavailable. Confirm hardware calibration before using readings for alerts.

## Proposed MQTT v1 contract

Topic prefix is `hydroponics/{deviceId}/`. Device IDs are broker-provisioned, and the backend verifies that the topic and payload IDs match the active device record. All messages are JSON. The examples are simulator fixtures.

```json
{"schemaVersion":1,"deviceId":"greenhouse-001","messageId":"sample-001","timestamp":"2026-12-02T09:00:00Z","sensors":{"ph":6.1,"tds":750,"waterTemperature":22.5,"airTemperature":25.3,"humidity":65,"waterLevel":null,"lightIntensity":520,"flowLpm":0.65}}
```

| Suffix | Fields in addition to schemaVersion and deviceId | QoS target | Retained |
|---|---|---|---|
| telemetry | messageId, timestamp, sensors as above | 1 | No |
| actuators/state | messageId, timestamp, actuators, an object keyed by actuator ID with state and optional mode, reason and fault | 1 | No |
| status | state ONLINE or OFFLINE, sessionId, timestamp when reliably available | 1 | Yes |
| events | messageId, timestamp, eventType, subject, optional details | 1 | No |
| commands | requestId, action PING, expiresAt | 0 | No |
| ack | requestId, result PONG | 0 | No |

Numeric units are pH, ppm, °C, percent for humidity, raw ADC counts for light and L/min for flow. Reserve waterLevel for a documented measurement representation and send null until it is defined. Preserve null, missing, zero and invalid values as distinct cases at validation, and display unavailable data accordingly. Store the receive time separately. Validate UTC timestamps and a configurable skew window. Derive stale state from sample age and keep it distinct from MQTT online status. Store broker receive time for a Last Will without a trustworthy timestamp. On a reconnect the gateway publishes a retained ONLINE status with the new session ID. Apply a per-device topic ACL and grant separate credentials to the backend and simulator.

The simulator uses QoS 1 for persisted telemetry and events. The current PubSubClient firmware publishes telemetry at QoS 0. Evaluate a compatible QoS 1 publisher during hardware integration. On ingestion, validate, deduplicate using the device and message ID, commit data and any resulting alert change, then emit authorized Socket.IO updates. A persistent receipt key on each relevant ingestion table prevents replay from creating duplicate rows. The Mega handles all automatic actuator decisions locally.

## Proposed MySQL relationships

```mermaid
erDiagram
  USERS ||--o{ SYSTEM_USERS : belongs
  HYDROPONIC_SYSTEMS ||--o{ SYSTEM_USERS : grants
  HYDROPONIC_SYSTEMS ||--o{ DEVICES : contains
  DEVICES ||--o{ SENSOR_READINGS : reports
  DEVICES ||--o{ ACTUATORS : manages
  ACTUATORS ||--o{ ACTUATOR_EVENTS : changes
  HYDROPONIC_SYSTEMS ||--o{ ALERTS : generates
  USERS o|--o{ ALERTS : acknowledges
  HYDROPONIC_SYSTEMS ||--o{ GROWING_CYCLES : tracks
  GROWING_CYCLES ||--o{ GROWING_CYCLE_PLANTS : includes
  PLANTS ||--o{ GROWING_CYCLE_PLANTS : selected
  PLANTS ||--o{ PLANT_REQUIREMENTS : defines
  USERS ||--o{ CHAT_SESSIONS : starts
  HYDROPONIC_SYSTEMS ||--o{ CHAT_SESSIONS : scopes
  CHAT_SESSIONS ||--o{ CHAT_MESSAGES : contains
```

Use BIGINT UNSIGNED identifiers and foreign keys, VARCHAR for keys and classifications, DECIMAL for engineering measurements, TEXT for prose, and UTC DATETIME(3) timestamps. Configure the database session timezone as UTC. New tables and relationship changes are migration candidates.

| Table | Purpose, keys and indexes |
|---|---|
| users | Existing accounts. PK id, unique username, bcrypt hash field. |
| hydroponic_systems | Greenhouse and shared reservoir. PK id. Provision one greenhouse for the local installation and demo. |
| system_users | Access and role. Composite PK (system_id,user_id), both FKs, plus (user_id,system_id) for user listings. |
| devices | Existing inventory. PK id, FK system_id, unique public device_key, status fields for the gateway. |
| plants | Catalog metadata. PK id, unique slug. |
| plant_requirements | Sourced ranges per stage. PK id, FK plant_id, unique (plant_id,stage). Allow unknown thresholds and record source and validation status. |
| growing_cycles | Past and current selections. PK id, FK system_id. Use a nullable active marker unique per system to allow at most one active cycle. |
| growing_cycle_plants | Multi-plant selections. Composite PK (cycle_id,plant_id), both FKs. |
| sensor_readings | Observations grouped by sample. PK id, FK device_id, unique (device_id,message_id); index (device_id,observed_at,id). |
| actuators | Inventory and latest reported state. PK id, FK device_id, unique (device_id,actuator_key). |
| actuator_events | Reported transitions and faults. PK id, FK actuator_id, unique (actuator_id,message_id), index (actuator_id,observed_at,id). |
| alerts | Severity, description, suggested action, acknowledgment and resolution. PK id, FK system_id, optional FK acknowledged_by to users. Index (system_id,opened_at,id). A nullable active condition key unique within the system deduplicates open alerts. |
| chat_sessions | Advisory history scope. PK id, FKs user_id and system_id, index (user_id,system_id,created_at). |
| chat_messages | Advisory conversation messages. PK id, FK session_id, index (session_id,id). |

Reuse users and devices after comparing the live database with the working SQL. Preserve the existing telemetry, status, greenhouse events, alerts, nutrient profiles and ML tables. Any legacy backfill needs an explicit system/device mapping. Phase 3 will implement numbered migrations and development seed data, then verify foreign keys, duplicate rejection, UTC and history query plans in a development database. Plant seed thresholds require sources. Compatibility is the intersection of validated ranges for the selected plants and their stages. Missing ranges produce an unknown result.

## Proposed REST and Socket.IO

Paths are relative to /api. System endpoints require an authenticated member. Changes to plant selection or alert acknowledgment require an authorized write role. JWTs identify users, and the server checks system membership for every scoped request and Socket.IO room join. During initial provisioning a new account has no system access until a membership is granted. Browser session transport, cookie configuration, CSRF protections, and logout will be tested on Chrome and Safari in the authentication phase. Plan for a same-origin web/API deployment.

| Method and path | Request and expected result |
|---|---|
| POST /auth/register | username and password. 201 user. |
| POST /auth/login | username and password. 200 user and authenticated session. |
| GET /auth/me | 200 current user. |
| POST /auth/logout | 204 and clear the browser session. |
| GET /plants and GET /plants/:id | 200 catalog or profile. |
| GET /systems | 200 systems visible to the user. |
| GET /systems/:id/status | 200 connectivity and last valid sample. |
| GET or PUT /systems/:id/plants | GET returns current selections. PUT accepts plantIds and returns saved selections and compatibility warnings. |
| GET /systems/:id/sensors/latest | 200 latest sample with observation time, units and freshness. |
| GET /systems/:id/sensors/history | 200 range-filtered results for 1h, 24h, 7d or 30d. Use a cursor or aggregation for bounded responses. |
| GET /systems/:id/actuators | 200 reported actuator states and fault indicators. |
| GET /systems/:id/actuators/history | 200 recent reported transitions. |
| GET /systems/:id/alerts | 200 alerts visible to the user. |
| PATCH /alerts/:id/acknowledge | 200 acknowledged alert. Check membership through the alert's system. |
| POST /ai/chat | systemId, message and optional sessionId. 200 advisory reply with authorized context. |

Use 400 for malformed inputs, 401 for missing/invalid credentials, 403 for insufficient privileges on a visible system, 404 for missing or inaccessible scoped records, and 409 for duplicate registration. Example selection request body is `{"plantIds":[1,2]}`. An example successful body is `{"data":{"plantIds":[1,2],"compatibility":{"status":"unknown","warnings":["One or more requirements have not been validated."]}}}`. Postman checks will cover valid and invalid login, access across system boundaries, missing input, duplicate registration, and successful writes with the authorized role. Socket.IO events carry the authorized system ID and committed update. Reconnect clients fetch a new REST snapshot before relying on live events.

## Phase 2 review checklist

- Confirm the target is desktop Chrome and iPhone Safari.
- Confirmed one greenhouse and one shared reservoir for the local installation and demo.
- Confirmed TDS reporting only for nutrient concentration. Verify the remaining fitted sensors and device identity during hardware integration.
- Confirm how the ESP32 reaches the broker on the local network before the hardware integration phase.
- Review these contracts before authorizing Phase 3 migrations. Phase 2 changes documentation only.
