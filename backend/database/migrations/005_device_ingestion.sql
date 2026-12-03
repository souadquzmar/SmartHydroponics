SET SESSION time_zone = '+00:00';

SET @water_level_sql = IF(
  EXISTS (SELECT 1 FROM information_schema.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sensor_readings' AND COLUMN_NAME = 'water_level_pct'),
  'DO 0',
  'ALTER TABLE sensor_readings ADD COLUMN water_level_pct DECIMAL(6,3) NULL'
);
PREPARE water_level FROM @water_level_sql;
EXECUTE water_level;
DEALLOCATE PREPARE water_level;

CREATE TABLE IF NOT EXISTS device_events (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  device_id BIGINT UNSIGNED NOT NULL,
  message_id VARCHAR(80) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin NOT NULL,
  observed_at DATETIME(3) NOT NULL,
  received_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  event_type VARCHAR(80) NOT NULL,
  subject VARCHAR(80) NOT NULL,
  details JSON,
  UNIQUE KEY uq_device_event_message (device_id, message_id),
  KEY idx_device_event_history (device_id, observed_at, id),
  FOREIGN KEY (device_id) REFERENCES devices(id)
) ENGINE=InnoDB;

