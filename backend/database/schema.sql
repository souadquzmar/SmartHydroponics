-- Smart Hydroponic Greenhouse
-- MySQL 8.0.16+ / InnoDB / utf8mb4
-- All application timestamps are stored in UTC.
-- Review deployment credentials and retention policies before production use.

CREATE DATABASE IF NOT EXISTS smart_hydroponics
  CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE smart_hydroponics;

-- =========================================================
-- 1. APPLICATION USERS AND AUTHORIZATION
-- =========================================================

CREATE TABLE IF NOT EXISTS users (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  full_name VARCHAR(120) NOT NULL,
  email VARCHAR(254) NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  email_verified_at DATETIME(3) NULL,
  last_login_at DATETIME(3) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_users_email (email),
  KEY idx_users_active (is_active)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS roles (
  id SMALLINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(40) NOT NULL,
  description VARCHAR(255) NULL,
  UNIQUE KEY uq_roles_name (name)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS user_roles (
  user_id BIGINT UNSIGNED NOT NULL,
  role_id SMALLINT UNSIGNED NOT NULL,
  assigned_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (user_id, role_id),
  CONSTRAINT fk_user_roles_user FOREIGN KEY (user_id) REFERENCES users(id),
  CONSTRAINT fk_user_roles_role FOREIGN KEY (role_id) REFERENCES roles(id)
) ENGINE=InnoDB;

-- =========================================================
-- 2. HARDWARE, DEVICES, SENSORS, ACTUATORS
-- =========================================================

CREATE TABLE IF NOT EXISTS devices (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  device_key VARCHAR(80) NOT NULL,
  name VARCHAR(120) NOT NULL,
  device_type ENUM('MEGA','ESP32','MQTT_BROKER','CAMERA','OTHER') NOT NULL,
  hardware_version VARCHAR(80) NULL,
  firmware_version VARCHAR(80) NULL,
  location VARCHAR(160) NULL,
  installed_at DATETIME(3) NULL,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  metadata JSON NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_devices_device_key (device_key),
  KEY idx_devices_type_active (device_type, is_active)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS sensor_registry (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  device_id BIGINT UNSIGNED NOT NULL,
  sensor_key VARCHAR(80) NOT NULL,
  name VARCHAR(120) NOT NULL,
  sensor_type VARCHAR(80) NOT NULL,
  measurement_code VARCHAR(60) NOT NULL,
  unit VARCHAR(30) NOT NULL,
  location VARCHAR(160) NULL,
  installed_at DATETIME(3) NULL,
  removed_at DATETIME(3) NULL,
  status ENUM('ACTIVE','INACTIVE','FAULTY','REMOVED') NOT NULL DEFAULT 'ACTIVE',
  notes TEXT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_sensor_device_key (device_id, sensor_key),
  KEY idx_sensor_measurement (measurement_code),
  KEY idx_sensor_status (status),
  CONSTRAINT fk_sensor_device FOREIGN KEY (device_id) REFERENCES devices(id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS actuators (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  device_id BIGINT UNSIGNED NOT NULL,
  actuator_key VARCHAR(80) NOT NULL,
  name VARCHAR(120) NOT NULL,
  actuator_type ENUM('PUMP','DOSING_PUMP','HEATER','FAN','LED','VALVE','OTHER') NOT NULL,
  location VARCHAR(160) NULL,
  control_mode ENUM('AUTOMATIC','MANUAL','DISABLED') NOT NULL DEFAULT 'AUTOMATIC',
  is_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  installed_at DATETIME(3) NULL,
  notes TEXT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_actuator_device_key (device_id, actuator_key),
  KEY idx_actuator_type_enabled (actuator_type, is_enabled),
  CONSTRAINT fk_actuator_device FOREIGN KEY (device_id) REFERENCES devices(id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS sensor_calibrations (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  sensor_id BIGINT UNSIGNED NOT NULL,
  calibrated_by BIGINT UNSIGNED NULL,
  calibrated_at DATETIME(3) NOT NULL,
  next_calibration_at DATETIME(3) NULL,
  calibration_method VARCHAR(120) NULL,
  reference_value DECIMAL(12,4) NULL,
  reference_unit VARCHAR(30) NULL,
  calibration_data JSON NULL,
  result ENUM('PASSED','FAILED','PARTIAL') NOT NULL,
  notes TEXT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  KEY idx_calibration_sensor_date (sensor_id, calibrated_at),
  KEY idx_calibration_due (next_calibration_at),
  CONSTRAINT fk_calibration_sensor FOREIGN KEY (sensor_id) REFERENCES sensor_registry(id),
  CONSTRAINT fk_calibration_user FOREIGN KEY (calibrated_by) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS device_status_history (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  device_id BIGINT UNSIGNED NOT NULL,
  status ENUM('ONLINE','OFFLINE','DEGRADED','UNKNOWN') NOT NULL,
  source VARCHAR(60) NULL,
  details JSON NULL,
  changed_at DATETIME(3) NOT NULL,
  recorded_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  KEY idx_device_status_time (device_id, changed_at),
  CONSTRAINT fk_device_status_device FOREIGN KEY (device_id) REFERENCES devices(id)
) ENGINE=InnoDB;

-- =========================================================
-- 3. MONITORING AND MQTT INGESTION
-- =========================================================

CREATE TABLE IF NOT EXISTS telemetry (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  device_id BIGINT UNSIGNED NULL,
  recorded_at DATETIME(3) NOT NULL,
  received_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  ph DECIMAL(7,3) NULL,
  tds_ppm DECIMAL(10,2) NULL,
  ec_ms_cm DECIMAL(10,4) NULL,
  water_temp_c DECIMAL(7,3) NULL,
  air_temp_c DECIMAL(7,3) NULL,
  humidity_pct DECIMAL(7,3) NULL,
  flow_lpm DECIMAL(10,4) NULL,
  ldr_raw INT UNSIGNED NULL,
  led_pwm SMALLINT UNSIGNED NULL,
  heater_state VARCHAR(20) NULL,
  fan_state VARCHAR(20) NULL,
  pump_state VARCHAR(20) NULL,
  lighting_state VARCHAR(30) NULL,
  water_level_state VARCHAR(30) NULL,
  data_quality ENUM('VALID','PARTIAL','SUSPECT','INVALID') NOT NULL DEFAULT 'VALID',
  mqtt_topic VARCHAR(255) NULL,
  raw_payload LONGTEXT NULL,
  KEY idx_telemetry_recorded_at (recorded_at),
  KEY idx_telemetry_device_time (device_id, recorded_at),
  KEY idx_telemetry_received_at (received_at),
  CONSTRAINT fk_telemetry_device FOREIGN KEY (device_id) REFERENCES devices(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS events (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  event_key VARCHAR(100) NULL,
  device_id BIGINT UNSIGNED NULL,
  event_type VARCHAR(80) NOT NULL,
  category VARCHAR(60) NULL,
  message TEXT NOT NULL,
  severity ENUM('INFO','WARNING','ERROR','CRITICAL') NOT NULL DEFAULT 'INFO',
  occurred_at DATETIME(3) NOT NULL,
  received_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  mqtt_topic VARCHAR(255) NULL,
  raw_payload LONGTEXT NULL,
  KEY idx_events_occurred_at (occurred_at),
  KEY idx_events_type_time (event_type, occurred_at),
  KEY idx_events_device_time (device_id, occurred_at),
  CONSTRAINT fk_events_device FOREIGN KEY (device_id) REFERENCES devices(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS alerts (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  alert_key VARCHAR(100) NULL,
  device_id BIGINT UNSIGNED NULL,
  alert_code VARCHAR(100) NOT NULL,
  category ENUM('SENSOR','WATER','HARDWARE','NETWORK','AUTOMATION','PLANT','SYSTEM','OTHER') NOT NULL DEFAULT 'SYSTEM',
  severity ENUM('INFO','WARNING','ERROR','CRITICAL') NOT NULL DEFAULT 'WARNING',
  title VARCHAR(180) NOT NULL,
  message TEXT NOT NULL,
  status ENUM('ACTIVE','ACKNOWLEDGED','RESOLVED','DISMISSED') NOT NULL DEFAULT 'ACTIVE',
  occurred_at DATETIME(3) NOT NULL,
  received_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  acknowledged_at DATETIME(3) NULL,
  acknowledged_by BIGINT UNSIGNED NULL,
  resolved_at DATETIME(3) NULL,
  resolved_by BIGINT UNSIGNED NULL,
  resolution_notes TEXT NULL,
  mqtt_topic VARCHAR(255) NULL,
  raw_payload LONGTEXT NULL,
  KEY idx_alert_status_severity (status, severity),
  KEY idx_alert_occurred_at (occurred_at),
  KEY idx_alert_device_time (device_id, occurred_at),
  CONSTRAINT fk_alert_device FOREIGN KEY (device_id) REFERENCES devices(id) ON DELETE SET NULL,
  CONSTRAINT fk_alert_ack_user FOREIGN KEY (acknowledged_by) REFERENCES users(id) ON DELETE SET NULL,
  CONSTRAINT fk_alert_resolve_user FOREIGN KEY (resolved_by) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS alert_acknowledgments (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  alert_id BIGINT UNSIGNED NOT NULL,
  user_id BIGINT UNSIGNED NULL,
  action ENUM('ACKNOWLEDGED','RESOLVED','DISMISSED','REOPENED') NOT NULL,
  notes TEXT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  KEY idx_alert_ack_alert_time (alert_id, created_at),
  CONSTRAINT fk_ack_alert FOREIGN KEY (alert_id) REFERENCES alerts(id),
  CONSTRAINT fk_ack_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB;

-- One current status row per logical component (ESP32, MQTT, backend, etc.).
CREATE TABLE IF NOT EXISTS system_status (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  component_key VARCHAR(80) NOT NULL,
  status VARCHAR(40) NOT NULL,
  details JSON NULL,
  last_seen_at DATETIME(3) NULL,
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_system_status_component (component_key)
) ENGINE=InnoDB;

-- =========================================================
-- 4. ACTUATOR HISTORY, DOSING, SETTINGS, MAINTENANCE
-- =========================================================

CREATE TABLE IF NOT EXISTS actuator_logs (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  actuator_id BIGINT UNSIGNED NOT NULL,
  requested_state VARCHAR(30) NOT NULL,
  reported_state VARCHAR(30) NULL,
  trigger_source ENUM('AUTOMATION','USER','SCHEDULE','SYSTEM','UNKNOWN') NOT NULL DEFAULT 'UNKNOWN',
  reason VARCHAR(255) NULL,
  requested_by BIGINT UNSIGNED NULL,
  occurred_at DATETIME(3) NOT NULL,
  recorded_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  metadata JSON NULL,
  KEY idx_actuator_log_time (actuator_id, occurred_at),
  KEY idx_actuator_log_source (trigger_source, occurred_at),
  CONSTRAINT fk_actuator_log_actuator FOREIGN KEY (actuator_id) REFERENCES actuators(id),
  CONSTRAINT fk_actuator_log_user FOREIGN KEY (requested_by) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS reservoirs (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(120) NOT NULL,
  capacity_l DECIMAL(10,2) NULL,
  location VARCHAR(160) NULL,
  status ENUM('ACTIVE','INACTIVE','MAINTENANCE') NOT NULL DEFAULT 'ACTIVE',
  installed_at DATETIME(3) NULL,
  notes TEXT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  KEY idx_reservoir_status (status)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS dosing_logs (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  actuator_id BIGINT UNSIGNED NOT NULL,
  reservoir_id BIGINT UNSIGNED NULL,
  dosing_type ENUM('PH_UP','PH_DOWN','NUTRIENT_A','NUTRIENT_B','OTHER') NOT NULL,
  trigger_source ENUM('AUTOMATION','USER','TEST') NOT NULL DEFAULT 'AUTOMATION',
  status ENUM('REQUESTED','STARTED','COMPLETED','FAILED','CANCELLED') NOT NULL,
  requested_duration_ms INT UNSIGNED NULL,
  actual_duration_ms INT UNSIGNED NULL,
  estimated_amount_ml DECIMAL(10,3) NULL,
  ph_before DECIMAL(7,3) NULL,
  ph_after DECIMAL(7,3) NULL,
  tds_before_ppm DECIMAL(10,2) NULL,
  tds_after_ppm DECIMAL(10,2) NULL,
  flow_confirmed BOOLEAN NULL,
  reason VARCHAR(255) NULL,
  started_at DATETIME(3) NULL,
  completed_at DATETIME(3) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  KEY idx_dosing_time (created_at),
  KEY idx_dosing_type_status (dosing_type, status),
  CONSTRAINT fk_dosing_actuator FOREIGN KEY (actuator_id) REFERENCES actuators(id),
  CONSTRAINT fk_dosing_reservoir FOREIGN KEY (reservoir_id) REFERENCES reservoirs(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS system_settings (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  setting_key VARCHAR(100) NOT NULL,
  setting_value JSON NOT NULL,
  value_type ENUM('NUMBER','STRING','BOOLEAN','JSON') NOT NULL DEFAULT 'JSON',
  unit VARCHAR(30) NULL,
  description VARCHAR(255) NULL,
  updated_by BIGINT UNSIGNED NULL,
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_system_settings_key (setting_key),
  CONSTRAINT fk_settings_user FOREIGN KEY (updated_by) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS setting_change_logs (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  setting_id BIGINT UNSIGNED NOT NULL,
  old_value JSON NULL,
  new_value JSON NOT NULL,
  changed_by BIGINT UNSIGNED NULL,
  changed_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  KEY idx_setting_change_time (setting_id, changed_at),
  CONSTRAINT fk_setting_change_setting FOREIGN KEY (setting_id) REFERENCES system_settings(id),
  CONSTRAINT fk_setting_change_user FOREIGN KEY (changed_by) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS maintenance_logs (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  device_id BIGINT UNSIGNED NULL,
  sensor_id BIGINT UNSIGNED NULL,
  actuator_id BIGINT UNSIGNED NULL,
  performed_by BIGINT UNSIGNED NULL,
  maintenance_type VARCHAR(100) NOT NULL,
  description TEXT NOT NULL,
  performed_at DATETIME(3) NOT NULL,
  next_due_at DATETIME(3) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  KEY idx_maintenance_performed (performed_at),
  KEY idx_maintenance_due (next_due_at),
  CONSTRAINT fk_maintenance_device FOREIGN KEY (device_id) REFERENCES devices(id) ON DELETE SET NULL,
  CONSTRAINT fk_maintenance_sensor FOREIGN KEY (sensor_id) REFERENCES sensor_registry(id) ON DELETE SET NULL,
  CONSTRAINT fk_maintenance_actuator FOREIGN KEY (actuator_id) REFERENCES actuators(id) ON DELETE SET NULL,
  CONSTRAINT fk_maintenance_user FOREIGN KEY (performed_by) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB;

-- =========================================================
-- 5. CULTIVATION, PLANT BATCHES, RESERVOIRS, WATER QUALITY
-- =========================================================

CREATE TABLE IF NOT EXISTS plants (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  common_name VARCHAR(100) NOT NULL,
  scientific_name VARCHAR(160) NULL,
  description TEXT NULL,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_plants_common_name (common_name),
  KEY idx_plants_active (is_active)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS cultivation_cycles (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(120) NOT NULL,
  start_date DATE NOT NULL,
  end_date DATE NULL,
  status ENUM('PLANNED','ACTIVE','COMPLETED','CANCELLED') NOT NULL DEFAULT 'PLANNED',
  notes TEXT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  KEY idx_cycle_status_dates (status, start_date, end_date)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS plant_batches (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  plant_id BIGINT UNSIGNED NOT NULL,
  cultivation_cycle_id BIGINT UNSIGNED NULL,
  reservoir_id BIGINT UNSIGNED NULL,
  batch_code VARCHAR(80) NOT NULL,
  quantity INT UNSIGNED NOT NULL,
  planting_date DATE NOT NULL,
  expected_harvest_date DATE NULL,
  actual_harvest_date DATE NULL,
  growth_stage VARCHAR(60) NULL,
  status ENUM('PLANNED','GROWING','HARVESTED','FAILED','ARCHIVED') NOT NULL DEFAULT 'PLANNED',
  notes TEXT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_plant_batch_code (batch_code),
  KEY idx_batch_plant_status (plant_id, status),
  KEY idx_batch_cycle (cultivation_cycle_id),
  KEY idx_batch_planting_date (planting_date),
  CONSTRAINT fk_batch_plant FOREIGN KEY (plant_id) REFERENCES plants(id),
  CONSTRAINT fk_batch_cycle FOREIGN KEY (cultivation_cycle_id) REFERENCES cultivation_cycles(id) ON DELETE SET NULL,
  CONSTRAINT fk_batch_reservoir FOREIGN KEY (reservoir_id) REFERENCES reservoirs(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS growth_observations (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  batch_id BIGINT UNSIGNED NOT NULL,
  observed_by BIGINT UNSIGNED NULL,
  observed_at DATETIME(3) NOT NULL,
  average_height_cm DECIMAL(8,2) NULL,
  average_leaf_count DECIMAL(8,2) NULL,
  visual_notes TEXT NULL,
  image_uri VARCHAR(1000) NULL,
  metadata JSON NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  KEY idx_growth_batch_time (batch_id, observed_at),
  CONSTRAINT fk_growth_batch FOREIGN KEY (batch_id) REFERENCES plant_batches(id),
  CONSTRAINT fk_growth_user FOREIGN KEY (observed_by) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS nutrient_profiles (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  plant_id BIGINT UNSIGNED NULL,
  growth_stage VARCHAR(60) NULL,
  profile_name VARCHAR(120) NOT NULL,
  target_ph_min DECIMAL(7,3) NULL,
  target_ph_max DECIMAL(7,3) NULL,
  target_tds_min_ppm DECIMAL(10,2) NULL,
  target_tds_max_ppm DECIMAL(10,2) NULL,
  target_water_temp_min_c DECIMAL(7,3) NULL,
  target_water_temp_max_c DECIMAL(7,3) NULL,
  target_light_hours DECIMAL(5,2) NULL,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  source_notes TEXT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  KEY idx_nutrient_profile_plant (plant_id, growth_stage, is_active),
  CONSTRAINT fk_nutrient_profile_plant FOREIGN KEY (plant_id) REFERENCES plants(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS water_quality_logs (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  reservoir_id BIGINT UNSIGNED NOT NULL,
  recorded_at DATETIME(3) NOT NULL,
  ph DECIMAL(7,3) NULL,
  tds_ppm DECIMAL(10,2) NULL,
  ec_ms_cm DECIMAL(10,4) NULL,
  water_temp_c DECIMAL(7,3) NULL,
  water_level_l DECIMAL(10,2) NULL,
  water_level_pct DECIMAL(7,3) NULL,
  source ENUM('SENSOR','MANUAL','LAB') NOT NULL DEFAULT 'SENSOR',
  notes TEXT NULL,
  KEY idx_water_quality_reservoir_time (reservoir_id, recorded_at),
  CONSTRAINT fk_water_quality_reservoir FOREIGN KEY (reservoir_id) REFERENCES reservoirs(id)
) ENGINE=InnoDB;

-- =========================================================
-- 6. MACHINE LEARNING AND PLANT HEALTH
-- =========================================================

CREATE TABLE IF NOT EXISTS plant_health_observations (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  batch_id BIGINT UNSIGNED NOT NULL,
  assessed_by BIGINT UNSIGNED NULL,
  assessed_at DATETIME(3) NOT NULL,
  health_label ENUM('HEALTHY','WARNING','UNHEALTHY','UNKNOWN') NOT NULL,
  symptoms JSON NULL,
  assessment_method ENUM('HUMAN','IMAGE_REVIEW','EXPERT','OTHER') NOT NULL DEFAULT 'HUMAN',
  confidence DECIMAL(5,4) NULL,
  image_uri VARCHAR(1000) NULL,
  notes TEXT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  KEY idx_health_batch_time (batch_id, assessed_at),
  KEY idx_health_label_time (health_label, assessed_at),
  CONSTRAINT fk_health_batch FOREIGN KEY (batch_id) REFERENCES plant_batches(id),
  CONSTRAINT fk_health_user FOREIGN KEY (assessed_by) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS ml_models (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  model_name VARCHAR(120) NOT NULL,
  version VARCHAR(60) NOT NULL,
  algorithm VARCHAR(120) NULL,
  task_type ENUM('CLASSIFICATION','REGRESSION','ANOMALY_DETECTION','OTHER') NOT NULL,
  target_name VARCHAR(120) NOT NULL,
  artifact_uri VARCHAR(1000) NULL,
  feature_schema JSON NULL,
  training_dataset_description TEXT NULL,
  trained_at DATETIME(3) NULL,
  status ENUM('DEVELOPMENT','VALIDATION','ACTIVE','RETIRED') NOT NULL DEFAULT 'DEVELOPMENT',
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_ml_model_version (model_name, version),
  KEY idx_ml_model_status (status)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS ml_training_labels (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  health_observation_id BIGINT UNSIGNED NOT NULL,
  model_id BIGINT UNSIGNED NULL,
  dataset_version VARCHAR(80) NOT NULL,
  split_type ENUM('TRAIN','VALIDATION','TEST','UNASSIGNED') NOT NULL DEFAULT 'UNASSIGNED',
  included_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_training_label_dataset_observation (dataset_version, health_observation_id),
  KEY idx_training_dataset_split (dataset_version, split_type),
  CONSTRAINT fk_training_health_observation FOREIGN KEY (health_observation_id) REFERENCES plant_health_observations(id),
  CONSTRAINT fk_training_model FOREIGN KEY (model_id) REFERENCES ml_models(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS ml_predictions (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  model_id BIGINT UNSIGNED NOT NULL,
  batch_id BIGINT UNSIGNED NOT NULL,
  prediction_label VARCHAR(100) NOT NULL,
  confidence DECIMAL(7,6) NULL,
  probabilities JSON NULL,
  explanation JSON NULL,
  input_window_start DATETIME(3) NULL,
  input_window_end DATETIME(3) NULL,
  predicted_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  KEY idx_prediction_batch_time (batch_id, predicted_at),
  KEY idx_prediction_model_time (model_id, predicted_at),
  CONSTRAINT fk_prediction_model FOREIGN KEY (model_id) REFERENCES ml_models(id),
  CONSTRAINT fk_prediction_batch FOREIGN KEY (batch_id) REFERENCES plant_batches(id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS model_evaluations (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  model_id BIGINT UNSIGNED NOT NULL,
  dataset_version VARCHAR(80) NOT NULL,
  evaluated_at DATETIME(3) NOT NULL,
  accuracy DECIMAL(8,6) NULL,
  precision_score DECIMAL(8,6) NULL,
  recall_score DECIMAL(8,6) NULL,
  f1_score DECIMAL(8,6) NULL,
  confusion_matrix JSON NULL,
  metrics JSON NULL,
  notes TEXT NULL,
  KEY idx_model_eval_time (model_id, evaluated_at),
  CONSTRAINT fk_model_eval_model FOREIGN KEY (model_id) REFERENCES ml_models(id)
) ENGINE=InnoDB;

-- =========================================================
-- 7. APPLICATION NOTIFICATIONS, AUDIT, FUTURE COMMAND TRACKING
-- =========================================================

CREATE TABLE IF NOT EXISTS notifications (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT UNSIGNED NOT NULL,
  alert_id BIGINT UNSIGNED NULL,
  notification_type VARCHAR(80) NOT NULL,
  title VARCHAR(180) NOT NULL,
  message TEXT NOT NULL,
  channel ENUM('IN_APP','EMAIL','PUSH') NOT NULL DEFAULT 'IN_APP',
  status ENUM('PENDING','SENT','READ','FAILED') NOT NULL DEFAULT 'PENDING',
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  sent_at DATETIME(3) NULL,
  read_at DATETIME(3) NULL,
  KEY idx_notification_user_status_time (user_id, status, created_at),
  CONSTRAINT fk_notification_user FOREIGN KEY (user_id) REFERENCES users(id),
  CONSTRAINT fk_notification_alert FOREIGN KEY (alert_id) REFERENCES alerts(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS audit_logs (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT UNSIGNED NULL,
  action VARCHAR(100) NOT NULL,
  entity_type VARCHAR(100) NOT NULL,
  entity_id VARCHAR(100) NULL,
  old_values JSON NULL,
  new_values JSON NULL,
  ip_address VARCHAR(45) NULL,
  user_agent VARCHAR(500) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  KEY idx_audit_user_time (user_id, created_at),
  KEY idx_audit_entity (entity_type, entity_id),
  KEY idx_audit_created_at (created_at),
  CONSTRAINT fk_audit_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB;

-- FUTURE ONLY: this table records requests and acknowledgments; it does not
-- itself execute commands. Do not expose remote actuator control until a
-- separate safety/authorization protocol is designed and commissioned.
CREATE TABLE IF NOT EXISTS command_logs (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  actuator_id BIGINT UNSIGNED NOT NULL,
  requested_by BIGINT UNSIGNED NULL,
  command VARCHAR(60) NOT NULL,
  requested_value VARCHAR(100) NOT NULL,
  status ENUM('PENDING','APPROVED','SENT','ACKNOWLEDGED','EXECUTED','FAILED','EXPIRED','CANCELLED') NOT NULL DEFAULT 'PENDING',
  safety_check_result JSON NULL,
  requested_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  expires_at DATETIME(3) NULL,
  acknowledged_at DATETIME(3) NULL,
  completed_at DATETIME(3) NULL,
  result_message TEXT NULL,
  KEY idx_command_status_time (status, requested_at),
  KEY idx_command_actuator_time (actuator_id, requested_at),
  CONSTRAINT fk_command_actuator FOREIGN KEY (actuator_id) REFERENCES actuators(id),
  CONSTRAINT fk_command_user FOREIGN KEY (requested_by) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB;

-- =========================================================
-- 8. INITIAL REFERENCE DATA
-- =========================================================

INSERT IGNORE INTO roles (name, description) VALUES
  ('ADMIN', 'Full application administration'),
  ('OPERATOR', 'Greenhouse monitoring and approved operational tasks'),
  ('VIEWER', 'Read-only dashboard access');

INSERT IGNORE INTO plants (common_name, scientific_name, description) VALUES
  ('Basil', 'Ocimum basilicum', 'Basil grown in the hydroponic greenhouse'),
  ('Mint', 'Mentha', 'Mint grown in the hydroponic greenhouse');

-- Seed logical device records. Update device_key/firmware details to match
-- the actual deployment before using these IDs in telemetry ingestion.
INSERT IGNORE INTO devices (device_key, name, device_type, location) VALUES
  ('mega-main', 'Arduino Mega Controller', 'MEGA', 'Greenhouse controller'),
  ('esp32-gateway', 'ESP32 MQTT Gateway', 'ESP32', 'Greenhouse network gateway'),
  ('mosquitto-local', 'Mosquitto MQTT Broker', 'MQTT_BROKER', 'Backend host');

-- Seed sensor and actuator inventory only after verifying actual wiring.
-- No automatic actuator control is enabled by these records.
