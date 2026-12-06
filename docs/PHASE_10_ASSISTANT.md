# Phase 10 greenhouse assistant

Open **Assistant** from the greenhouse dashboard. The default local mock uses data from the signed-in user's greenhouse. It labels simulator and stale samples, separates reported values from suggested checks, and stores conversation turns in the existing chat tables. It can summarize recent TDS readings without a provider key.

The assistant has no hardware tools. Selected plant ranges come from validated source records, and a TDS reference must match the 500 scale. Unknown or incompatible measurements remain unknown. Sensor readings by themselves cannot establish plant health or disease.

## API

- GET /api/systems/:id/ai/chat restores the signed-in user's most recent conversation for that system.
- POST /api/ai/chat accepts JSON with systemId, message, and optional sessionId. IDs are strings. A successful response includes the session ID, reply, and provider mode.
- Accounts need greenhouse membership. Chat sessions belong to the user who created them. HTTP 404 covers inaccessible systems and conversations. HTTP 502 covers external provider failure. Failed provider calls do not save a turn.

Example request body:

```json
{"systemId":"1","message":"What is the latest TDS and is it fresh?"}
```

## Optional external provider

Keep AI_MODE=mock for local development. To use a compatible chat completions endpoint, set these fields in the ignored backend .env and restart the backend:

```dotenv
AI_MODE=external
AI_API_URL=
AI_API_KEY=
AI_MODEL=
```

AI_API_URL is the full chat completions endpoint. The server sends an HTTP POST with a Bearer key, model, and messages, and reads choices[0].message.content. Use HTTPS for remote providers. Plain HTTP is accepted for loopback development. The Flutter build does not receive the provider key. External mode sends the question, recent conversation text, and a bounded greenhouse context to the configured provider. Keep mock mode enabled when that data should remain local.

A 15-second provider deadline and per-user request limit apply. The built-in mock is deterministic and summarizes the available data. The external provider is responsible for model-generated interpretation.

Verified locally: six Flutter tests, authenticated Chrome loading saved chat, MySQL session isolation, and external provider success and failure via a local stub. No live external provider was called.
