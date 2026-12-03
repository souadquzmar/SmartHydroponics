const express = require("express");
const cors = require("cors");
const path = require("node:path");
const config = require("./config");
const { checkDatabase } = require("./db");
const { startMqtt, stopMqtt } = require("./mqtt");
const apiRoutes = require("./routes");
const { startLive } = require("./live");
const { startAlerts } = require("./monitor-alerts");

async function main() {
  await checkDatabase();
  console.log("[DB] Connected to MySQL");

  const app = express();
  app.use(cors({ origin: config.corsOrigin, credentials: true }));
  app.use(express.json({ limit: "32kb" }));
  app.use("/api", apiRoutes);
  // Hash-based Flutter routes are handled by the browser after loading index.html.
  app.use(express.static(path.resolve(__dirname, "../../mobile/build/web")));

  app.use((error, _req, res, _next) => {
    console.error("[API] Error:", error.message);
    res.status(500).json({ error: "Internal server error" });
  });

  const server = app.listen(config.port, config.host, () => {
    console.log(`[API] Listening on http://${config.host}:${config.port}`);
  });

  const live = startLive(server);
  app.locals.publishUpdate = live.publish;
  const stopAlerts = startAlerts(live.publish);
  startMqtt(live.publish);

  const shutdown = () => {
    console.log("[APP] Shutting down...");
    stopMqtt();
    stopAlerts();
    live.close();
    server.close(() => process.exit(0));
    setTimeout(() => process.exit(1), 5000).unref();
  };
  process.on("SIGINT", shutdown);
  process.on("SIGTERM", shutdown);
}

main().catch((error) => {
  console.error("[APP] Startup failed:", error.message);
  process.exit(1);
});
