#pragma once
#include <Arduino.h>

void initFlowPump();
void updateFlowPump();
float getFlowRateLPM();
bool isPumpRunning();              // water (circulation) pump is energized
bool isFlowConfirmedForDosing();
bool isAirPumpRunning();           // air pump (always mirrors the water pump)
bool isPumpScheduledOn();          // true while the timer schedule wants the pump ON
byte getSchedulePeriod();          // 1 = first 12 h (15 on / 45 off), 2 = second 12 h (7 on / 53 off)
