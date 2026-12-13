#include "lcd_display.h"
#include <Wire.h>
#include <LiquidCrystal_I2C.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static constexpr unsigned long LCD_REFRESH_MS = 1000UL;

static LiquidCrystal_I2C *lcd = nullptr;   // created once the address is known

static bool deviceAt(uint8_t address) {
  Wire.beginTransmission(address);
  return Wire.endTransmission() == 0;
}

// AVR printf has no %f, so floats are converted with dtostrf().
static void formatValue(char *out, float v, uint8_t decimals) {
  if (isnan(v) || v <= -100.0f || v > 9999.0f) strcpy(out, "--");  // bad reading
  else dtostrf(v, 1, decimals, out);
}

// Prints exactly 20 characters (space padded), so lcd.clear() is not needed.
static void printRow(uint8_t row, const char *text) {
  char line[21];
  snprintf(line, sizeof(line), "%-20s", text);
  lcd->setCursor(0, row);
  lcd->print(line);
}

static void drawRow(uint8_t row, const LcdData &d) {
  char text[32], a[16], b[16];
  switch (row) {
    case 0:
      formatValue(a, d.ph, 2);
      formatValue(b, d.tds, 0);
      snprintf(text, sizeof(text), "pH:%-5s   TDS:%s", a, b);
      break;
    case 1:
      formatValue(a, d.waterTemp, 1);
      formatValue(b, d.humidity, 0);
      snprintf(text, sizeof(text), "Water:%-5s Hum:%s", a, b);
      break;
    case 2:
      snprintf(text, sizeof(text), "Dose:%s", d.dose);
      break;
    default:
      if (d.pumpOn || d.airPumpOn || d.heaterOn || d.fanOn || d.lightOn) {
        snprintf(text, sizeof(text), "ON:%s%s%s%s%s",
                 d.pumpOn    ? "PMP " : "",
                 d.airPumpOn ? "AIR " : "",
                 d.heaterOn  ? "HT "  : "",
                 d.fanOn     ? "FAN " : "",
                 d.lightOn   ? "LT"   : "");
      } else {
        strcpy(text, "ON:NONE");
      }
  }
  printRow(row, text);
}

void initLCD() {
  Wire.begin();        // SDA = 20, SCL = 21
#if defined(WIRE_HAS_TIMEOUT)
  // Never let an I2C glitch freeze loop() while a pump or heater is ON.
  Wire.setWireTimeout(25000UL, true);
#endif
  // Backpacks normally use 0x27 or 0x3F.
  lcd = new LiquidCrystal_I2C(deviceAt(0x3F) ? 0x3F : 0x27, 20, 4);
  lcd->init();
  lcd->backlight();
  printRow(0, "  Smart Hydroponics");
  printRow(1, "    Starting...");
}

void updateLCD(const LcdData &d) {
  static unsigned long last = 0;
  static uint8_t row = 4;              // 4 = idle
  static const char *lastDose = "---";

  if (row >= 4) {
    if (millis() - last < LCD_REFRESH_MS && strcmp(d.dose, lastDose) == 0) return;
    last = millis();
    lastDose = d.dose;
    row = 0;
  }
  drawRow(row++, d);   // one row per loop() keeps the blocking time short
}