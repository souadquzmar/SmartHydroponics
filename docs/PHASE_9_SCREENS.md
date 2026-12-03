# Phase 9 greenhouse screens

Sign in at http://127.0.0.1:3000 and open **Development Greenhouse**. The dashboard shows gateway connectivity, last sample time, current readings, active alert summary, and selected plants. Stale readings stay visible with a stale label. Units distinguish TDS in ppm, temperatures in °C, water level and humidity in percent, light in raw ADC counts, and flow in L/min.

The browser joins the greenhouse Socket.IO room after authentication. Incoming updates refresh the REST data. The dashboard also refreshes every 30 seconds and has a manual refresh button. The development device is labeled as a simulator.

## Plant selection

1. On the dashboard, select **Manage plants**. Viewers see **View plants**.
2. Select or clear catalog plants, and expand **Growing requirements** to see available values.
3. Select **Save selection**. The shared-reservoir compatibility report states whether ranges overlap or remain unverified. TDS targets are shown as unavailable until a compatible source has been validated.
4. Return to the dashboard from the icon in the app bar. The dashboard reloads the saved selection.

## Local data

From the backend directory in PowerShell, publish a recent sample when needed:

```powershell
node src/simulate.js normal
```

The simulator sends a sample before going offline, so a recent reading can appear while the simulated device reports offline. Starting the simulator does not change hardware controls.

## Remaining screens

Phase 9 continues with sensor history, actuator activity, and alert screens, followed by the remaining account/settings views. The backend APIs for monitoring are already available. iPhone Safari verification needs a reachable development URL and the phone.

Verified: Flutter analysis, three tests, JavaScript web build, and an authenticated Chrome check at phone viewport size. A separate local simulated sample was verified in MySQL. The Socket.IO dependency reports a WASM dry-run warning, so the build uses the default JavaScript target.
