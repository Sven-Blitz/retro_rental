package com.svenblitz.retrorental;

public final class PlaybackMathTest {
    private static void expect(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }

    public static void main(String[] args) {
        expect(PlaybackMath.seekTarget(16000, -10000, 60000) == 6000, "rewind ten seconds");
        expect(PlaybackMath.seekTarget(16000, 30000, 60000) == 46000, "skip thirty seconds");
        expect(PlaybackMath.seekTarget(2000, -10000, 60000) == 0, "clamp to start");
        expect(PlaybackMath.seekTarget(48000, 30000, 60000) == 60000, "clamp to end");
        expect(PlaybackMath.seekTarget(1000, 30000, -1) == 0, "unknown duration");
        expect(PlaybackMath.seekTarget(Integer.MAX_VALUE - 100, 30000, Integer.MAX_VALUE) == Integer.MAX_VALUE, "no overflow");
        expect(PlaybackMath.timeLabel(0).equals("0:00"), "start");
        expect(PlaybackMath.timeLabel(-1).equals("0:00"), "unknown position");
        expect(PlaybackMath.timeLabel(65000).equals("1:05"), "minute display");
        expect(PlaybackMath.timeLabel(3723000).equals("1:02:03"), "hour display");
        System.out.println("RETRO_RENTAL_PLAYBACK_MATH_OK");
    }
}
