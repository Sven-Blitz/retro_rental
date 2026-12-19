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
        expect(PlaybackMath.resumePosition(999, 100000) == 0, "short viewing");
        expect(PlaybackMath.resumePosition(95000, 100000) == 95000, "stopping during credits retains position");
        expect(PlaybackMath.resumePosition(100000, 100000) == 0, "completed title clears position");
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
        expect(PlaybackMath.resolveResume(0,100000,1,1010,18000,100000,0,1000,1011)==18000, "same-session Plex stop cannot erase checkpoint");
        expect(PlaybackMath.resolveResume(0,100000,0,2000,18000,100000,0,1000,2001)==18000, "server zero without completion cannot erase checkpoint");
        expect(PlaybackMath.resolveResume(0,0,0,0,2500,0,0,1000,1001)==2500, "unknown duration local checkpoint");
        expect(PlaybackMath.checkpointPosition(0, 23000) == 23000, "transient zero during exit keeps confirmed position");
        expect(PlaybackMath.checkpointPosition(0, 0) == 0, "explicit restart or seek to zero");
        expect(PlaybackMath.checkpointPosition(25000, 23000) == 25000, "last actual position");
        expect(PlaybackMath.validStreamPath("/library/streams/123") && !PlaybackMath.validStreamPath("/library/streams/%31") && !PlaybackMath.validStreamPath("https://evil.invalid/library/streams/1"), "strict subtitle path");
        expect(PlaybackMath.subtitleMatch("Release A","eng","Release A","eng",false,false), "new matching subtitle");
        expect(!PlaybackMath.subtitleMatch("Release A","eng","Unrelated","eng",false,false), "unrelated subtitle rejected");
        expect(!PlaybackMath.subtitleMatch("Release A","eng","Release A","eng",false,true), "old unselected stream not mistaken for new attachment");
        expect(PlaybackMath.subtitleMatch("Release A","eng","", "eng", true, false), "new selected matching language");
        expect(PlaybackMath.validOnlineTrailerPath("/services/iva/assets/419842/video.mp4?fmt=4&bitrate=2500"), "Plex online trailer path");
        expect(!PlaybackMath.validOnlineTrailerPath("/services/iva/assets/419842/video.mp4?redirect=https://example.com"), "reject trailer query injection");
        expect(!PlaybackMath.validOnlineTrailerPath("/services/iva/assets/../video.mp4") &&
               !PlaybackMath.validOnlineTrailerPath("https://example.com/services/iva/assets/42/video.mp4"), "no arbitrary provider paths");
        expect(PlaybackMath.sameOrigin("https", "plex.example", 32400, "https", "PLEX.example", 32400), "same Plex origin");
        expect(!PlaybackMath.sameOrigin("http", "plex.example", 32400, "https", "plex.example", 32400) &&
               !PlaybackMath.sameOrigin("https", "plex.example", 32400, "https", "plex.example", 443) &&
               !PlaybackMath.sameOrigin("https", "plex.example", 32400, "https", "plex.example.net", 32400), "no credentials across scheme, port, or host changes");
        expect(PlaybackMath.providerVideoUrl("jellyfin", "https://media.example:8920/jellyfin/",
                "391e3802a06d4db0802e7a7f7015060d", "source-a").equals(
                "https://media.example:8920/jellyfin/Videos/391e3802a06d4db0802e7a7f7015060d/stream?Static=true&MediaSourceId=source-a"),
                "Jellyfin direct media with prefix and chosen source");
        expect(PlaybackMath.providerVideoUrl("emby", "https://media.example/emby", "42", "").equals(
                "https://media.example/emby/Videos/42/stream?Static=true"), "Emby direct media");
        expect(PlaybackMath.providerVideoUrl("jellyfin", "https://[2001:db8::2]:8920", "episode", "").equals(
                "https://[2001:db8::2]:8920/Videos/episode/stream?Static=true"), "IPv6 HTTPS provider");
        for (String invalid : new String[]{"http://media.example", "https://u@media.example",
                "https://media.example/?next=https://evil.example", "https://media.example/./emby",
                "https://media.example/../emby", "https://media.example/%2e%2e/emby", "https://media.example//emby",
                "https://media.example/emby#fragment", "https://media.example:0", "https://media.example:65536"}) {
            expect(PlaybackMath.providerVideoUrl("emby", invalid, "42", "").isEmpty(), "invalid provider base");
        }
        expect(PlaybackMath.providerVideoUrl("emby", "https://media.example", "../41", "").isEmpty(), "reject injected item path");
        expect(PlaybackMath.providerVideoUrl("emby", "https://media.example", "42", "x&Static=false").isEmpty(), "reject injected query");
        expect(PlaybackMath.providerVideoUrl("plex", "https://media.example", "42", "").isEmpty(), "existing Plex route remains separate");
        expect(PlaybackMath.providerAuthorization("jellyfin", "device_ab", "token-ab").equals(
                "MediaBrowser Client=\"Retro Rental\", Device=\"Android\", DeviceId=\"device_ab\", Version=\"0.4\", Token=\"token-ab\""),
                "authorization identifies Jellyfin without adding token to URL");
        expect(PlaybackMath.providerAuthorization("emby", "device_ab", "token-ab").equals(
                "Emby Client=\"Retro Rental\", Device=\"Android\", DeviceId=\"device_ab\", Version=\"0.4\""),
                "Emby token stays in separate header");
        expect(PlaybackMath.providerAuthorization("emby", "bad.device", "token").isEmpty() &&
               PlaybackMath.providerAuthorization("jellyfin", "device", "quoted\"token").isEmpty(), "no injected header values");
        System.out.println("RETRO_RENTAL_PLAYBACK_MATH_OK");
    }
}
