const express = require("express");
const bcrypt = require("bcryptjs");
const jwt = require("jsonwebtoken");
const { rateLimit } = require("express-rate-limit");
const { randomBytes } = require("node:crypto");
const config = require("./config");
const { pool } = require("./db");

const router = express.Router();
const cookieName = "hydroponics_session";
const lifetimeSeconds = 8 * 60 * 60;
const tokenOptions = { issuer: "hydroponics", audience: "hydroponics-web" };
const cookieOptions = { httpOnly: true, sameSite: "strict", secure: config.auth.secureCookie, path: "/api" };
const fallbackHash = bcrypt.hashSync(randomBytes(32).toString("hex"), 12);
const credentialLimit = (limit) => rateLimit({
  windowMs: 15 * 60 * 1000,
  limit,
  standardHeaders: "draft-8",
  legacyHeaders: false,
  message: { error: "Too many attempts. Try again later." }
});

function endpoint(handler) {
  return (req, res, next) => Promise.resolve().then(() => handler(req, res, next)).catch(next);
}

function credentials(body) {
  if (typeof body?.username !== "string" || typeof body.password !== "string") return null;
  const username = body.username.trim().toLowerCase();
  if (!/^[a-z0-9][a-z0-9_.-]{2,79}$/.test(username) ||
      body.password.length < 1 || bcrypt.truncates(body.password)) return null;
  return { username, password: body.password };
}

function authenticationEnabled(_req, res, next) {
  if (Buffer.byteLength(config.auth.secret) < 32) {
    return res.status(503).json({ error: "Authentication is not configured" });
  }
  next();
}

function trustedOrigin(req, res, next) {
  const origin = req.get("Origin");
  if (!originAllowed(origin)) {
    return res.status(403).json({ error: "Origin not allowed" });
  }
  next();
}

function originAllowed(origin) {
  return !origin || [config.auth.origin, config.corsOrigin].includes(origin);
}

async function sessionFromCookie(cookie) {
  if (Buffer.byteLength(config.auth.secret) < 32) return null;
  const token = cookie?.split(";").map((entry) => entry.trim())
    .find((entry) => entry.startsWith(`${cookieName}=`))?.slice(cookieName.length + 1);
  let claims;
  try {
    claims = jwt.verify(token, config.auth.secret, { ...tokenOptions, algorithms: ["HS256"] });
  } catch (_error) {
    return null;
  }
  if (typeof claims?.sub !== "string" || !/^\d{1,20}$/.test(claims.sub) ||
      typeof claims.jti !== "string" || !/^[a-f0-9]{64}$/.test(claims.jti)) {
    return null;
  }

  const [rows] = await pool.execute(
    `SELECT CAST(u.id AS CHAR) AS id, u.username, u.full_name AS fullName
       FROM auth_sessions AS a JOIN users AS u ON u.id = a.user_id
      WHERE a.id = UNHEX(?) AND u.id = CAST(? AS UNSIGNED)
        AND a.revoked_at IS NULL AND a.expires_at > UTC_TIMESTAMP(3) AND u.is_active = TRUE`,
    [claims.jti, claims.sub]
  );
  return rows.length ? { user: rows[0], sessionId: claims.jti } : null;
}

const requireAuth = [authenticationEnabled, endpoint(async (req, res, next) => {
  req.auth = await sessionFromCookie(req.headers.cookie);
  if (!req.auth) return res.status(401).json({ error: "Sign in required" });
  next();
})];

router.use(authenticationEnabled, trustedOrigin, (_req, res, next) => {
  res.set("Cache-Control", "no-store");
  next();
});

