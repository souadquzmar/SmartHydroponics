const mqtt = require("mqtt");
const { randomBytes } = require("node:crypto");
const config = require("./config");
const { pool } = require("./db");
const { ingestV1 } = require("./mqtt-v1");

let client;
let connected = false;
let lastMessageAt = null;
let commandReady = false;
let pendingPing;

const COMMAND_TOPIC = "greenhouse/commands";
const REPLY_TOPIC = "greenhouse/commands/reply";

function finishPing(result) {
  if (!pendingPing) return;
  const { timer, resolve } = pendingPing;
  pendingPing = undefined;
  clearTimeout(timer);
  resolve(result);
}

function pingMega() {
  if (!client?.connected || !commandReady) return Promise.resolve({ status: "unavailable" });
  if (pendingPing) return Promise.resolve({ status: "busy" });

  const id = randomBytes(8).toString("hex");
  return new Promise((resolve) => {
    const timer = setTimeout(() => finishPing({ status: "timeout" }), 5000);
    pendingPing = { id, resolve, timer };
    client.publish(COMMAND_TOPIC, `PING,${id}`, { qos: 0, retain: false }, (error) => {
      if (error && pendingPing?.id === id) finishPing({ status: "unavailable" });
    });
  });
}

function markDisconnected() {
  connected = false;
  commandReady = false;
  finishPing({ status: "unavailable" });
}

function parseKeyValueMessage(raw) {
  const parts = raw.split(",");
  const type = (parts.shift() || "").trim();
  const values = {};

  for (const part of parts) {
    const separator = part.indexOf("=");
    if (separator < 1) continue;
    const key = part.slice(0, separator).trim();
    const value = part.slice(separator + 1).trim();
    values[key] = value;
  }
  return { type, values };
}

function numberOrNull(value) {
  if (value === undefined || value === null || value === "" || value === "UNKNOWN") return null;
  const number = Number(value);
  return Number.isFinite(number) ? number : null;
}

function boolOrNull(value) {
  if (value === undefined || value === null || value === "UNKNOWN") return null;
  if (value === "ON") return true;
  if (value === "OFF") return false;
  return null;
}

async function saveTelemetry(raw, values) {
  const sql = `
    INSERT INTO telemetry
    (ph, tds, water_temp, humidity, air_temp, heater_on, light_on,
     lighting, fan_on, pump_on, flow_lpm, ldr, led_pwm, water_level, raw_message)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
  `;
  const params = [
    numberOrNull(values.ph),
    numberOrNull(values.tds),
    numberOrNull(values.waterTemp),
    numberOrNull(values.humidity),
    numberOrNull(values.airTemp),
    boolOrNull(values.heater),
    boolOrNull(values.light),
    values.lighting || null,
    boolOrNull(values.fan),
    boolOrNull(values.pump),
    numberOrNull(values.flowLpm),
    numberOrNull(values.ldr),
    numberOrNull(values.ledPwm),
    values.water || null,
    raw
  ];
  await pool.execute(sql, params);
}

async function saveEvent(topic, raw, type, values) {
  const eventName = values.DOSER || values.event || values.name || null;
  await pool.execute(
    `INSERT INTO greenhouse_events (topic, message_type, event_name, raw_message)
     VALUES (?, ?, ?, ?)`,
    [topic, type, eventName, raw]
  );
}

async function saveAlert(topic, raw, values) {
  const alertName = values.DOSER || values.pump || values.water || values.fan || "ALERT";
  await pool.execute(
    `INSERT INTO greenhouse_alerts (topic, alert_name, raw_message) VALUES (?, ?, ?)`,
    [topic, alertName, raw]
  );
}

async function handleMessage(topic, payload, publishUpdate) {
  const raw = payload.toString("utf8").trim();
  if (!raw) return;
  lastMessageAt = new Date();

  if (topic.startsWith("hydroponics/")) {
    if (!await ingestV1(topic, payload, publishUpdate)) console.warn("[MQTT] Rejected invalid or unprovisioned v1 message");
    return;
  }

  if (topic === REPLY_TOPIC) {
    if (pendingPing && raw === `PONG,${pendingPing.id}`) {
      finishPing({ status: "ok", requestId: pendingPing.id });
    }
    return;
  }

  const { type, values } = parseKeyValueMessage(raw);

  if (topic === "greenhouse/system/status") {
    const status = raw.toUpperCase() === "ONLINE" ? "ONLINE" :
      raw.toUpperCase() === "OFFLINE" ? "OFFLINE" : raw.slice(0, 32);
    await pool.execute(
      `INSERT INTO system_status (id, esp32_status) VALUES (1, ?)
       ON DUPLICATE KEY UPDATE esp32_status = VALUES(esp32_status)`,
      [status]
    );
    return;
  }

  if (topic === "greenhouse/telemetry" && type === "DATA") {
    await saveTelemetry(raw, values);
    return;
  }

  if (topic === "greenhouse/events" && type === "INFO") {
    await saveEvent(topic, raw, type, values);
    return;
  }

  if (topic === "greenhouse/alerts" && type === "ALERT") {
    await saveAlert(topic, raw, values);
  }
}

function startMqtt(publishUpdate = () => {}) {
  client = mqtt.connect(config.mqtt.url, {
    username: config.mqtt.username,
    password: config.mqtt.password,
    clientId: `${config.mqtt.clientId}-${process.pid}`,
    clean: true,
    queueQoSZero: false,
    resubscribe: false,
    reconnectPeriod: 3000,
    connectTimeout: 10000
  });

  client.on("connect", () => {
    connected = true;
    console.log(`[MQTT] Connected to ${config.mqtt.url}`);
    client.subscribe(config.mqtt.topic, { qos: 0 }, (error) => {
      if (error) console.error("[MQTT] Subscribe failed:", error.message);
      else console.log(`[MQTT] Subscribed to ${config.mqtt.topic}`);
    });
    client.subscribe(REPLY_TOPIC, { qos: 0 }, (error, granted) => {
      commandReady = Boolean(!error && client.connected && granted?.[0]?.qos === 0);
      if (!commandReady) console.error("[MQTT] Command reply subscription failed");
    });
    const v1Topics = ["telemetry", "status", "events", "actuators/state"].map((suffix) => `hydroponics/+/${suffix}`);
    client.subscribe(v1Topics, { qos: 1 }, (error, granted) => {
      if (error || granted?.length !== v1Topics.length || granted.some(({ qos }) => qos !== 1)) {
        console.error("[MQTT] v1 QoS 1 subscription unavailable");
      }
    });
  });

  client.on("reconnect", () => {
    markDisconnected();
    console.log("[MQTT] Reconnecting...");
  });

  client.on("close", markDisconnected);
  client.on("offline", markDisconnected);
  client.on("error", (error) => console.error("[MQTT] Error:", error.message));

  client.handleMessage = ({ topic, payload }, done) => {
    handleMessage(topic, payload, publishUpdate).catch((error) => {
      console.error(`[MQTT] Failed to process ${topic}:`, error.code || error.message);
    }).finally(() => done());
  };

  return client;
}

function getMqttStatus() {
  return { connected, lastMessageAt };
}

function stopMqtt() {
  markDisconnected();
  if (client) client.end(true);
}

module.exports = { startMqtt, stopMqtt, getMqttStatus, pingMega };
