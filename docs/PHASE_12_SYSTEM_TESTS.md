# Phase 12 system testing

Local verification on 7 December 2026.

| Check | Result |
|---|---|
| Physical telemetry persistence | MySQL returned 297 sensor readings attributed to esp32-gateway. The latest reading was 08:41:05 UTC. The user confirmed the connected hardware and local app worked. |
| Local web entry point | The temporary Express instance served the Flutter app at / with HTTP 200. |
| Signed-out access | /api/auth/me, /api/systems, and /api/telemetry/latest each returned HTTP 401. |
| Backend and database | All backend JavaScript syntax checks passed. The health endpoint reported the API and database OK. |
| Flutter regression suite | All six tests passed, covering session and registration flows, greenhouse and plant selection, monitoring, and assistant chat. |
| Live broker and gateway | The TCP check to the broker configured in .env failed. The API reported MQTT disconnected and MySQL recorded the gateway offline at the time of the check. |
| Temporary hardware-test endpoint | GET /api/hardware-test returned HTTP 500. The handler references undeclared testData. The route is unauthenticated. Confirm whether any deployed sketch uses this route before changing it for release. |

## Remaining checks

- With the broker reachable and the boards online, sign in as an existing greenhouse member in Chrome and verify new physical readings arrive and the dashboard refreshes.
- As an owner or operator, send POST /api/mega/ping from the signed-in browser and record the response.
- During a supervised bench session, disconnect only the ESP32 network path, verify the Mega continues local operation, then restore the connection and verify fresh readings resume. Sensor calibration and actuator behavior require observation at the hardware.
- Verify iPhone Safari against the same-origin HTTPS deployment in Phase 13.

## Follow-up verification

The temporary HTTP hardware routes were removed after checking that the repository's ESP32 sketch uses MQTT and the Flutter app has no references to those routes. A fresh backend returned HTTP 404 for both test paths, HTTP 200 for the app, and HTTP 401 for signed-out access to the session and telemetry endpoints.

The backend and ESP32 local configuration both still point to 172.23.154.155:1884. The PC was connected to Wi-Fi at 192.168.1.118, with no listener on TCP port 1884. A live retest requires restoring the original broker connection or configuring a reachable broker and updating both clients.

The hardware was disconnected for this follow-up. An isolated loopback Mosquitto instance and a test MQTT responder verified that the diagnostic accepts a matching PONG, reports a concurrent ping as busy, times out without a reply, and reports unavailable after disconnection. This exercised the backend and broker without publishing telemetry or testing physical UART.
