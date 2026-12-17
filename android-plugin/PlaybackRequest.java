package com.svenblitz.retrorental;

import android.net.Uri;
import androidx.media3.common.MediaItem;
import androidx.media3.common.MimeTypes;
import org.json.JSONArray;
import org.json.JSONObject;
import java.util.ArrayList;
import java.util.List;

/** Immutable playback intent derived from live Plex metadata. Credentials are separate. */
final class PlaybackRequest {
    final String server, ratingKey, title, clientId, scope;
    final Uri uri;
    final int resumeMs, durationMs, viewCount;
    final long viewedAt;
    final boolean enableSubtitles;
    final List<MediaItem.SubtitleConfiguration> subtitles;

    private PlaybackRequest(String server, Uri uri, String title, String ratingKey,
                            String clientId, int resumeMs, int durationMs, String scope, int viewCount, long viewedAt, boolean enableSubtitles,
                            List<MediaItem.SubtitleConfiguration> subtitles) {
        this.server = server; this.uri = uri; this.title = title; this.ratingKey = ratingKey;
        this.clientId = clientId; this.resumeMs = resumeMs; this.durationMs = durationMs;
        this.subtitles = subtitles; this.scope = scope; this.viewCount = viewCount;
        this.viewedAt = viewedAt; this.enableSubtitles = enableSubtitles;
    }

    static PlaybackRequest direct(String url, String title) {
        Uri uri = Uri.parse(url);
        if (!http(uri)) return null;
        return new PlaybackRequest("", uri, title, "", "", 0, 0, "", 0, 0, false, new ArrayList<>());
    }

    static PlaybackRequest parse(String server, String clientId, String payload) throws Exception {
        if (server == null || payload == null) return null;
        Uri base = Uri.parse(server);
        if (!http(base) || base.getQuery() != null || base.getFragment() != null ||
                base.getUserInfo() != null) return null;
        if (server.endsWith("/")) server = server.substring(0, server.length()-1);
        JSONObject data = new JSONObject(payload);
        String path = data.optString("path");
        if (!safePath(path, "/library/parts/")) return null;
        String ratingKey = data.optString("rating_key");
        if (!ratingKey.matches("[0-9]+") || clientId == null || !clientId.matches("[a-fA-F0-9]{32}"))
            ratingKey = "";
        int duration = PlaybackMath.boundedTime(data.optLong("duration_ms"));
        int resume = ratingKey.isEmpty() ? 0 : PlaybackMath.resumePosition(
                PlaybackMath.boundedTime(data.optLong("resume_ms")), duration);
        boolean enableSubtitles = false;
        List<MediaItem.SubtitleConfiguration> subtitles = new ArrayList<>();
        JSONArray streams = data.optJSONArray("subtitles");
        if (streams != null) {
            for (int i=0; i<streams.length(); i++) {
                JSONObject stream = streams.optJSONObject(i);
                if (stream == null) continue;
                String subPath = stream.optString("path");
                if (!safePath(subPath, "/library/streams/")) continue;
                String mime;
                switch (stream.optString("codec")) {
                    case "srt": case "subrip": mime = MimeTypes.APPLICATION_SUBRIP; break;
                    case "vtt": case "webvtt": mime = MimeTypes.TEXT_VTT; break;
                    case "ass": case "ssa": mime = MimeTypes.TEXT_SSA; break;
                    default: continue;
                }
                MediaItem.SubtitleConfiguration.Builder builder =
                        new MediaItem.SubtitleConfiguration.Builder(Uri.parse(server + subPath))
                                .setMimeType(mime);
                String language = stream.optString("language");
                String label = stream.optString("label");
                if (!language.isEmpty()) builder.setLanguage(language);
                if (!label.isEmpty()) builder.setLabel(label);
                if (stream.optBoolean("selected", false)) {
                    builder.setSelectionFlags(androidx.media3.common.C.SELECTION_FLAG_DEFAULT);
                    enableSubtitles = true;
                }
                subtitles.add(builder.build());
            }
        }
        return new PlaybackRequest(server, Uri.parse(server + path),
                data.optString("title", "Retro Rental"), ratingKey, clientId, resume, duration,
                data.optString("scope"), data.optInt("view_count"), data.optLong("viewed_at"),
                enableSubtitles, subtitles);
    }

    private static boolean http(Uri uri) {
        return uri != null && uri.getHost() != null &&
                ("http".equals(uri.getScheme()) || "https".equals(uri.getScheme()));
    }

    private static boolean safePath(String path, String prefix) {
        if (!path.startsWith(prefix) || path.length() <= prefix.length()) return false;
        if ("/library/streams/".equals(prefix))
            return path.substring(prefix.length()).matches("[1-9][0-9]*");
        String lowered = path.toLowerCase(java.util.Locale.ROOT);
        for (String encoded : new String[]{"%2e", "%2f", "%5c", "%3f", "%23", "%0d", "%0a", "%25"})
            if (lowered.contains(encoded)) return false;
        String decoded = Uri.decode(path);
        return !decoded.contains("..") && !decoded.contains("?") && !decoded.contains("#") &&
                !decoded.contains("\\") && !decoded.contains("\r") && !decoded.contains("\n");
    }

    MediaItem mediaItem() {
        return new MediaItem.Builder().setUri(uri).setSubtitleConfigurations(subtitles).build();
    }
}
