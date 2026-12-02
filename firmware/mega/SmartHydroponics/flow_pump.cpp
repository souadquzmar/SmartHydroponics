#include "flow_pump.h"

namespace {
constexpr byte FLOW_SENSOR_PIN = 2;
constexpr byte PUMP_RELAY_PIN = 5;
constexpr byte AIR_PUMP_RELAY_PIN = 22;   // CHECK: must be a free pin on your Mega
constexpr float CALIBRATION_FACTOR = 41.42f; // pulses per liter: calibrate for your sensor
constexpr float MINIMUM_FLOW_LPM = 0.50f;
constexpr unsigned long SAMPLE_INTERVAL_MS = 1000UL;
constexpr unsigned long STARTUP_GRACE_MS = 30000UL;
constexpr unsigned long RESTART_DELAY_MS = 60000UL;   // retry delay after a FLOW fault
constexpr byte RELAY_ON = LOW;
constexpr byte RELAY_OFF = HIGH;

// ---- Pump timing schedule (24 h cycle, starts at power-up) ----
constexpr unsigned long MINUTE_MS = 60000UL;
constexpr unsigned long HOUR_MS = 60UL * MINUTE_MS;
constexpr unsigned long PERIOD_MS = 12UL * HOUR_MS;
constexpr unsigned long CYCLE_MS = 2UL * PERIOD_MS;
constexpr unsigned long PERIOD1_ON_MS = 15UL * MINUTE_MS;  // first 12 h : 15 min ON / 45 min OFF
constexpr unsigned long PERIOD2_ON_MS = 7UL * MINUTE_MS;   // second 12 h: 7 min ON / 53 min OFF

volatile unsigned long pulseCount = 0;
bool pumpRunning = false;
bool airPumpRunning = false;
bool flowConfirmed = false;
bool scheduledOn = false;
bool faultHold = false;          // true after a flow fault -> wait RESTART_DELAY_MS
float flowRateLPM = 0.0f;
unsigned long pumpStartTime = 0;
unsigned long pumpStopTime = 0;
unsigned long lastSampleTime = 0;
unsigned long cycleMs = 0;       // position inside the 24 h cycle
unsigned long lastClockTick = 0;

void countPulse() { ++pulseCount; }

// Own clock, so the 24 h cycle stays correct when millis() rolls over (~49.7 days).
void advanceClock(unsigned long now) {
  cycleMs += now - lastClockTick;
  lastClockTick = now;
  while (cycleMs >= CYCLE_MS) cycleMs -= CYCLE_MS;
}

byte currentPeriod() { return cycleMs < PERIOD_MS ? 1 : 2; }

bool scheduleWantsPump() {
  const unsigned long onMs = (currentPeriod() == 1) ? PERIOD1_ON_MS : PERIOD2_ON_MS;
  return (cycleMs % HOUR_MS) < onMs;
}

void setPumps(bool on) {
  // Water pump and air pump always switch together.
  digitalWrite(PUMP_RELAY_PIN, on ? RELAY_ON : RELAY_OFF);
  digitalWrite(AIR_PUMP_RELAY_PIN, on ? RELAY_ON : RELAY_OFF);
  pumpRunning = on;
  airPumpRunning = on;
}

void startPump() {
  // Reset state *before* energizing the circulation pump
  noInterrupts();
  pulseCount = 0;
  interrupts();
  flowRateLPM = 0.0f;
  flowConfirmed = false;
  faultHold = false;
  pumpStartTime = millis();
  lastSampleTime = pumpStartTime;
  setPumps(true);
  Serial.print(F("Water pump + air pump ON (period "));
  Serial.print(currentPeriod());
  Serial.println(F(")"));
}

void stopPump(const __FlashStringHelper *reason, bool fault) {
  setPumps(false);
  flowConfirmed = false;
  flowRateLPM = 0.0f;
  pumpStopTime = millis();
  faultHold = fault;
  Serial.print(F("Water pump + air pump OFF: "));
  Serial.println(reason);
  if (fault) Serial.println(F("Retrying in 60 seconds."));
}
} // namespace

void initFlowPump() {
  pinMode(FLOW_SENSOR_PIN, INPUT_PULLUP);
  digitalWrite(PUMP_RELAY_PIN, RELAY_OFF);
  pinMode(PUMP_RELAY_PIN, OUTPUT);
  digitalWrite(AIR_PUMP_RELAY_PIN, RELAY_OFF);
  pinMode(AIR_PUMP_RELAY_PIN, OUTPUT);
  attachInterrupt(digitalPinToInterrupt(FLOW_SENSOR_PIN), countPulse, FALLING);
  cycleMs = 0;
  lastClockTick = millis();
  scheduledOn = scheduleWantsPump();   // true at power-up (start of period 1)
  startPump();
}

void updateFlowPump() {
  const unsigned long now = millis();
  advanceClock(now);
  scheduledOn = scheduleWantsPump();

  if (!pumpRunning) {
    if (!scheduledOn) return;                                        // OFF part of the hour
    if (faultHold && now - pumpStopTime < RESTART_DELAY_MS) return;  // waiting after a fault
    startPump();
    return;
  }

  // Pump is running: end of the ON window -> normal (non-fault) stop.
  if (!scheduledOn) {
    stopPump(F("Scheduled OFF period"), false);
    return;
  }

  if (now - lastSampleTime < SAMPLE_INTERVAL_MS) return;
  const unsigned long elapsed = now - lastSampleTime;
  lastSampleTime = now;
  noInterrupts();
  const unsigned long pulses = pulseCount;
  pulseCount = 0;
  interrupts();
  flowRateLPM = (pulses * 60000.0f) / (CALIBRATION_FACTOR * elapsed);
  Serial.print(F("Flow: "));
  Serial.print(flowRateLPM, 2);
  Serial.println(F(" L/min"));

  // A reading becomes dosing-safe only after startup grace expires.
  flowConfirmed = (now - pumpStartTime >= STARTUP_GRACE_MS) &&
                  (flowRateLPM >= MINIMUM_FLOW_LPM);
  if (now - pumpStartTime < STARTUP_GRACE_MS) {
    Serial.println(F("Startup grace period..."));
    return;
  }
  if (!flowConfirmed) {
    stopPump(pulses == 0 ? F("No water flow detected")
                         : F("Water flow below 0.5 L/min"), true);
  } else {
    Serial.println(F("Flow normal - pump continues running."));
  }
}

float getFlowRateLPM() { return flowRateLPM; }
bool isPumpRunning() { return pumpRunning; }
bool isFlowConfirmedForDosing() { return pumpRunning && flowConfirmed; }
bool isAirPumpRunning() { return airPumpRunning; }
bool isPumpScheduledOn() { return scheduledOn; }
byte getSchedulePeriod() { return currentPeriod(); }
