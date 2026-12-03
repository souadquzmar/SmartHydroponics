const express = require("express");
const { pool } = require("./db");
const { endpoint, requireAuth, trustedOrigin } = require("./auth");

const router = express.Router();
const ranges = new Map([["1h", 3600], ["24h", 86400], ["7d", 604800], ["30d", 2592000]]);
const staleMs = Number(process.env.MONITOR_STALE_MS) > 0 ? Number(process.env.MONITOR_STALE_MS) : 120000;
const id = (value) => typeof value === "string" && /^[1-9]\d{0,19}$/.test(value) && BigInt(value) <= 18446744073709551615n;
const readingColumns = `CAST(r.id AS CHAR) AS id, d.device_key AS deviceId, r.observed_at AS observedAt,
  r.received_at AS receivedAt, r.ph, r.tds_ppm AS tdsPpm, r.water_temp_c AS waterTemperatureC,
  r.air_temp_c AS airTemperatureC, r.humidity_pct AS humidityPct, r.light_adc AS lightAdc,
  r.flow_lpm AS flowLpm, r.water_level_pct AS waterLevelPct`;
const alertColumns = `CAST(a.id AS CHAR) AS id, a.alert_type AS type, a.subject, a.severity,
  a.description, a.suggested_action AS suggestedAction, a.opened_at AS openedAt,
  a.resolved_at AS resolvedAt, a.acknowledged_at AS acknowledgedAt`;

async function systemRole(systemId, userId) {
  if (!id(systemId)) return null;
  const [[row]] = await pool.execute(
    "SELECT role FROM system_users WHERE system_id = CAST(? AS UNSIGNED) AND user_id = CAST(? AS UNSIGNED)",
    [systemId, userId]
  );
  return row?.role;
}

const systemAccess = endpoint(async (req, res, next) => {
  if (!await systemRole(req.params.id, req.auth.user.id)) return res.status(404).json({ error: "Greenhouse not found" });
  res.set("Cache-Control", "no-store");
  next();
});

function systemGet(path, handler) {
  router.get(`/systems/:id/${path}`, requireAuth, systemAccess, endpoint(handler));
}

systemGet("status", async (req, res) => {
  const [rows] = await pool.execute(
    `SELECT d.device_key AS deviceId, d.online_state AS state, d.status_received_at AS statusReceivedAt,
            (SELECT MAX(r.observed_at) FROM sensor_readings AS r WHERE r.device_id = d.id) AS lastSampleAt
     FROM devices AS d WHERE d.system_id = CAST(? AS UNSIGNED) AND d.is_active = TRUE ORDER BY d.id`,
    [req.params.id]
  );
  res.json({ data: rows.map((row) => ({
    ...row, stale: !row.lastSampleAt || Date.now() - new Date(row.lastSampleAt).getTime() >= staleMs
  })) });
});

systemGet("sensors/latest", async (req, res) => {
  const [[row]] = await pool.execute(
    `SELECT ${readingColumns} FROM sensor_readings AS r JOIN devices AS d ON d.id = r.device_id
     WHERE d.system_id = CAST(? AS UNSIGNED) AND d.is_active = TRUE ORDER BY r.observed_at DESC, r.id DESC LIMIT 1`,
    [req.params.id]
  );
  res.json({ data: row ? { ...row, stale: Date.now() - new Date(row.observedAt).getTime() >= staleMs } : null });
});

systemGet("sensors/history", async (req, res) => {
  const seconds = ranges.get(req.query.range ?? "24h");
  const limit = Number(req.query.limit ?? 100);
  const before = req.query.before;
  if (!seconds || !Number.isInteger(limit) || limit < 1 || limit > 500 || (before != null && !id(before))) {
    return res.status(400).json({ error: "Use range 1h, 24h, 7d or 30d, limit 1–500 and an optional reading ID cursor" });
  }
  const [rows] = await pool.execute(
    `SELECT ${readingColumns} FROM sensor_readings AS r JOIN devices AS d ON d.id = r.device_id
     WHERE d.system_id = CAST(? AS UNSIGNED) AND d.is_active = TRUE
       AND r.observed_at >= DATE_SUB(UTC_TIMESTAMP(3), INTERVAL ? SECOND)
       ${before ? "AND r.id < CAST(? AS UNSIGNED)" : ""}
     ORDER BY r.id DESC LIMIT ?`,
    [req.params.id, seconds, ...(before ? [before] : []), limit + 1]
  );
  const data = rows.slice(0, limit);
  res.json({ data, nextCursor: rows.length > limit ? data.at(-1).id : null });
});

