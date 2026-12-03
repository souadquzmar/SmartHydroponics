const express = require("express");
const { pool } = require("./db");
const { endpoint, requireAuth, trustedOrigin } = require("./auth");

const router = express.Router();
const catalogColumns = "CAST(id AS CHAR) AS id, slug, name, scientific_name AS scientificName, description, image_url AS imageUrl";
const metrics = [
  ["ph", "ph_min", "ph_max"],
  ["tdsPpm", "tds_min_ppm", "tds_max_ppm"],
  ["waterTemperatureC", "water_temp_min_c", "water_temp_max_c"],
  ["airTemperatureC", "air_temp_min_c", "air_temp_max_c"],
  ["humidityPct", "humidity_min_pct", "humidity_max_pct"],
  ["lightingHours", "light_min_hours", "light_max_hours"]
];

function validId(id) {
  return (typeof id === "string" && /^[1-9]\d{0,19}$/.test(id) && BigInt(id) <= 18446744073709551615n) ||
    (typeof id === "number" && Number.isSafeInteger(id) && id > 0);
}

function interval(row, min, max) {
  return row?.[min] == null || row?.[max] == null ? null : { min: row[min], max: row[max] };
}

async function requirements(db, ids, generalOnly = false) {
  if (!ids.length) return [];
  const [rows] = await db.execute(
    `SELECT CAST(plant_id AS CHAR) AS plantId, stage, ph_min, ph_max, tds_min_ppm, tds_max_ppm,
            tds_scale, water_temp_min_c, water_temp_max_c, air_temp_min_c, air_temp_max_c,
            humidity_min_pct, humidity_max_pct, light_min_hours, light_max_hours,
            growth_min_days, growth_max_days, source_url, validated_at
     FROM plant_requirements WHERE plant_id IN (${ids.map(() => "CAST(? AS UNSIGNED)").join(",")})
     ${generalOnly ? "AND stage = 'general'" : ""} ORDER BY stage`, ids
  );
  return rows;
}

async function compatibility(db, ids) {
  if (!ids.length) return { status: "unknown", ranges: {}, warnings: [] };
  const rows = new Map((await requirements(db, ids, true)).map((row) => [row.plantId, row]));
  const ranges = {};
  const warnings = [];
  let hasConflict = false;
  let hasUnknown = false;
  for (const [name, minField, maxField] of metrics) {
    const known = ids.map((id) => {
      const row = rows.get(id);
      if (!row?.validated_at || !row.source_url || (name === "tdsPpm" && row.tds_scale !== 500)) return null;
      const range = interval(row, minField, maxField);
      return range && range.min <= range.max ? range : null;
    }).filter(Boolean);
    const min = Math.max(...known.map((range) => range.min));
    const max = Math.min(...known.map((range) => range.max));
    if (known.length && min > max) {
      hasConflict = true;
      warnings.push({ metric: name, kind: "no_overlap" });
    } else if (known.length < ids.length) {
      hasUnknown = true;
      warnings.push({ metric: name, kind: "missing_validated_ranges" });
    } else {
      ranges[name] = { min, max };
    }
  }
  return { status: hasConflict ? "incompatible" : hasUnknown ? "unknown" : "compatible", ranges, warnings };
}

async function access(db, systemId, userId, lock = false) {
  const [rows] = await db.execute(
    `SELECT su.role FROM hydroponic_systems AS s
     JOIN system_users AS su ON su.system_id = s.id
     WHERE s.id = CAST(? AS UNSIGNED) AND su.user_id = CAST(? AS UNSIGNED)${lock ? " FOR UPDATE" : ""}`,
    [systemId, userId]
  );
  return rows[0]?.role;
}

router.use("/plants", requireAuth);
router.get("/plants", endpoint(async (_req, res) => {
  const [rows] = await pool.query(`SELECT ${catalogColumns} FROM plants ORDER BY name, id`);
  res.json({ data: rows });
}));

