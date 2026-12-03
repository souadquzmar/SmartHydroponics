SET SESSION time_zone = '+00:00';

CREATE TABLE IF NOT EXISTS hydroponic_systems (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  system_key VARCHAR(80) NOT NULL UNIQUE,
  name VARCHAR(120) NOT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS system_users (
  system_id BIGINT UNSIGNED NOT NULL,
  user_id BIGINT UNSIGNED NOT NULL,
  role ENUM('OWNER','OPERATOR','VIEWER') NOT NULL,
  PRIMARY KEY (system_id, user_id),
  KEY idx_system_users_user (user_id, system_id),
  FOREIGN KEY (system_id) REFERENCES hydroponic_systems(id),
  FOREIGN KEY (user_id) REFERENCES users(id)
) ENGINE=InnoDB;

SET @device_scope_sql = IF(
  EXISTS (SELECT 1 FROM information_schema.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'devices' AND COLUMN_NAME = 'system_id'),
  'DO 0',
  'ALTER TABLE devices ADD COLUMN system_id BIGINT UNSIGNED NULL, ADD COLUMN online_state ENUM(''ONLINE'',''OFFLINE'',''UNKNOWN'') NOT NULL DEFAULT ''UNKNOWN'', ADD COLUMN status_session_id VARCHAR(80) NULL, ADD COLUMN status_received_at DATETIME(3) NULL, ADD CONSTRAINT fk_devices_system FOREIGN KEY (system_id) REFERENCES hydroponic_systems(id)'
);
PREPARE device_scope FROM @device_scope_sql;
EXECUTE device_scope;
DEALLOCATE PREPARE device_scope;

CREATE TABLE IF NOT EXISTS plants (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  slug VARCHAR(80) NOT NULL UNIQUE,
  name VARCHAR(100) NOT NULL,
  scientific_name VARCHAR(160),
  description TEXT,
  image_url VARCHAR(1000)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS plant_requirements (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  plant_id BIGINT UNSIGNED NOT NULL,
  stage VARCHAR(60) NOT NULL,
  ph_min DECIMAL(6,3), ph_max DECIMAL(6,3),
  tds_min_ppm DECIMAL(10,2), tds_max_ppm DECIMAL(10,2),
  tds_scale SMALLINT UNSIGNED,
  water_temp_min_c DECIMAL(6,3), water_temp_max_c DECIMAL(6,3),
  air_temp_min_c DECIMAL(6,3), air_temp_max_c DECIMAL(6,3),
  humidity_min_pct DECIMAL(6,3), humidity_max_pct DECIMAL(6,3),
  light_min_hours DECIMAL(5,2), light_max_hours DECIMAL(5,2),
  growth_min_days SMALLINT UNSIGNED, growth_max_days SMALLINT UNSIGNED,
  source_url VARCHAR(1000),
  validated_at DATETIME(3),
  UNIQUE KEY uq_plant_stage (plant_id, stage),
  FOREIGN KEY (plant_id) REFERENCES plants(id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS growing_cycles (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  system_id BIGINT UNSIGNED NOT NULL,
  started_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  ended_at DATETIME(3),
  active_marker TINYINT GENERATED ALWAYS AS (IF(ended_at IS NULL, 1, NULL)) STORED,
  UNIQUE KEY uq_cycle_active (system_id, active_marker),
  FOREIGN KEY (system_id) REFERENCES hydroponic_systems(id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS growing_cycle_plants (
  cycle_id BIGINT UNSIGNED NOT NULL,
  plant_id BIGINT UNSIGNED NOT NULL,
  PRIMARY KEY (cycle_id, plant_id),
  FOREIGN KEY (cycle_id) REFERENCES growing_cycles(id),
  FOREIGN KEY (plant_id) REFERENCES plants(id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS sensor_readings (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  device_id BIGINT UNSIGNED NOT NULL,
  message_id VARCHAR(80) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin NOT NULL,
  observed_at DATETIME(3) NOT NULL,
  received_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  ph DECIMAL(7,3), tds_ppm DECIMAL(10,2),
  water_temp_c DECIMAL(7,3), air_temp_c DECIMAL(7,3),
  humidity_pct DECIMAL(7,3), light_adc INT UNSIGNED, flow_lpm DECIMAL(10,4),
  UNIQUE KEY uq_reading_message (device_id, message_id),
  KEY idx_readings_history (device_id, observed_at, id),
  FOREIGN KEY (device_id) REFERENCES devices(id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS actuators (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  device_id BIGINT UNSIGNED NOT NULL,
  actuator_key VARCHAR(80) NOT NULL,
  state ENUM('ON','OFF','UNKNOWN') NOT NULL DEFAULT 'UNKNOWN',
  mode VARCHAR(32),
  fault VARCHAR(120),
  observed_at DATETIME(3),
  UNIQUE KEY uq_device_actuator (device_id, actuator_key),
  FOREIGN KEY (device_id) REFERENCES devices(id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS actuator_events (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  actuator_id BIGINT UNSIGNED NOT NULL,
  message_id VARCHAR(80) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin NOT NULL,
  observed_at DATETIME(3) NOT NULL,
  received_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  state ENUM('ON','OFF','UNKNOWN') NOT NULL,
  mode VARCHAR(32), reason VARCHAR(255), fault VARCHAR(120),
  UNIQUE KEY uq_actuator_message (actuator_id, message_id),
  KEY idx_actuator_history (actuator_id, observed_at, id),
  FOREIGN KEY (actuator_id) REFERENCES actuators(id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS alerts (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  system_id BIGINT UNSIGNED NOT NULL,
  condition_key VARCHAR(120) NOT NULL,
  active_condition VARCHAR(120) GENERATED ALWAYS AS (IF(resolved_at IS NULL, condition_key, NULL)) STORED,
  alert_type VARCHAR(80) NOT NULL,
  subject VARCHAR(80) NOT NULL,
  severity ENUM('WARNING','CRITICAL') NOT NULL,
  description TEXT NOT NULL,
  suggested_action TEXT,
  opened_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  resolved_at DATETIME(3),
  acknowledged_at DATETIME(3),
  acknowledged_by BIGINT UNSIGNED,
  UNIQUE KEY uq_alert_active (system_id, active_condition),
  KEY idx_alert_history (system_id, opened_at, id),
  FOREIGN KEY (system_id) REFERENCES hydroponic_systems(id),
  FOREIGN KEY (acknowledged_by) REFERENCES users(id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS chat_sessions (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT UNSIGNED NOT NULL,
  system_id BIGINT UNSIGNED NOT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  KEY idx_chat_scope (user_id, system_id, created_at),
  FOREIGN KEY (user_id) REFERENCES users(id),
  FOREIGN KEY (system_id) REFERENCES hydroponic_systems(id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS chat_messages (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  session_id BIGINT UNSIGNED NOT NULL,
  role ENUM('USER','ASSISTANT') NOT NULL,
  content TEXT NOT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  KEY idx_chat_history (session_id, id),
  FOREIGN KEY (session_id) REFERENCES chat_sessions(id)
) ENGINE=InnoDB;
