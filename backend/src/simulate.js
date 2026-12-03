require("dotenv").config();
const mqtt = require("mqtt");
const { once } = require("node:events");
const { randomUUID } = require("node:crypto");

const scenarios = [
  "normal", "abnormal-ph", "abnormal-tds", "low-water", "hot", "invalid",
  "missing", "disconnect", "actuators", "duplicate"
];
const scenario = process.argv[2] || "normal";
const deviceId = process.env.SIM_DEVICE_ID || "greenhouse-001";
const topic = `hydroponics/${deviceId}`;
const sessionId = randomUUID();
const base = { schemaVersion: 1, deviceId };
const status = (state) => ({ ...base, state, sessionId });
const frame = () => ({ ...base, messageId: randomUUID(), timestamp: new Date().toISOString() });

async function run() {
  if (!scenarios.includes(scenario)) throw Error(`Choose a scenario: ${scenarios.join(", ")}`);
  if (!/^[a-z0-9][a-z0-9-]{0,79}$/.test(deviceId)) throw Error("Invalid SIM_DEVICE_ID");
  const publisher = mqtt.connect(process.env.MQTT_URL || "mqtt://127.0.0.1:1883", {
    username: process.env.SIM_MQTT_USERNAME || process.env.MQTT_USERNAME,
    password: process.env.SIM_MQTT_PASSWORD || process.env.MQTT_PASSWORD,
    clientId: `simulator-${deviceId}`,
    connectTimeout: 5000,
    reconnectPeriod: 0,
    will: { topic: `${topic}/status`, payload: JSON.stringify(status("OFFLINE")), qos: 1, retain: true }
  });
  publisher.on("error", (error) => console.error("[SIM]", error.message));
  const publish = (suffix, data, retain = false) =>
    publisher.publishAsync(`${topic}/${suffix}`, JSON.stringify(data), { qos: 1, retain });

  try {
    await once(publisher, "connect");
    await publish("status", { ...status("ONLINE"), timestamp: new Date().toISOString() }, true);
    if (scenario === "disconnect") {
      const closed = once(publisher, "close");
      publisher.stream.destroy();
      await closed;
      console.log("[SIM] Simulated network loss. Mosquitto sends the retained Last Will.");
      return;
    }

    const sensors = {
      ph: 6.1, tds: 750, waterTemperature: 22.5, airTemperature: 25.3,
      humidity: 65, waterLevel: 78, lightIntensity: 520, flowLpm: 0.65
    };
    if (scenario === "abnormal-ph") sensors.ph = 8.2;
    if (scenario === "abnormal-tds") sensors.tds = 1300;
    if (scenario === "low-water") sensors.waterLevel = 12;
    if (scenario === "hot") Object.assign(sensors, { waterTemperature: 32, airTemperature: 39 });
    if (scenario === "invalid") sensors.ph = "bad";
    if (scenario === "missing") {
      delete sensors.ph;
      sensors.tds = null;
    }

    const reading = { ...frame(), sensors };
    await publish("telemetry", reading);
    if (scenario === "duplicate") await publish("telemetry", reading);
    if (scenario === "actuators") {
      for (const state of ["ON", "OFF"]) {
        await publish("actuators/state", {
          ...frame(), actuators: { circulation_pump: { state, mode: "AUTO", reason: "Simulated transition" } }
        });
      }
      await publish("events", { ...frame(), eventType: "simulated_transition", subject: "circulation_pump" });
    }
    await publish("status", { ...status("OFFLINE"), timestamp: new Date().toISOString() }, true);
    console.log(`[SIM] Sent ${scenario} on ${topic} (reading ${reading.messageId})`);
  } finally {
    await publisher.endAsync(!publisher.connected);
  }
}

run().catch((error) => {
  console.error("[SIM] Failed:", error.message);
  process.exitCode = 1;
});
