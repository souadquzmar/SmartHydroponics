SET SESSION time_zone = '+00:00';

-- Link the previously provisioned physical ESP32 to the one local greenhouse.
-- Leave a pre-existing assignment alone.
UPDATE devices AS d
JOIN hydroponic_systems AS s ON s.system_key = 'greenhouse-001'
SET d.system_id = s.id
WHERE d.device_key = 'esp32-gateway' AND d.device_type = 'ESP32' AND d.system_id IS NULL;
