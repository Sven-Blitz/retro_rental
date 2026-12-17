package com.svenblitz.retrorental;

import java.util.Locale;

/** Seek arithmetic is kept independent of Android so it can be tested in CI. */
final class PlaybackMath {
    private PlaybackMath() {}

    static int seekTarget(int positionMs, int deltaMs, int durationMs) {
        if (durationMs <= 0) return 0;
        long requested = (long) positionMs + deltaMs;
        return (int) Math.max(0L, Math.min(requested, (long) durationMs));
    }

    static String timeLabel(int milliseconds) {
        long seconds = Math.max(0, milliseconds) / 1000L;
        long hours = seconds / 3600;
        long minutes = seconds / 60 % 60;
        long remainder = seconds % 60;
        if (hours > 0) return String.format(Locale.ROOT, "%d:%02d:%02d", hours, minutes, remainder);
        return String.format(Locale.ROOT, "%d:%02d", minutes, remainder);
    }
}