router.post("/register", credentialLimit(10), endpoint(async (req, res) => {
  const input = credentials(req.body);
  if (!input || input.password.length < 12) {
    return res.status(400).json({ error: "Use a 3–80 character username and a password of at least 12 characters and at most 72 UTF-8 bytes" });
  }
  const hash = await bcrypt.hash(input.password, 12);
  let user;
  try {
    const [result] = await pool.execute(
      "INSERT INTO users (username, password_hash) VALUES (?, ?)",
      [input.username, hash]
    );
    user = { id: String(result.insertId), username: input.username };
  } catch (error) {
    if (error.code === "ER_DUP_ENTRY") return res.status(409).json({ error: "Username is already in use" });
    throw error;
  }
  res.status(201).json({ user });
}));

router.post("/login", credentialLimit(20), endpoint(async (req, res) => {
  const input = credentials(req.body);
  if (!input) return res.status(400).json({ error: "Enter a valid username and password" });
  const [rows] = await pool.execute(
    "SELECT CAST(id AS CHAR) AS id, username, full_name AS fullName, password_hash, is_active FROM users WHERE username = ?",
    [input.username]
  );
  const account = rows[0];
  const valid = await bcrypt.compare(input.password, account?.password_hash || fallbackHash);
  if (!valid || !account?.is_active) return res.status(401).json({ error: "Invalid username or password" });

  const sessionId = randomBytes(32).toString("hex");
  const token = jwt.sign({}, config.auth.secret, {
    ...tokenOptions, algorithm: "HS256", subject: account.id, jwtid: sessionId, expiresIn: lifetimeSeconds
  });
  const db = await pool.getConnection();
  try {
    await db.beginTransaction();
    await db.execute("INSERT INTO auth_sessions (id, user_id, expires_at) VALUES (UNHEX(?), CAST(? AS UNSIGNED), DATE_ADD(UTC_TIMESTAMP(3), INTERVAL ? SECOND))",
      [sessionId, account.id, lifetimeSeconds]);
    await db.execute("UPDATE users SET last_login_at = UTC_TIMESTAMP(3) WHERE id = CAST(? AS UNSIGNED)", [account.id]);
    await db.commit();
  } catch (error) {
    await db.rollback();
    throw error;
  } finally {
    db.release();
  }
  res.cookie(cookieName, token, { ...cookieOptions, maxAge: lifetimeSeconds * 1000 });
  res.json({ user: { id: account.id, username: account.username, fullName: account.fullName } });
}));

router.get("/me", requireAuth, (req, res) => res.json({ user: req.auth.user }));

router.post("/logout", requireAuth, endpoint(async (req, res) => {
  await pool.execute("UPDATE auth_sessions SET revoked_at = UTC_TIMESTAMP(3) WHERE id = UNHEX(?)", [req.auth.sessionId]);
  res.clearCookie(cookieName, cookieOptions).sendStatus(204);
}));

function requireGreenhouse(roles) {
  return [...requireAuth, endpoint(async (req, res, next) => {
    res.set("Cache-Control", "no-store");
    const [rows] = await pool.execute(
      `SELECT su.role FROM system_users AS su
       JOIN hydroponic_systems AS s ON s.id = su.system_id
       WHERE su.user_id = CAST(? AS UNSIGNED) AND s.system_key = ?`,
      [req.auth.user.id, config.auth.legacySystemKey]
    );
    if (!rows.length) return res.status(404).json({ error: "Greenhouse not found" });
    if (roles && !roles.includes(rows[0].role)) return res.status(403).json({ error: "Insufficient access" });
    next();
  })];
}

const listSystems = endpoint(async (req, res) => {
  const [rows] = await pool.execute(
    `SELECT CAST(s.id AS CHAR) AS id, s.system_key AS systemKey, s.name, su.role
       FROM system_users AS su JOIN hydroponic_systems AS s ON s.id = su.system_id
       WHERE su.user_id = CAST(? AS UNSIGNED) ORDER BY s.id`, [req.auth.user.id]
  );
  res.set("Cache-Control", "no-store").json({ data: rows });
});

module.exports = { authRoutes: router, requireAuth, requireGreenhouse, trustedOrigin, listSystems, endpoint, sessionFromCookie, originAllowed };
