// ===========================================================================
//  20x4 I2C LCD  -  Arduino Mega: SDA = pin 20, SCL = pin 21
//  Library: "LiquidCrystal I2C" (install from the Library Manager)
// ===========================================================================
#ifndef LCD_DISPLAY_H
#define LCD_DISPLAY_H

#include <Arduino.h>

struct LcdData {
  float ph, tds, waterTemp, humidity;
  bool pumpOn, airPumpOn, heaterOn, fanOn, lightOn;
  const char* dose;   // "pH+", "pH-", "NUT" or "---"
};

void initLCD();
void updateLCD(const LcdData &d);   // call every loop(), non-blocking timer

#endif