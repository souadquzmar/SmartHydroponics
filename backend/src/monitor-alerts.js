const { pool } = require("./db");
const { staleMs } = require("./monitoring");

const setting = (name, fallback) => {
  const raw = process.env[name];
  return raw?.trim() && Number.isFinite(Number(raw)) ? Number(raw) : fallback;
};
const period = Math.max(250, setting("ALERT_SCAN_MS", 5000));
const delay = Math.max(0, setting("ALERT_PERSIST_MS", 15000));
const optionalLimits = [
  ["low_water", "water_level_pct", setting("ALERT_WATER_MIN_PCT", null), null, 2],
  ["hot_water", "water_temp_c", null, setting("ALERT_WATER_MAX_C", null), 0.5],
  ["hot_air", "air_temp_c", null, setting("ALERT_AIR_MAX_C", null), 0.5],
  ["low_flow", "flow_lpm", setting("ALERT_FLOW_MIN_LPM", null), null, 0.05]
];

function outside(reading, min, max, margin, open) {
  if (reading == null || (min == null && max == null)) return null;
  const hysteresis = min != null && max != null ? Math.min(margin, (max - min) / 2) : margin;
  return (min != null && reading < min + (open ? hysteresis : 0)) ||
    (max != null && reading > max - (open ? hysteresis : 0));
}

function startAlerts(publishUpdate) {
  const pending = new Map();
  let running = false;

  async function evaluate() {
    const now = Date.now();
    const [[devices], [existing], [plantRanges], [faults]] = await Promise.all([
      pool.query(`SELECT CAST(d.id AS CHAR) AS id, CAST(d.system_id AS CHAR) AS systemId,
        d.device_key, d.online_state, d.created_at, r.observed_at, r.ph, r.tds_ppm,
        r.water_level_pct, r.water_temp_c, r.air_temp_c, r.flow_lpm
        FROM devices AS d LEFT JOIN sensor_readings AS r ON r.id =
          (SELECT id FROM sensor_readings WHERE device_id = d.id ORDER BY observed_at DESC, id DESC LIMIT 1)
        WHERE d.system_id IS NOT NULL AND d.is_active = TRUE AND d.device_type = 'ESP32'`),
      pool.query("SELECT CAST(system_id AS CHAR) AS systemId, condition_key FROM alerts WHERE resolved_at IS NULL"),
      pool.query(`SELECT CAST(c.system_id AS CHAR) AS systemId, COUNT(*) AS selected,
        COUNT(CASE WHEN r.ph_min <= r.ph_max THEN 1 END) AS phCount, MAX(r.ph_min) AS phMin, MIN(r.ph_max) AS phMax,
        COUNT(CASE WHEN r.tds_scale = 500 AND r.tds_min_ppm <= r.tds_max_ppm THEN 1 END) AS tdsCount,
        MAX(CASE WHEN r.tds_scale = 500 THEN r.tds_min_ppm END) AS tdsMin,
        MIN(CASE WHEN r.tds_scale = 500 THEN r.tds_max_ppm END) AS tdsMax
        FROM growing_cycles AS c JOIN growing_cycle_plants AS p ON p.cycle_id = c.id
        LEFT JOIN plant_requirements AS r ON r.plant_id = p.plant_id AND r.stage = 'general'
          AND r.validated_at IS NOT NULL AND r.source_url IS NOT NULL
        WHERE c.active_marker = 1 GROUP BY c.system_id`),
      pool.query(`SELECT CAST(device_id AS CHAR) AS deviceId, MAX(fault IS NOT NULL AND fault <> '') AS fault
        FROM actuators GROUP BY device_id`)
    ]);
    const open = new Set(existing.map((row) => `${row.systemId}:${row.condition_key}`));
    const targets = new Map(plantRanges.map((row) => [row.systemId, row]));
    const hasFault = new Map(faults.map((row) => [row.deviceId, Boolean(row.fault)]));
    const seen = new Set();

    for (const device of devices) {
      const key = (name) => `${device.systemId}:monitor:${device.id}:${name}`;
      const stale = now - new Date(device.observed_at || device.created_at).getTime() >= staleMs;
      const range = targets.get(device.systemId);
      const fresh = device.observed_at && !stale;
      const validPh = range && range.phCount === range.selected && range.phMin <= range.phMax;
      const validTds = range && range.tdsCount === range.selected && range.tdsMin <= range.tdsMax;
      const conditions = [
        ["device_offline", device.online_state === "UNKNOWN" ? null : device.online_state === "OFFLINE",
          "The gateway reported offline.", "Check gateway power and MQTT connectivity."],
        ["stale_readings", stale, "No recent sensor sample is available.", "Check MQTT traffic and the device clock."],
        ["sensor_unavailable", fresh ? device.ph == null || device.tds_ppm == null : null,
          "The latest sample lacks pH or TDS.", "Check sensor connections and calibration."],
        ["actuator_fault", hasFault.get(device.id) ?? null, "An actuator reported a fault.", "Inspect the reported actuator fault."],
        ["ph_out_of_range", fresh && validPh ? outside(device.ph, range.phMin, range.phMax, 0.1, open.has(key("ph_out_of_range"))) : null,
          "Sample pH is outside the selected plant range.", "Verify the pH sensor and inspect the reservoir."],
        ["tds_out_of_range", fresh && validTds ? outside(device.tds_ppm, range.tdsMin, range.tdsMax, 20, open.has(key("tds_out_of_range"))) : null,
          "Sample TDS is outside the selected plant range.", "Verify the TDS sensor and inspect the reservoir."],
        ...optionalLimits.map(([name, column, min, max, margin]) => [
          name, fresh ? outside(device[column], min, max, margin, open.has(key(name))) : null,
          "The latest sample crossed a configured operating limit.", "Inspect the sensor and greenhouse conditions."
        ])
      ];
      for (const [name, active, description, action] of conditions) {
        const fullKey = key(name);
        const conditionKey = `monitor:${device.id}:${name}`;
        seen.add(fullKey);
        if (active && !open.has(fullKey)) {
          if (!pending.has(fullKey)) pending.set(fullKey, now);
          if (now - pending.get(fullKey) < delay) continue;
          const [result] = await pool.execute(
            `INSERT INTO alerts (system_id, condition_key, alert_type, subject, severity, description, suggested_action)
             VALUES (CAST(? AS UNSIGNED), ?, ?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE id = id`,
            [device.systemId, conditionKey, name, device.device_key,
              name === "actuator_fault" || name === "low_water" ? "CRITICAL" : "WARNING", description, action]
          );
          if (result.insertId) publishUpdate(device.systemId, "alerts");
          pending.delete(fullKey);
        } else {
          pending.delete(fullKey);
          if (active === false && open.has(fullKey)) {
            const [result] = await pool.execute(
              "UPDATE alerts SET resolved_at = UTC_TIMESTAMP(3) WHERE system_id = CAST(? AS UNSIGNED) AND active_condition = ?",
              [device.systemId, conditionKey]
            );
            if (result.affectedRows) publishUpdate(device.systemId, "alerts");
          }
        }
      }
    }
    for (const key of pending.keys()) if (!seen.has(key)) pending.delete(key);
  }

  async function tick() {
    if (running) return;
    running = true;
    try { await evaluate(); }
    catch (error) { console.error("[ALERTS] Scan failed:", error.code || error.message); }
    finally { running = false; }
  }
  const timer = setInterval(tick, period);
  void tick();
  return () => clearInterval(timer);
}

module.exports = { startAlerts };
