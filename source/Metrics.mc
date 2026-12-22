import Toybox.ActivityMonitor;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Weather;

// Null-safe readers for the metrics the face already showed (AGENTS.md
// rule 4). Every reader returns a display string, using NO_DATA when the
// value is missing; none of them throws. The full field registry is M3.
module Metrics {

    const NO_DATA = "--";

    // Field ids for the six slots. Stable small integers: never renumber
    // (they become saved settings in M4).
    enum {
        F_STEPS = 1,
        F_FLOORS = 2,
        F_ACTIVE_MIN = 3,
        F_BATTERY = 4,
        F_TEMPERATURE = 5,
        F_NOTIFICATIONS = 6
    }

    function text(id as Number) as String {
        switch (id) {
            case F_STEPS:
                return steps();
            case F_FLOORS:
                return floors();
            case F_ACTIVE_MIN:
                return activeMinutes();
            case F_BATTERY:
                return battery();
            case F_TEMPERATURE:
                return temperature();
            case F_NOTIFICATIONS:
                return notifications();
        }
        return NO_DATA;
    }

    function steps() as String {
        var info = ActivityMonitor.getInfo();
        if (info != null && info.steps != null) {
            return (info.steps as Number).format("%d");
        }
        return NO_DATA;
    }

    function floors() as String {
        var info = ActivityMonitor.getInfo();
        if (info != null && (info has :floorsClimbed) && info.floorsClimbed != null) {
            return (info.floorsClimbed as Number).format("%d");
        }
        return NO_DATA;
    }

    // Weekly intensity minutes, as the original face showed.
    function activeMinutes() as String {
        var info = ActivityMonitor.getInfo();
        if (info != null && (info has :activeMinutesWeek) && info.activeMinutesWeek != null) {
            var total = (info.activeMinutesWeek as ActivityMonitor.ActiveMinutes).total;
            if (total != null) {
                return total.format("%d");
            }
        }
        return NO_DATA;
    }

    // Battery level 0-100, or -1 when unknown.
    function batteryLevel() as Number {
        var stats = System.getSystemStats();
        if (stats != null && stats.battery != null) {
            return (stats.battery + 0.5).toNumber();
        }
        return -1;
    }

    function battery() as String {
        var b = batteryLevel();
        return b < 0 ? NO_DATA : b.format("%d") + "%";
    }

    // Current temperature in the user's unit (F-D5). Weather reports Celsius.
    function temperature() as String {
        var cond = Weather.getCurrentConditions();
        if (cond == null || cond.temperature == null) {
            return NO_DATA + "°";
        }
        var t = (cond.temperature as Numeric).toFloat();
        var settings = System.getDeviceSettings();
        if (settings.temperatureUnits == System.UNIT_STATUTE) {
            t = t * 9.0 / 5.0 + 32.0;
        }
        return Math.round(t).toNumber().format("%d") + "°";
    }

    function notificationCount() as Number {
        var n = System.getDeviceSettings().notificationCount;
        return n == null ? 0 : n;
    }

    function notifications() as String {
        return notificationCount().format("%d");
    }
}
