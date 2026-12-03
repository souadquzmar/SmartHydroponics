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

## Monitoring and account screens

- **Sensor history** charts a selected reading over the last hour, 24 hours, 7 days, or 30 days. Use **Load more samples** to fetch the next page. Missing measurements stay visible in the sample list and break lines in the chart.
- **Actuators** displays the last reported state and recent activity. Run `node src/simulate.js actuators` from the backend directory to generate a simulated pump transition.
- **Alerts** shows active alerts by default and offers an all-alerts view. Owners and operators can acknowledge alerts. An acknowledgment records review, while recovery changes the condition to resolved.
- **Account** shows your username and greenhouse access and lets you sign out. **Create account** is available from sign-in. A newly registered user needs a membership grant from the greenhouse administrator.
- **iPhone Safari** verification needs a reachable HTTPS development URL and the phone.

Verified: Flutter analysis, five tests, the JavaScript web build, and authenticated Chrome checks at phone viewport size. A local simulated sample and two simulated pump transitions were verified in MySQL. The Socket.IO dependency reports a WASM dry-run warning, so the build uses the default JavaScript target.
