
#include "water_heater.h"
#include "ds18b20.h"
#include <Arduino.h>
#include <math.h>

// Relay 1: control relay (switched by the heating logic)
const uint8_t HEATER_RELAY_PIN = 7;
const bool HEATER_RELAY_ACTIVE_LOW = true;

// Relay 2: master cutoff relay (in series with Relay 1)
// Make sure this pin is not used by another module (lighting, fan, pumps...)
const uint8_t MASTER_RELAY_PIN = 13;
const bool MASTER_RELAY_ACTIVE_LOW = true;

// Delay between the two relays when switching, so the master never has to
// make or break the load current.
const unsigned long RELAY_GAP_MS = 50UL;

const float HEATER_TARGET_C = 22.0f;

const unsigned long HEATER_ON_MS = 120000UL;
const unsigned long HEATER_OFF_MS = 30000UL;

static bool heaterOn = false;
static bool cycling = false;
static unsigned long phaseStartedAt = 0;

static void writeRelay(uint8_t pin, bool on, bool activeLow) {
  digitalWrite(pin, (on == activeLow) ? LOW : HIGH);
}

static void setHeater(bool on) {

  // Print only when heater state changes
  if (heaterOn != on) {
    Serial.print("Heater is ");
    Serial.println(on ? "ON" : "OFF");

    if (on) {
      // Close the master first (no load yet), then the control relay
      writeRelay(MASTER_RELAY_PIN, true, MASTER_RELAY_ACTIVE_LOW);
      delay(RELAY_GAP_MS);
      writeRelay(HEATER_RELAY_PIN, true, HEATER_RELAY_ACTIVE_LOW);
    } else {
      // Break the load with the control relay first, then open the master
      writeRelay(HEATER_RELAY_PIN, false, HEATER_RELAY_ACTIVE_LOW);
      delay(RELAY_GAP_MS);
      writeRelay(MASTER_RELAY_PIN, false, MASTER_RELAY_ACTIVE_LOW);
    }
  }

  heaterOn = on;
}

void initWaterHeater() {
  // Set the OFF level on both relays before enabling the outputs
  writeRelay(HEATER_RELAY_PIN, false, HEATER_RELAY_ACTIVE_LOW);
  writeRelay(MASTER_RELAY_PIN, false, MASTER_RELAY_ACTIVE_LOW);
  pinMode(HEATER_RELAY_PIN, OUTPUT);
  pinMode(MASTER_RELAY_PIN, OUTPUT);

  // Force both OFF (no state-change print on first call)
  heaterOn = false;
  writeRelay(HEATER_RELAY_PIN, false, HEATER_RELAY_ACTIVE_LOW);
  writeRelay(MASTER_RELAY_PIN, false, MASTER_RELAY_ACTIVE_LOW);
  cycling = false;

  Serial.println("[WATER HEATER] Initialized - Heater OFF (control + master relays)");
}

void updateWaterHeater() {
  const float temperatureC = getWaterTemperatureC();
  const unsigned long now = millis();

  // Invalid temperature or target reached
  if (isnan(temperatureC) || temperatureC >= HEATER_TARGET_C) {
    setHeater(false);
    cycling = false;
    return;
  }

  // Start heating cycle
  if (!cycling) {
    cycling = true;
    phaseStartedAt = now;
    setHeater(true);
    return;
  }

  // Switch between ON and OFF periods
  if (now - phaseStartedAt >=
      (heaterOn ? HEATER_ON_MS : HEATER_OFF_MS)) {

    phaseStartedAt = now;
    setHeater(!heaterOn);
  }
}

bool isWaterHeaterOn() {
  return heaterOn;
}
