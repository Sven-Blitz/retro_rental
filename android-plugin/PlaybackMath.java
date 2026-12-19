package com.svenblitz.retrorental;

import java.util.Locale;

/** Seek arithmetic is kept independent of Android so it can be tested in CI. */
final class PlaybackMath {
    private PlaybackMath() {}

    private static final java.util.regex.Pattern PLEX_ONLINE_TRAILER = java.util.regex.Pattern.compile(
            "/services/iva/assets/[0-9]{1,18}/video[.]mp4([?](fmt|bitrate)=[0-9]{1,8}(&(fmt|bitrate)=[0-9]{1,8})?)?");

    static boolean validOnlineTrailerPath(String path) {
        return PLEX_ONLINE_TRAILER.matcher(path).matches();
    }

    static boolean sameOrigin(String scheme, String host, int port, String otherScheme, String otherHost, int otherPort) {
        return scheme.equals(otherScheme) && host.equalsIgnoreCase(otherHost) && port == otherPort;
    }

    private static final java.util.regex.Pattern PROVIDER_ID =
            java.util.regex.Pattern.compile("[A-Za-z0-9_-]{1,160}");
    private static final java.util.regex.Pattern PROVIDER_BASE =
            java.util.regex.Pattern.compile("https://(?:\\[[0-9a-fA-F:]+\\]|[A-Za-z0-9.-]+)(?::[0-9]{1,5})?(?:/[A-Za-z0-9._~-]+)*/?");

    static boolean validProviderId(String value) {
        return value != null && PROVIDER_ID.matcher(value).matches();
    }

    static boolean isAlternateProvider(String provider) {
        return "jellyfin".equals(provider) || "emby".equals(provider);
    }

    static String providerVideoUrl(String provider, String server, String itemId, String mediaSourceId) {
        if (!isAlternateProvider(provider) || !validProviderId(itemId) ||
                server == null || server.length() > 1024 || !PROVIDER_BASE.matcher(server).matches() ||
                mediaSourceId == null || (!mediaSourceId.isEmpty() && !validProviderId(mediaSourceId)))
            return "";
        try {
            java.net.URI uri = java.net.URI.create(server);
            if (uri.getHost() == null || uri.getPort() == 0 || uri.getPort() > 65535) return "";
            for (String part : uri.getRawPath().split("/"))
                if (".".equals(part) || "..".equals(part)) return "";
        } catch (IllegalArgumentException ignored) {
            return "";
        }
        String base = server.endsWith("/") ? server.substring(0, server.length() - 1) : server;
        return base + "/Videos/" + itemId + "/stream?Static=true" +
                (mediaSourceId.isEmpty() ? "" : "&MediaSourceId=" + mediaSourceId);
    }

    static String providerAuthorization(String provider, String deviceId, String token) {
        if (!isAlternateProvider(provider) || !validProviderId(deviceId) || !validProviderId(token)) return "";
        boolean jellyfin = "jellyfin".equals(provider);
        String label = jellyfin ? "MediaBrowser" : "Emby";
        return label + " Client=\"Retro Rental\", Device=\"Android\", DeviceId=\"" + deviceId +
                "\", Version=\"0.4\"" + (jellyfin ? ", Token=\"" + token + "\"" : "");
    }

    static int seekTarget(int positionMs, int deltaMs, int durationMs) {
        if (durationMs <= 0) return 0;
        long requested = (long) positionMs + deltaMs;
        return (int) Math.max(0L, Math.min(requested, (long) durationMs));
    }

    static int boundedTime(long milliseconds) {
        return (int) Math.max(0L, Math.min(milliseconds, Integer.MAX_VALUE));
    }

    static int resumePosition(int offset, int duration) {
        // Only explicit completion clears progress. Even a short viewing session
        // or a stop during credits should be resumable.
        if (offset < 1000) return 0;
        return duration <= 0 || offset < duration ? offset : 0;
    }

    static int resolveResume(int serverOffset, int serverDuration, int serverViewCount, long serverViewedAt,
                             int localOffset, int localDuration, int localViewCount, long savedAt, long now) {
        int server = resumePosition(serverOffset, serverDuration);
        if (savedAt <= 0 || savedAt > now + 86400 || now - savedAt > 90L * 86400) return server;
        int local = resumePosition(localOffset, localDuration > 0 ? localDuration : serverDuration);
        // Plex can update lastViewedAt and even viewCount when this same session
        // stops. A zero server offset alone is NOT evidence of completion.
        boolean clearlyNewer = serverViewedAt > savedAt + 120;
        if (clearlyNewer && (server > 0 || serverViewCount > localViewCount)) return server;
        return local;
    }

    static int checkpointPosition(int currentPosition, int confirmedPosition) {
        // A source/renderer can momentarily report zero as it is torn down.
        // Explicit seek-to-zero resets confirmedPosition before calling this.
        return currentPosition > 0 ? currentPosition : Math.max(0, confirmedPosition);
    }

    static boolean validRatingKey(String key) {
        return key != null && key.matches("[1-9][0-9]*");
    }

    static boolean validStreamPath(String path) {
        return path != null && path.matches("/library/streams/[1-9][0-9]*");
    }

    static boolean subtitleMatch(String requestedTitle, String requestedLanguage, String currentTitle,
                                 String currentLanguage, boolean selected, boolean alreadyPresent) {
        boolean sameTitle = requestedTitle != null && !requestedTitle.isEmpty() && requestedTitle.equals(currentTitle);
        boolean sameLanguage = requestedLanguage == null || requestedLanguage.isEmpty() ||
                requestedLanguage.equalsIgnoreCase(currentLanguage);
        return (sameTitle && (!alreadyPresent || selected)) ||
                (!alreadyPresent && selected && sameLanguage);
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