router.get("/plants/:id", endpoint(async (req, res) => {
  if (!validId(req.params.id)) return res.status(400).json({ error: "Invalid plant ID" });
  const id = req.params.id;
  const [rows] = await pool.execute(`SELECT ${catalogColumns} FROM plants WHERE id = CAST(? AS UNSIGNED)`, [id]);
  if (!rows.length) return res.status(404).json({ error: "Plant not found" });
  const stages = (await requirements(pool, [id])).map((row) => ({
    stage: row.stage,
    ranges: Object.fromEntries(metrics.map(([name, min, max]) => [name, interval(row, min, max)])),
    tdsScale: row.tds_scale,
    growthDays: interval(row, "growth_min_days", "growth_max_days"),
    sourceUrl: row.source_url,
    validatedAt: row.validated_at
  }));
  res.json({ data: { ...rows[0], requirements: stages } });
}));

const path = "/systems/:id/plants";
router.get(path, requireAuth, endpoint(async (req, res) => {
  const id = req.params.id;
  if (!validId(id)) return res.status(400).json({ error: "Invalid greenhouse ID" });
  if (!await access(pool, id, req.auth.user.id)) return res.status(404).json({ error: "Greenhouse not found" });
  const [rows] = await pool.execute(
    `SELECT CAST(p.plant_id AS CHAR) AS id
     FROM growing_cycles AS c JOIN growing_cycle_plants AS p ON p.cycle_id = c.id
     WHERE c.system_id = CAST(? AS UNSIGNED) AND c.active_marker = 1 ORDER BY p.plant_id`, [id]
  );
  const plantIds = rows.map((row) => row.id);
  res.set("Cache-Control", "no-store").json({ data: { plantIds, compatibility: await compatibility(pool, plantIds) } });
}));

router.put(path, trustedOrigin, requireAuth, endpoint(async (req, res) => {
  const id = req.params.id;
  const input = req.body?.plantIds;
  if (!validId(id)) return res.status(400).json({ error: "Invalid greenhouse ID" });
  if (!Array.isArray(input) || input.length > 50 || !input.every(validId)) {
    return res.status(400).json({ error: "Provide up to 50 valid plant IDs" });
  }
  const plantIds = input.map(String);
  if (new Set(plantIds).size !== plantIds.length) return res.status(400).json({ error: "Plant IDs must be unique" });

  const db = await pool.getConnection();
  try {
    await db.beginTransaction();
    const role = await access(db, id, req.auth.user.id, true);
    if (!role) return res.status(404).json({ error: "Greenhouse not found" });
    if (!["OWNER", "OPERATOR"].includes(role)) return res.status(403).json({ error: "Insufficient access" });
    if (plantIds.length) {
      const [plants] = await db.execute(
        `SELECT id FROM plants WHERE id IN (${plantIds.map(() => "CAST(? AS UNSIGNED)").join(",")}) FOR SHARE`,
        plantIds
      );
      if (plants.length !== plantIds.length) return res.status(400).json({ error: "One or more plants do not exist" });
    }
    const [cycles] = await db.execute(
      "SELECT CAST(id AS CHAR) AS id FROM growing_cycles WHERE system_id = CAST(? AS UNSIGNED) AND active_marker = 1 FOR UPDATE", [id]
    );
    let cycleId = cycles[0]?.id;
    if (!cycleId && plantIds.length) {
      await db.execute("INSERT INTO growing_cycles (system_id) VALUES (CAST(? AS UNSIGNED))", [id]);
      const [[cycle]] = await db.query("SELECT CAST(LAST_INSERT_ID() AS CHAR) AS id");
      cycleId = cycle.id;
    }
    if (cycleId) {
      await db.execute("DELETE FROM growing_cycle_plants WHERE cycle_id = CAST(? AS UNSIGNED)", [cycleId]);
      if (plantIds.length) {
        await db.execute(
          `INSERT INTO growing_cycle_plants (cycle_id, plant_id) VALUES
           ${plantIds.map(() => "(CAST(? AS UNSIGNED), CAST(? AS UNSIGNED))").join(",")}`,
          plantIds.flatMap((plantId) => [cycleId, plantId])
        );
      }
    }
    const report = await compatibility(db, plantIds);
    await db.commit();
    res.set("Cache-Control", "no-store").json({ data: { plantIds, compatibility: report } });
  } finally {
    // A rollback after commit is a no-op. Early error responses release any row locks here.
    try { await db.rollback(); } finally { db.release(); }
  }
}));

module.exports = router;
