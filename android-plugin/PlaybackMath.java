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

    static int boundedTime(long milliseconds) {
        return (int) Math.max(0L, Math.min(milliseconds, Integer.MAX_VALUE));
    }

    static int resumePosition(int offset, int duration) {
        // Unknown length is permitted when Plex supplies a valid offset.
        if (offset < 5000) return 0;
        return duration <= 0 || (offset < duration - 5000 && offset < duration * 0.95) ? offset : 0;
    }

    static int resolveResume(int serverOffset, int serverDuration, int serverViewCount, long serverViewedAt,
                             int localOffset, int localDuration, int localViewCount, long savedAt, long now) {
        int server = resumePosition(serverOffset, serverDuration);
        // Prefer newer server activity (e.g. watched on another device). Otherwise
        // use the latest local checkpoint, including a zero tombstone after completion.
        if (savedAt <= 0 || savedAt > now + 10 || now - savedAt > 90L * 86400 ||
                serverViewCount > localViewCount || serverViewedAt > savedAt + 5) return server;
        return resumePosition(localOffset, serverDuration > 0 ? serverDuration : localDuration);
    }

    static String timelinePath(String key, String state, int time, int duration) {
        if (key == null || !key.matches("[0-9]+") || duration <= 0 ||
                !("playing".equals(state) || "paused".equals(state) || "stopped".equals(state) ||
                  "buffering".equals(state))) return "";
        return "/:/timeline?ratingKey=" + key + "&key=%2Flibrary%2Fmetadata%2F" + key +
                "&identifier=com.plexapp.plugins.library&state=" + state +
                "&time=" + seekTarget(time, 0, duration) + "&duration=" + duration;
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
