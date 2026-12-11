package com.ziran.modules;

import java.time.Instant;
import java.util.TimeZone;

public final class ChestReminderCalendar {
    private static long at(String time) {
        return Instant.parse(time).toEpochMilli();
    }

    private static void next(String expected, String now, String zone, int hour, int minute,
                             String available, int opened) {
        long answer = DailyAlarms.next(at(now), TimeZone.getTimeZone(zone), hour, minute,
                                      available == null ? 0 : at(available), opened);
        if (answer != at(expected)) {
            throw new AssertionError("Expected " + expected + ", got " + Instant.ofEpochMilli(answer));
        }
    }

    public static void main(String[] args) {
        next("2026-12-11T22:00:00Z", "2026-12-11T20:00:00Z", "America/Asuncion", 19, 0, null, 0);
        next("2026-12-12T22:00:00Z", "2026-12-11T20:00:00Z", "America/Asuncion", 19, 0, null, 20261211);
        next("2026-12-12T22:00:00Z", "2026-12-11T21:00:00Z", "America/Asuncion", 19, 0, "2026-12-12T00:00:00Z", 0);
        next("2026-12-30T22:00:00Z", "2026-12-11T20:00:00Z", "America/Asuncion", 19, 0, null, 20261229);
        next("2026-12-12T18:00:00Z", "2026-12-11T23:00:00Z", "Europe/Berlin", 19, 0, null, 20261211);
        next("2026-03-08T07:30:00Z", "2026-03-08T03:00:00Z", "America/New_York", 2, 30, null, 0);
        next("2026-03-09T06:30:00Z", "2026-03-08T08:00:00Z", "America/New_York", 2, 30, null, 20260308);
        next("2026-11-01T06:30:00Z", "2026-11-01T05:00:00Z", "America/New_York", 1, 30, null, 0);
        next("2028-02-29T19:00:00Z", "2028-02-28T22:00:00Z", "UTC", 19, 0, null, 20280228);
        System.out.println("Android daily alarm calendar and manifest passed");
    }
}
