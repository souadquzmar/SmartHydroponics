#pragma once

#if __has_include("config.local.h")
#include "config.local.h"
#else
#include "config.local.example.h"
#endif

#ifndef WIFI_ENTERPRISE
#define WIFI_ENTERPRISE 1
#endif

#define TOPIC_TELEMETRY     "greenhouse/telemetry"
#define TOPIC_EVENTS        "greenhouse/events"
#define TOPIC_ALERTS        "greenhouse/alerts"
#define TOPIC_STATUS        "greenhouse/system/status"
#define TOPIC_COMMANDS      "greenhouse/commands"
#define TOPIC_COMMAND_REPLY "greenhouse/commands/reply"

#define WIFI_RETRY_INTERVAL 15000UL
#define MQTT_RETRY_INTERVAL 5000UL
