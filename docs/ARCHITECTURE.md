# Smart Hydroponic Greenhouse architecture

## Current system

```mermaid
flowchart LR
  S[Sensors] --> M[Arduino Mega 2560]
  M --> A[Local actuator control and interlocks]
  M <-->|UART 9600 8N1| E[ESP32]
  E <-->|MQTT greenhouse topics| B[Mosquitto]
  B <--> N[Node.js and Express]
  N <--> D[(MySQL)]
```

The Mega sends newline-delimited DATA, INFO, and ALERT frames over Serial1. The ESP32 uses Serial2 on GPIO16 RX and GPIO17 TX. The MQTT gateway publishes telemetry, alerts, events, and retained connectivity status. A diagnostic PING/PONG path is present in the working tree. The physical round trip has not been verified. See [existing hardware notes](../architecture.md) and the [backend README](../backend/README.md).

## Proposed application

```mermaid
flowchart LR
  H[Mega and ESP32] --> B[Mosquitto]
  S[Node.js simulator] --> B
  B --> V[Validate and deduplicate by device]
  V --> M[(MySQL)]
  V --> L[Evaluate alerts]
  L --> M
  M <--> A[Express with JWT and system access checks]
  V --> R[Socket.IO authorized system rooms]
  L --> R
  A <-->|REST| F[Flutter web app]
  R -->|Live updates| F
  A <-->|Authorized advisory context| I[Mock or external AI service]
```

The Mega owns local control and protection. The ESP32 owns Wi-Fi and device communication. The backend owns persistence, user and device identity, authorization, alerts, and advisory context. The initial frontend targets desktop Chrome and iPhone Safari. Flutter handles sign-in, dashboard, history, plant selection, and alerts. Actuator monitoring begins read-only.

Phase 2 will define device-scoped MQTT JSON, authorization, API contracts, and the database design against the existing schema. Confirm which sensors are physically installed, the TDS conversion factor and EC units, the water-level representation, how light readings are calibrated, and the ESP32 network and broker location. The current firmware has a water-level unavailable state and emits TDS without a separate EC field in the telemetry frame.

## Roadmap

1. Verify the Windows development environment.
2. Design the architecture, UART/MQTT contracts, database, and REST API.
3. Validate the backend foundation and add migrations and seed data.
4. Implement authentication and per-system authorization.
5. Implement sourced plant profiles, selections, and reservoir compatibility.
6. Validate MQTT ingestion using normal and fault scenarios from a simulator.
7. Add live updates, history, actuator monitoring, and alerts.
8. Bootstrap Flutter, navigation, API access, and secure token storage.
9. Build and test the Flutter screens incrementally.
10. Add advisory AI chat with a mock first and configurable provider later.
11. Integrate the hardware and verify offline operation.
12. Execute system tests and document actual outcomes.
13. Prepare web deployment, documentation, and the graduation demonstration.