systemGet("actuators", async (req, res) => {
  const [rows] = await pool.execute(
    `SELECT d.device_key AS deviceId, a.actuator_key AS actuatorKey, a.state, a.mode, a.fault, a.observed_at AS observedAt,
       (SELECT MAX(e.observed_at) FROM actuator_events AS e WHERE e.actuator_id = a.id AND e.state = 'ON') AS lastActivationAt,
       (SELECT e.reason FROM actuator_events AS e WHERE e.actuator_id = a.id AND e.state = 'ON'
         ORDER BY e.observed_at DESC, e.id DESC LIMIT 1) AS lastActivationReason
     FROM actuators AS a JOIN devices AS d ON d.id = a.device_id
     WHERE d.system_id = CAST(? AS UNSIGNED) AND d.is_active = TRUE ORDER BY a.actuator_key`, [req.params.id]
  );
  res.json({ data: rows });
});

systemGet("actuators/history", async (req, res) => {
  const [rows] = await pool.execute(
    `SELECT CAST(e.id AS CHAR) AS id, d.device_key AS deviceId, a.actuator_key AS actuatorKey,
            e.state, e.mode, e.reason, e.fault, e.observed_at AS observedAt
     FROM actuator_events AS e JOIN actuators AS a ON a.id = e.actuator_id JOIN devices AS d ON d.id = a.device_id
     WHERE d.system_id = CAST(? AS UNSIGNED) AND d.is_active = TRUE
     ORDER BY e.observed_at DESC, e.id DESC LIMIT 100`, [req.params.id]
  );
  res.json({ data: rows });
});

systemGet("alerts", async (req, res) => {
  const [rows] = await pool.execute(
    `SELECT ${alertColumns} FROM alerts AS a WHERE system_id = CAST(? AS UNSIGNED) ORDER BY opened_at DESC, a.id DESC LIMIT 100`,
    [req.params.id]
  );
  res.json({ data: rows });
});

router.patch("/alerts/:id/acknowledge", trustedOrigin, requireAuth, endpoint(async (req, res) => {
  if (!id(req.params.id)) return res.status(404).json({ error: "Alert not found" });
  const [[alert]] = await pool.execute(
    "SELECT CAST(system_id AS CHAR) AS systemId FROM alerts WHERE id = CAST(? AS UNSIGNED)", [req.params.id]
  );
  const role = alert && await systemRole(alert.systemId, req.auth.user.id);
  if (!role) return res.status(404).json({ error: "Alert not found" });
  if (role === "VIEWER") return res.status(403).json({ error: "Insufficient access" });
  const [result] = await pool.execute(
    `UPDATE alerts AS a JOIN system_users AS su ON su.system_id = a.system_id
     SET a.acknowledged_at = UTC_TIMESTAMP(3), a.acknowledged_by = su.user_id
     WHERE a.id = CAST(? AS UNSIGNED) AND su.user_id = CAST(? AS UNSIGNED)
       AND su.role IN ('OWNER','OPERATOR') AND a.acknowledged_at IS NULL`,
    [req.params.id, req.auth.user.id]
  );
  const [[updated]] = await pool.execute(
    `SELECT ${alertColumns} FROM alerts AS a JOIN system_users AS su ON su.system_id = a.system_id
     WHERE a.id = CAST(? AS UNSIGNED) AND su.user_id = CAST(? AS UNSIGNED)`, [req.params.id, req.auth.user.id]
  );
  if (!updated) return res.status(404).json({ error: "Alert not found" });
  if (result.affectedRows) req.app.locals.publishUpdate(alert.systemId, "alerts");
  res.set("Cache-Control", "no-store").json({ data: updated });
}));

module.exports = { monitoringRoutes: router, systemRole, staleMs };
