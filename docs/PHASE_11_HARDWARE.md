# Phase 11 physical hardware integration

The ESP32 continues to publish the existing greenhouse MQTT messages. The backend mirrors them into the monitored greenhouse under the physical device ID esp32-gateway. The simulator uses a separate device ID. Existing raw telemetry and events stay available. The legacy wire format has no sample timestamp or message ID, so the backend timestamps incoming readings on receipt. ESP32 PubSubClient telemetry still uses QoS 0.

The mapped channels are pH, TDS in ppm, water and air temperature, humidity, raw light counts, and flow in L/min. Reservoir level remains unavailable with the current Mega sketch. Heater, fan, circulation pump, and grow-light reports update current state and create history on transitions. Legacy hardware INFO and ALERT frames are retained as device events. Stop the simulator while comparing physical readings in the dashboard.

## Confirm the wiring before applying power

| Arduino Mega 2560 | ESP32 | Link |
|---|---|---|
| D18 / TX1 | GPIO16 / RX2 | Mega to ESP32 through a 5 V to 3.3 V UART level shifter |
| D19 / RX1 | GPIO17 / TX2 | ESP32 to Mega through the appropriate channel of the same level shifter |
| GND | GND | Common reference |

Both UARTs use 9600 baud, 8 data bits, no parity, and one stop bit. Confirm GPIO16 and GPIO17 are available on the specific ESP32 board. See the [Mega pinout](https://docs.arduino.cc/resources/pinouts/A000067-full-pinout.pdf) and [Espressif hardware guidelines](https://docs.espressif.com/projects/esp-hardware-design-guidelines/en/latest/esp32/).

## Prepare Wi-Fi and the broker

If needed, copy ESP32 config.local.example.h to config.local.h and edit the ignored local file. Select WIFI_ENTERPRISE=0 for a personal network or 1 for the existing WPA2 Enterprise PEAP path. Set MQTT_BROKER_HOST to the reachable broker address. The existing Windows development listener is loopback-only. Use a dedicated authenticated listener on a trusted LAN, or an existing reachable authenticated broker. Keep the frontend and its API on their current loopback setup during this bench test.

For a separate Mosquitto instance, choose a free port and set its listener to the appropriate LAN interface. Set allow_anonymous false, use a password file, and apply a topic ACL. Give the gateway write access to greenhouse/telemetry, greenhouse/events, greenhouse/alerts, greenhouse/system/status and greenhouse/commands/reply, and read access to greenhouse/commands. The backend needs matching read permissions, command write access and the existing simulator subscriptions. Set the backend MQTT_URL to the same broker and give the ESP32 its own credentials. Identity on the legacy topic is established by the broker ACL. [Mosquitto configuration reference](https://mosquitto.org/man/mosquitto-conf-5.html)

## Physical verification

1. Leave the actuator supply disconnected for the initial USB and UART checks. Connect the Mega and ESP32 by USB. From PowerShell run the installed Arduino CLI with `board list` to identify each port. Select the Arduino Mega 2560 board and the exact ESP32 variant in Arduino IDE. Compile and upload each sketch using its own port.
2. Open the Mega USB serial monitor at 9600 baud. Check sensor values against available references and compare reported actuator states with the hardware. Open the ESP32 USB monitor at 115200 baud and check its received Mega DATA messages before testing Wi-Fi.
3. Connect the ESP32 to the selected Wi-Fi and broker. Watch for retained ONLINE and then incoming samples. In the app, open **Development Greenhouse** and check the gateway state and age, pH, TDS, and actuator activity. Verify a matching esp32-gateway row in MySQL:

   ```sql
   SELECT d.device_key, d.online_state, r.observed_at, r.ph, r.tds_ppm
   FROM sensor_readings r JOIN devices d ON d.id = r.device_id
   WHERE d.device_key = 'esp32-gateway'
   ORDER BY r.id DESC LIMIT 5;
   ```

4. As an owner or operator, send POST /api/mega/ping from an authenticated client. HTTP 200 confirms the matching Mega UART reply. HTTP 504 means the backend received no matching reply within five seconds.
5. Interrupt only the ESP32 network path and verify the Mega's local readings, automation and safety interlocks continue independently. Check the retained offline state and stale readings after the expected detection intervals. Restore Wi-Fi and confirm fresh readings return.

Bench checks need the connected boards, powered sensors and actuators where applicable, and the reachable broker. Simulated data is suitable for validating software and does not establish physical calibration or actuator behavior.

## Verification performed

Arduino CLI compiled the Mega 2560 sketch with AVR core 1.8.8 and the generic ESP32 sketch with ESP32 core 3.3.12 and PubSubClient 2.8.0. Both Enterprise and personal Wi-Fi builds passed. A disposable stack accepted representative legacy ESP32 telemetry, status, and event messages, preserved raw history, and returned normalized physical-device TDS and actuator transitions through the dashboard API. Migration 006 is applied locally and the backend reports MySQL and MQTT connected. Arduino CLI and Windows did not identify USB-connected boards. Upload, physical sensor checks, actual UART traffic, ESP32 Wi-Fi, and offline local automation remain to be verified on hardware.
