# Phase 13 deployment and demonstration preparation

Deploy the compiled Flutter web app and Express API on one HTTPS origin. Route HTTPS and Socket.IO through the reverse proxy to Express. Keep MySQL and the greenhouse MQTT broker on a private network reachable by the backend. The ESP32 also needs a reachable broker on that private network.

## Release checks

1. The temporary HTTP hardware routes have been removed. Verify the deployed ESP32 sketch and live telemetry through MQTT.
2. Back up MySQL and verify migrations 001 through 006 and greenhouse membership on the intended deployment database.
3. Build Flutter web with `flutter build web` from mobile. Include mobile/build/web in the deployed directory layout used by Express.
4. Set AUTH_ORIGIN to the exact public HTTPS origin and AUTH_SECURE_COOKIE=true. Use a deployment-specific AUTH_JWT_SECRET and runtime credentials. Enable the reverse proxy's WebSocket forwarding.
5. Test sign-in, session restoration, live dashboard refresh, history, and logout in Chrome and on a real iPhone in Safari. Verify that signed-out requests to protected APIs return HTTP 401.

## Graduation demonstration

1. Sign in and open Development Greenhouse. Show the physical gateway state and timestamp moving as readings arrive.
2. Open sensor history, selected plants and their target ranges, and actuator activity. Show the advisory assistant using the greenhouse context. Identify mock mode if it is enabled.
3. If bench conditions allow, demonstrate an owner or operator diagnostic ping and show the online state and fresh readings after reconnecting the gateway.

Deployment requires the target host and HTTPS hostname. The iPhone test requires access to an iPhone on a network that can reach that host.

The local JavaScript release build succeeded. Flutter's WebAssembly compatibility check reported an issue in socket_io_common 3.1.1. This release uses the generated JavaScript build.
