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
        expect(PlaybackMath.resumePosition(23000, 100000) == 23000, "valid resume");
        expect(PlaybackMath.resumePosition(4999, 100000) == 0, "short viewing");
        expect(PlaybackMath.resumePosition(95000, 100000) == 0, "finished title");
        expect(PlaybackMath.resumePosition(30000, 0) == 30000, "unknown duration");
        expect(PlaybackMath.boundedTime(Long.MAX_VALUE) == Integer.MAX_VALUE, "bounded long");
        expect(PlaybackMath.timelinePath("12","playing",110000,100000).equals(
            "/:/timeline?ratingKey=12&key=%2Flibrary%2Fmetadata%2F12&identifier=com.plexapp.plugins.library&state=playing&time=100000&duration=100000"), "timeline path");
        expect(PlaybackMath.timelinePath("12&bad=1","playing",2,3).isEmpty(), "reject injected key");
        expect(PlaybackMath.timelinePath("12","bad",2,3).isEmpty(), "reject invalid state");
        expect(PlaybackMath.timelinePath("12","stopped",2,0).isEmpty(), "reject unknown duration");
        expect(PlaybackMath.resolveResume(0,100000,0,0,18000,100000,0,1000,1001)==18000, "local fallback");
        expect(PlaybackMath.resolveResume(40000,100000,0,1200,18000,100000,0,1000,1201)==40000, "newer Plex progress wins");
        expect(PlaybackMath.resolveResume(0,100000,1,1200,18000,100000,0,1000,1201)==0, "newer watched state wins");
        expect(PlaybackMath.resolveResume(40000,100000,0,900,0,100000,0,1000,1001)==0, "completed local tombstone suppresses stale progress");
        expect(PlaybackMath.resolveResume(0,100000,0,0,18000,100000,0,1000,10000000)==0, "old checkpoint expires");
        System.out.println("RETRO_RENTAL_PLAYBACK_MATH_OK");
    }
}
