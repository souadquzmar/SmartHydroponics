require("dotenv").config();

function required(name, fallback) {
  const value = process.env[name] ?? fallback;
  if (value === undefined || value === "") {
    throw new Error(`Missing required environment variable: ${name}`);
  }
  return value;
}

module.exports = {
  port: Number(process.env.PORT || 3000),
  host: process.env.HOST || "127.0.0.1",
  corsOrigin: process.env.CORS_ORIGIN || "http://localhost:5173",
  auth: {
    secret: process.env.AUTH_JWT_SECRET || "",
    origin: process.env.AUTH_ORIGIN || `http://127.0.0.1:${process.env.PORT || 3000}`,
    secureCookie: process.env.NODE_ENV === "production" || process.env.AUTH_SECURE_COOKIE === "true",
    legacySystemKey: process.env.LEGACY_SYSTEM_KEY || "greenhouse-001"
  },
  mqtt: {
    url: required("MQTT_URL", "mqtt://127.0.0.1:1883"),
    username: required("MQTT_USERNAME"),
    password: required("MQTT_PASSWORD"),
    clientId: process.env.MQTT_CLIENT_ID || "hydroponic-backend",
    legacyDeviceId: process.env.MQTT_LEGACY_DEVICE_ID || "esp32-gateway",
    timestampSkewMs: Number(process.env.MQTT_TIMESTAMP_SKEW_MS) > 0
      ? Number(process.env.MQTT_TIMESTAMP_SKEW_MS) : 300000,
    topic: process.env.MQTT_TOPIC || "greenhouse/#"
  },
  db: {
    host: required("DB_HOST", "127.0.0.1"),
    port: Number(process.env.DB_PORT || 3306),
    user: required("DB_USER"),
    password: required("DB_PASSWORD"),
    database: required("DB_NAME", "smart_hydroponics"),
    connectionLimit: Number(process.env.DB_CONNECTION_LIMIT || 10)
  }
};
