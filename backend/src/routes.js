const express = require("express");
const { pool, checkDatabase } = require("./db");
const { getMqttStatus, pingMega } = require("./mqtt");
const { authRoutes, requireAuth, requireGreenhouse, trustedOrigin, listSystems } = require("./auth");
const plantRoutes = require("./plants");
const { monitoringRoutes } = require("./monitoring");
const assistantRoutes = require("./assistant");

const router = express.Router();

router.use("/auth", authRoutes);
router.get("/systems", requireAuth, listSystems);
router.use(plantRoutes);
router.use(monitoringRoutes);
router.use(assistantRoutes);

router.post("/mega/ping", trustedOrigin, requireGreenhouse(["OWNER", "OPERATOR"]), async (_req, res, next) => {
  try {
    const result = await pingMega();
    const statusCodes = { ok: 200, busy: 429, unavailable: 503, timeout: 504 };
    res.status(statusCodes[result.status]).json(result);
  } catch (error) { next(error); }
});

function getLimit(value) {
  const parsed = Number.parseInt(value || "100", 10);
  if (!Number.isFinite(parsed)) return 100;
  return Math.min(Math.max(parsed, 1), 500);
}

router.get("/health", async (_req, res) => {
  let database = "ok";
  try {
    await checkDatabase();
  } catch (_error) {
    database = "error";
  }
  const mqtt = getMqttStatus();
  res.status(database === "ok" ? 200 : 503).json({
    api: "ok",
    database,
    mqtt: mqtt.connected ? "connected" : "disconnected",
    lastMqttMessageAt: mqtt.lastMessageAt
  });
});


const greenhouseMember = requireGreenhouse();

router.get("/telemetry/latest", greenhouseMember, async (_req, res, next) => {
  try {
    const [rows] = await pool.query("SELECT * FROM telemetry ORDER BY received_at DESC, id DESC LIMIT 1");
    res.json({ data: rows[0] || null });
  } catch (error) { next(error); }
});

router.get("/telemetry/history", greenhouseMember, async (req, res, next) => {
  try {
    const limit = getLimit(req.query.limit);
    const [rows] = await pool.query(
      "SELECT * FROM telemetry ORDER BY received_at DESC, id DESC LIMIT ?",
      [limit]
    );
    res.json({ count: rows.length, data: rows });
  } catch (error) { next(error); }
});

router.get("/events", greenhouseMember, async (req, res, next) => {
  try {
    const limit = getLimit(req.query.limit);
    const [rows] = await pool.query(
      "SELECT * FROM greenhouse_events ORDER BY received_at DESC, id DESC LIMIT ?",
      [limit]
    );
    res.json({ count: rows.length, data: rows });
  } catch (error) { next(error); }
});

router.get("/alerts", greenhouseMember, async (req, res, next) => {
  try {
    const limit = getLimit(req.query.limit);
    const [rows] = await pool.query(
      "SELECT * FROM greenhouse_alerts ORDER BY received_at DESC, id DESC LIMIT ?",
      [limit]
    );
    res.json({ count: rows.length, data: rows });
  } catch (error) { next(error); }
});

router.get("/system/status", greenhouseMember, async (_req, res, next) => {
  try {
    const [rows] = await pool.query("SELECT esp32_status, updated_at FROM system_status WHERE id = 1");
    res.json({ data: rows[0] || { esp32_status: "UNKNOWN", updated_at: null }, mqtt: getMqttStatus() });
  } catch (error) { next(error); }
});

module.exports = router;
