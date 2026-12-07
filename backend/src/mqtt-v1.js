const config = require("./config");
const { pool } = require("./db");

const topicPattern = /^hydroponics\/([a-z0-9][a-z0-9-]{0,79})\/(telemetry|status|events|actuators\/state)$/;
const tokenPattern = /^[A-Za-z0-9_-]{1,80}$/;
const states = ["ON", "OFF", "UNKNOWN"];
const metrics = {
  ph: [0, 14], tds: [0, 99999999], waterTemperature: [-55, 125],
  airTemperature: [-100, 150], humidity: [0, 100], lightIntensity: [0, 4294967295],
  flowLpm: [0, 999999], waterLevel: [0, 100]
};

const isObject = (value) => value && typeof value === "object" && !Array.isArray(value);
const token = (value) => typeof value === "string" && tokenPattern.test(value);
const optionalText = (value, limit) => value == null || (typeof value === "string" && value.length <= limit);

function timestamp(value, allowOld = false) {
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{3})?Z$/.test(value)) return null;
  const date = new Date(value);
  if (!Number.isFinite(+date) || date.toISOString() !== value.replace(/:(\d\d)Z$/, ":$1.000Z")) return null;
  const skew = config.mqtt.timestampSkewMs;
  const age = Date.now() - date.getTime();
  return age < -skew || (!allowOld && age > skew) ? null : date;
}

async function insertOnce(db, sql, values) {
  try {
    await db.execute(sql, values);
    return true;
  } catch (error) {
    if (error.code === "ER_DUP_ENTRY") return false;
    throw error;
  }
}

async function saveStatus(deviceId, data) {
  if (!token(data.sessionId) || !["ONLINE", "OFFLINE"].includes(data.state)) return false;
  if (data.timestamp != null && !timestamp(data.timestamp, true)) return false;
  await pool.execute(
    `UPDATE devices SET online_state = ?, status_session_id = ?, status_received_at = UTC_TIMESTAMP(3)
     WHERE id = CAST(? AS UNSIGNED) AND (? = 'ONLINE' OR status_session_id = ? OR status_session_id IS NULL)`,
    [data.state, data.sessionId, deviceId, data.state, data.sessionId]
  );
  return true;
}

async function saveActuators(deviceId, data, observed, onlyTransitions) {
  if (!isObject(data.actuators)) return false;
  const entries = Object.entries(data.actuators).sort(([a], [b]) => a.localeCompare(b));
  if (!entries.length || entries.length > 30 || entries.some(([key, value]) =>
    !/^[a-z][a-z0-9_-]{0,79}$/.test(key) || !isObject(value) || !states.includes(value.state) ||
    !optionalText(value.mode, 32) || !optionalText(value.reason, 255) || !optionalText(value.fault, 120))) return false;

  const db = await pool.getConnection();
  try {
    await db.beginTransaction();
    for (const [key, value] of entries) {
      await db.execute(
        `INSERT INTO actuators (device_id, actuator_key) VALUES (CAST(? AS UNSIGNED), ?)
         ON DUPLICATE KEY UPDATE id = id`, [deviceId, key]
      );
      const [[actuator]] = await db.execute(
        "SELECT CAST(id AS CHAR) AS id, state, observed_at AS observedAt FROM actuators WHERE device_id = CAST(? AS UNSIGNED) AND actuator_key = ? FOR UPDATE",
        [deviceId, key]
      );
      if (onlyTransitions && actuator.observedAt && observed < actuator.observedAt) continue;
      const unchanged = onlyTransitions && actuator.observedAt && actuator.state === value.state;
      const isNew = unchanged || await insertOnce(db,
        `INSERT INTO actuator_events (actuator_id, message_id, observed_at, state, mode, reason, fault)
         VALUES (CAST(? AS UNSIGNED), ?, ?, ?, ?, ?, ?)`,
        [actuator.id, data.messageId, observed, value.state, value.mode ?? null, value.reason ?? null, value.fault ?? null]
      );
      if (isNew) {
        await db.execute(
          `UPDATE actuators SET state = ?, mode = ?, fault = ?, observed_at = ?
           WHERE id = CAST(? AS UNSIGNED) AND (observed_at IS NULL OR observed_at <= ?)`,
          [value.state, value.mode ?? null, value.fault ?? null, observed, actuator.id, observed]
        );
      }
    }
    await db.commit();
  } catch (error) {
    await db.rollback();
    throw error;
  } finally {
    db.release();
  }
  return true;
}

async function ingestV1(topic, payload, publishUpdate, { legacy = false } = {}) {
  const match = topicPattern.exec(topic);
  if (!match || payload.length > 8192) return false;
  const [, key, kind] = match;
  let data;
  try { data = JSON.parse(payload.toString("utf8")); } catch (_error) { return false; }
  if (!isObject(data) || data.schemaVersion !== 1 || data.deviceId !== key) return false;
  const observed = kind === "status" ? null : timestamp(data.timestamp);
  if (kind !== "status" && (!token(data.messageId) || !observed)) return false;

  const [[device]] = await pool.execute(
    `SELECT CAST(id AS CHAR) AS id, CAST(system_id AS CHAR) AS systemId FROM devices
     WHERE device_key = ? AND BINARY device_key = ? AND is_active = TRUE AND system_id IS NOT NULL
     ${legacy ? "AND system_id = (SELECT id FROM hydroponic_systems WHERE system_key = ?)" : ""}`,
    [key, key, ...(legacy ? [config.auth.legacySystemKey] : [])]
  );
  if (!device) return false;
  if (kind === "status" || kind === "actuators/state") {
    const accepted = kind === "status" ? await saveStatus(device.id, data) : await saveActuators(device.id, data, observed, legacy);
    if (accepted) publishUpdate(device.systemId, kind);
    return accepted;
  }

  if (kind === "events") {
    if (!token(data.eventType) || !token(data.subject) || (data.details != null && !isObject(data.details))) return false;
    const saved = await insertOnce(pool,
      `INSERT INTO device_events (device_id, message_id, observed_at, event_type, subject, details)
       VALUES (CAST(? AS UNSIGNED), ?, ?, ?, ?, ?)`,
      [device.id, data.messageId, observed, data.eventType, data.subject, data.details ? JSON.stringify(data.details) : null]
    );
    if (saved) publishUpdate(device.systemId, kind);
    return true;
  }

  if (!isObject(data.sensors) || !Object.keys(data.sensors).length) return false;
  for (const [metric, value] of Object.entries(data.sensors)) {
    if (!Object.hasOwn(metrics, metric)) return false;
    const [min, max] = metrics[metric];
    if (value !== null && (!Number.isFinite(value) || value < min || value > max ||
        (metric === "lightIntensity" && !Number.isInteger(value)))) return false;
  }
  const saved = await insertOnce(pool,
    `INSERT INTO sensor_readings
       (device_id, message_id, observed_at, ph, tds_ppm, water_temp_c, air_temp_c, humidity_pct, light_adc, flow_lpm, water_level_pct)
     VALUES (CAST(? AS UNSIGNED), ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    [device.id, data.messageId, observed, ...Object.keys(metrics).map((keyName) => data.sensors[keyName] ?? null)]
  );
  if (saved) publishUpdate(device.systemId, kind);
  return true;
}

module.exports = { ingestV1 };
