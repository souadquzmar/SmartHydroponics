SET SESSION time_zone = '+00:00';

START TRANSACTION;

INSERT INTO hydroponic_systems (system_key, name)
VALUES ('greenhouse-001', 'Development Greenhouse')
ON DUPLICATE KEY UPDATE id = id;

INSERT INTO devices (device_key, name, device_type, system_id)
SELECT 'greenhouse-001', 'Development Simulator Gateway', 'ESP32', id
FROM hydroponic_systems WHERE system_key = 'greenhouse-001'
ON DUPLICATE KEY UPDATE devices.id = devices.id;

INSERT INTO plants (slug, name) VALUES
  ('lettuce', 'Lettuce'), ('basil', 'Basil'), ('spinach', 'Spinach'),
  ('mint', 'Mint'), ('strawberry', 'Strawberry')
ON DUPLICATE KEY UPDATE id = id;

COMMIT;
