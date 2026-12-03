const { Server } = require("socket.io");
const { sessionFromCookie, originAllowed } = require("./auth");
const { systemRole } = require("./monitoring");
const config = require("./config");

const room = (systemId) => `system:${systemId}`;

function startLive(server) {
  const io = new Server(server, {
    path: "/api/socket.io",
    cors: { origin: [config.auth.origin, config.corsOrigin], credentials: true },
    allowRequest: (req, done) => done(null, originAllowed(req.headers.origin))
  });

  io.use(async (socket, next) => {
    try {
      if (!await sessionFromCookie(socket.request.headers.cookie)) return next(new Error("Sign in required"));
      next();
    } catch (_error) {
      next(new Error("Live monitoring unavailable"));
    }
  });

  async function authorized(socket, systemId) {
    const session = await sessionFromCookie(socket.request.headers.cookie);
    if (!session) {
      socket.disconnect(true);
      return false;
    }
    return Boolean(await systemRole(systemId, session.user.id));
  }

  io.on("connection", (socket) => {
    socket.on("system:join", async (systemId, reply) => {
      if (typeof reply !== "function") return;
      try {
        if (!await authorized(socket, systemId)) return reply({ ok: false });
        if (socket.data.systemId) await socket.leave(room(socket.data.systemId));
        await socket.join(room(systemId));
        socket.data.systemId = systemId;
        reply({ ok: true });
      } catch (_error) {
        reply({ ok: false });
      }
    });
  });

  async function publish(systemId, kind) {
    try {
      for (const socket of await io.in(room(systemId)).fetchSockets()) {
        if (await authorized(socket, systemId)) socket.emit("system:update", { systemId, kind });
        else await socket.leave(room(systemId));
      }
    } catch (error) {
      console.error("[SOCKET] Could not deliver system update:", error.code || error.message);
    }
  }

  return { publish, close: () => io.disconnectSockets(true) };
}

module.exports = { startLive };
