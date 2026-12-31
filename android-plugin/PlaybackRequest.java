package com.svenblitz.retrorental;

import android.net.Uri;
import androidx.media3.common.MediaItem;
import androidx.media3.common.MimeTypes;
import org.json.JSONArray;
import org.json.JSONObject;
import java.util.ArrayList;
import java.util.List;

/** Immutable playback intent. Credentials are separate. */
final class PlaybackRequest {
    final String server, ratingKey, title, clientId, scope, resumeMode, partPath, provider;
    final Uri uri;
    final int resumeMs, durationMs, viewCount, previewMs;
    final long viewedAt;
    final boolean enableSubtitles, autoplay, isTrailer, isAudio, isAudiobook;
    final String quality, audioLanguage, subtitleLanguage, subtitleSize, subtitleColor, subtitlePosition, nextKey, previousKey;
    final int mediaIndex, partIndex;
    final List<Marker> markers = new ArrayList<>();
    static final class Marker {
        final String type; final int start, end;
        Marker(String type, int start, int end) { this.type = type; this.start = start; this.end = end; }
    }
    final List<MediaItem.SubtitleConfiguration> subtitles;

    private PlaybackRequest(String provider, String server, Uri uri, String title, String ratingKey,
                            String clientId, int resumeMs, int durationMs, String scope, int viewCount, long viewedAt, boolean enableSubtitles,
                            List<MediaItem.SubtitleConfiguration> subtitles, String resumeMode, int previewMs, String partPath, JSONObject options) {
        this.provider = provider; this.server = server; this.uri = uri; this.title = title; this.ratingKey = ratingKey;
        this.clientId = clientId; this.resumeMs = resumeMs; this.durationMs = durationMs;
        this.subtitles = subtitles; this.scope = scope; this.viewCount = viewCount;
        this.viewedAt = viewedAt; this.enableSubtitles = enableSubtitles;
        this.resumeMode = resumeMode; this.previewMs = previewMs; this.partPath = partPath;
        this.isTrailer = options.optBoolean("is_trailer", false);
        this.isAudio = !isTrailer && options.optBoolean("is_audio", false);
        this.isAudiobook = isAudio && "audiobook".equals(options.optString("audio_category"));
        this.quality = (isTrailer || isAudio) ? "direct" : allowed(options.optString("quality"), "auto", "auto", "direct", "1080p", "720p", "480p");
        this.audioLanguage = language(options.optString("audio_language"));
        this.subtitleLanguage = allowed(options.optString("subtitle_language"), "automatic", "off", "automatic", "en", "es", "fr", "de", "ja");
        this.subtitleSize = allowed(options.optString("subtitle_size"), "normal", "small", "normal", "large");
        this.subtitleColor = allowed(options.optString("subtitle_color"), "white", "white", "yellow");
        this.subtitlePosition = allowed(options.optString("subtitle_position"), "lower", "lower", "raised");
        this.autoplay = !isTrailer && options.optBoolean("autoplay", false);
        this.mediaIndex = Math.max(0, Math.min(100, options.optInt("media_index")));
        this.partIndex = Math.max(0, Math.min(100, options.optInt("part_index")));
        this.nextKey = PlaybackMath.validRatingKey(options.optString("next_key")) ? options.optString("next_key") : "";
        this.previousKey = PlaybackMath.validRatingKey(options.optString("previous_key")) ? options.optString("previous_key") : "";
        JSONArray input = options.optJSONArray("markers");
        if (input != null) for (int i=0; i<input.length() && markers.size()<50; i++) {
            JSONObject marker = input.optJSONObject(i);
            if (marker == null) continue;
            String type = marker.optString("type");
            int start = PlaybackMath.boundedTime(marker.optLong("startTimeOffset", -1));
            int end = PlaybackMath.boundedTime(marker.optLong("endTimeOffset", -1));
            if (("intro".equals(type) || "credits".equals(type)) && end > start && (durationMs <= 0 || end <= durationMs))
                markers.add(new Marker(type, start, end));
        }
    }

    static PlaybackRequest direct(String url, String title) {
        Uri uri = Uri.parse(url);
        if (!http(uri)) return null;
        return new PlaybackRequest("plex", "", uri, title, "", "", 0, 0, "", 0, 0, false, new ArrayList<>(), "auto", 0, "", new JSONObject());
    }

    static PlaybackRequest parse(String server, String clientId, String payload) throws Exception {
        if (server == null || payload == null) return null;
        Uri base = Uri.parse(server);
        if (!http(base) || base.getQuery() != null || base.getFragment() != null ||
                base.getUserInfo() != null) return null;
        if (server.endsWith("/")) server = server.substring(0, server.length()-1);
        JSONObject data = new JSONObject(payload);
        String path = data.optString("path");
        boolean trailer = data.optBoolean("is_trailer", false);
        if (!safePath(path, "/library/parts/") && !(trailer && PlaybackMath.validOnlineTrailerPath(path))) return null;
        String ratingKey = trailer ? "" : data.optString("rating_key");
        if (!PlaybackMath.validRatingKey(ratingKey)) ratingKey = "";
        // Client identification is required only for the remote timeline, not
        // the local bookmark or subtitle search.
        if (clientId == null || !clientId.matches("[a-fA-F0-9]{32}")) clientId = "";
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
        return new PlaybackRequest("plex", server, Uri.parse(server + path),
                data.optString("title", "Retro Rental"), ratingKey, clientId, resume, duration,
                data.optString("scope"), data.optInt("view_count"), data.optLong("viewed_at"),
                enableSubtitles, subtitles, data.optString("resume_mode", "auto"),
                PlaybackMath.boundedTime(data.optLong("preview_ms")), path, data);
    }

    static PlaybackRequest providerDirect(String provider, String server, String clientId, String payload) throws Exception {
        if (!PlaybackMath.validProviderId(clientId) || payload == null || payload.length() > 8192) return null;
        JSONObject data = new JSONObject(payload);
        String videoUrl = PlaybackMath.providerVideoUrl(provider, server, data.optString("item_id"),
                data.optString("media_source_id"));
        if (videoUrl.isEmpty()) return null;
        int duration = PlaybackMath.boundedTime(data.optLong("duration_ms"));
        int resume = PlaybackMath.resumePosition(PlaybackMath.boundedTime(data.optLong("resume_ms")), duration);
        String resumeMode = allowed(data.optString("resume_mode"), "auto", "auto", "restart", "resume");
        String title = data.optString("title", "Retro Rental");
        // Empty Plex identifiers deliberately disable Plex progress, checkpoint
        // writes, subtitle search, navigation, and the transcode fallback.
        return new PlaybackRequest(provider, server, Uri.parse(videoUrl),
                title, "", clientId, resume, duration, "", 0, 0, false,
                new ArrayList<>(), resumeMode, 0, "", new JSONObject());
    }

    /** Bundled demo media only. No caller-supplied paths, credentials or server URLs. */
    static PlaybackRequest demo(android.content.Context context, String payload) throws Exception {
        if (context == null || payload == null || payload.length() > 4096) return null;
        JSONObject options = new JSONObject(payload);
        String key = options.optString("rating_key");
        String resource;
        String title;
        long durationMs;
        boolean captioned = false;
        switch (key) {
            case "900001": resource = "rr_demo1"; title = "A Night at Retro Rentals"; durationMs = 60000; captioned = true; break;
            case "900014": resource = "rr_classic_13"; title = "One Week"; durationMs = 1466000; break;
            case "900046": resource = "rr_classic_45"; title = "Frankenstein"; durationMs = 726000; break;
            case "900076": resource = "rr_classic_75"; title = "The Great Train Robbery"; durationMs = 711000; break;
            case "900086": resource = "rr_classic_85"; title = "The Enchanted Drawing"; durationMs = 89000; break;
            case "900087": resource = "rr_classic_86"; title = "Humorous Phases of Funny Faces"; durationMs = 180000; break;
            default: return null;
        }
        int video = context.getResources().getIdentifier(resource, "raw", context.getPackageName());
        if (video == 0) return null;
        List<MediaItem.SubtitleConfiguration> subtitles = new ArrayList<>();
        if (captioned) {
            int captions = context.getResources().getIdentifier("rr_demo1_captions", "raw", context.getPackageName());
            if (captions == 0) return null;
            subtitles.add(new MediaItem.SubtitleConfiguration.Builder(Uri.parse("rawresource:///" + captions))
                    .setMimeType(MimeTypes.APPLICATION_SUBRIP).setLanguage("en").setLabel("English demo captions").build());
        }
        JSONObject safe = new JSONObject();
        safe.put("quality", "direct");
        for (String option : new String[]{"subtitle_language","subtitle_size","subtitle_color","subtitle_position"})
            safe.put(option, options.optString(option));
        return new PlaybackRequest("demo", "", Uri.parse("rawresource:///" + video), title, key, "", 0,
                durationMs, "c1436d65e6feeb3b629b9bf97d1346272b0da1797a3ea2528c4ede21782862a0", 0, 0, false, subtitles,
                allowed(options.optString("resume_mode"), "auto", "auto", "restart", "resume"),
                PlaybackMath.boundedTime(options.optLong("preview_ms")), "", safe);
    }

    boolean isDemo() { return "demo".equals(provider); }

    boolean isAlternateProvider() { return PlaybackMath.isAlternateProvider(provider); }

    private static String allowed(String value, String fallback, String... allowed) {
        for (String candidate : allowed) if (candidate.equals(value)) return value;
        return fallback;
    }
    private static String language(String value) {
        return value.matches("[a-z]{2}") ? value : "";
    }
    boolean canTranscode() { return !isAudio && !ratingKey.isEmpty() && !server.isEmpty() && !clientId.isEmpty(); }
    Uri transcodeUri(String quality, String session) {
        String resolution = "1920x1080", bitrate = "8000";
        if ("720p".equals(quality)) { resolution = "1280x720"; bitrate = "4000"; }
        if ("480p".equals(quality)) { resolution = "854x480"; bitrate = "2000"; }
        return Uri.parse(server + "/video/:/transcode/universal/start.m3u8").buildUpon()
                .appendQueryParameter("path", "/library/metadata/" + ratingKey)
                .appendQueryParameter("mediaIndex", String.valueOf(mediaIndex))
                .appendQueryParameter("partIndex", String.valueOf(partIndex))
                .appendQueryParameter("protocol", "hls").appendQueryParameter("directPlay", "0")
                .appendQueryParameter("directStream", "1").appendQueryParameter("videoResolution", resolution)
                .appendQueryParameter("maxVideoBitrate", bitrate).appendQueryParameter("videoQuality", "75")
                .appendQueryParameter("session", session).build();
    }

    private static boolean http(Uri uri) {
        return uri != null && uri.getHost() != null &&
                "https".equals(uri.getScheme());
    }

    static boolean safePath(String path, String prefix) {
        if (!path.startsWith(prefix) || path.length() <= prefix.length()) return false;
        if ("/library/streams/".equals(prefix))
            return PlaybackMath.validStreamPath(path);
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

/** Same-server Plex on-demand subtitle search. All I/O runs on a player's worker thread. */
final class PlexSubtitleSearch {
    private final PlaybackRequest request;
    private final String token;
    private static final int MAX_RESPONSE = 2 * 1024 * 1024;

    PlexSubtitleSearch(PlaybackRequest request, String token) {
        this.request = request;
        this.token = token;
    }

    boolean available() {
        return PlaybackMath.validRatingKey(request.ratingKey) && !request.partPath.isEmpty() &&
                !request.server.isEmpty();
    }

    static final class Match {
        final String path, codec, language, release, label;
        final boolean selected;
        Match(JSONObject stream) {
            path = stream.optString("key");
            codec = stream.optString("codec").toLowerCase(java.util.Locale.ROOT);
            language = stream.optString("languageCode", stream.optString("languageTag"));
            release = stream.optString("title");
            label = stream.optString("displayTitle", stream.optString("language", "Subtitle"));
            String selectedValue = stream.optString("selected");
            selected = "true".equalsIgnoreCase(selectedValue) || "1".equals(selectedValue) ||
                    "1.0".equals(selectedValue);
        }
        boolean valid() { return PlaybackMath.validStreamPath(path) && mime() != null; }
        String caption() {
            String name = release.trim().isEmpty() ? label : release;
            if (name.trim().isEmpty()) name = "Subtitle";
            return (name.length() > 110 ? name.substring(0, 110) + "…" : name) +
                    " • " + codec.toUpperCase(java.util.Locale.ROOT);
        }
        String trackLabel() {
            return (label.isEmpty() ? "Downloaded subtitle" : label) + " • Online";
        }
        String mime() {
            switch (codec) {
                case "srt": case "subrip": return MimeTypes.APPLICATION_SUBRIP;
                case "vtt": case "webvtt": return MimeTypes.TEXT_VTT;
                case "ass": case "ssa": return MimeTypes.TEXT_SSA;
                default: return null;
            }
        }
        MediaItem.SubtitleConfiguration configuration(String server) {
            MediaItem.SubtitleConfiguration.Builder builder =
                    new MediaItem.SubtitleConfiguration.Builder(Uri.parse(server + path))
                            .setMimeType(mime()).setLabel(trackLabel())
                            .setSelectionFlags(androidx.media3.common.C.SELECTION_FLAG_DEFAULT);
            if (!language.isEmpty()) builder.setLanguage(language);
            return builder.build();
        }
    }

    private JSONObject call(String path, String method) throws Exception {
        if (Thread.currentThread().isInterrupted()) throw new InterruptedException();
        java.net.HttpURLConnection c = (java.net.HttpURLConnection) new java.net.URL(request.server + path).openConnection();
        try {
            c.setInstanceFollowRedirects(false);
            c.setConnectTimeout(5000);
            c.setReadTimeout(5000);
            c.setRequestMethod(method);
            c.setRequestProperty("Accept", "application/json");
            c.setRequestProperty("X-Plex-Token", token);
            c.setRequestProperty("X-Plex-Product", "Retro Rental");
            if (!request.clientId.isEmpty()) c.setRequestProperty("X-Plex-Client-Identifier", request.clientId);
            int status = c.getResponseCode();
            if (status < 200 || status >= 300) throw new java.io.IOException("Plex HTTP " + status);
            if ("PUT".equals(method)) return new JSONObject();
            try (java.io.InputStream input = c.getInputStream();
                 java.io.ByteArrayOutputStream output = new java.io.ByteArrayOutputStream()) {
                byte[] buffer = new byte[8192];
                int count;
                while ((count = input.read(buffer)) != -1) {
                    if (Thread.currentThread().isInterrupted()) throw new InterruptedException();
                    if (output.size() + count > MAX_RESPONSE) throw new java.io.IOException("Response too large");
                    output.write(buffer, 0, count);
                }
                JSONObject json = new JSONObject(new String(output.toByteArray(), java.nio.charset.StandardCharsets.UTF_8));
                JSONObject container = json.optJSONObject("MediaContainer");
                if (container == null) throw new java.io.IOException("Missing Plex response");
                return container;
            }
        } finally {
            c.disconnect();
        }
    }

    private String metadataPath() {
        if (!available()) throw new IllegalStateException("No title metadata");
        return "/library/metadata/" + request.ratingKey;
    }

    private static List<Match> parseStreams(JSONObject part, int max) {
        List<Match> matches = new ArrayList<>();
        java.util.HashSet<String> seen = new java.util.HashSet<>();
        JSONArray streams = part.optJSONArray("Stream");
        if (streams != null) for (int i=0; i<streams.length() && matches.size()<max; i++) {
            JSONObject stream = streams.optJSONObject(i);
            if (stream == null || stream.optInt("streamType", 3) != 3) continue;
            Match match = new Match(stream);
            if (match.valid() && seen.add(match.path)) matches.add(match);
        }
        return matches;
    }

    List<Match> search(String language) throws Exception {
        if (language == null || !language.matches("[a-z]{2}")) throw new IllegalArgumentException("Invalid language");
        return parseStreams(call(metadataPath() + "/subtitles?language=" + language +
                "&hearingImpaired=0&forced=0", "GET"), 50);
    }

    private List<Match> currentStreams() throws Exception {
        JSONObject container = call(metadataPath(), "GET");
        JSONArray entries = container.optJSONArray("Metadata");
        JSONObject item = entries == null ? null : entries.optJSONObject(0);
        if (item == null || !request.ratingKey.equals(item.optString("ratingKey", request.ratingKey)))
            throw new java.io.IOException("Title no longer available");
        JSONArray media = item.optJSONArray("Media");
        if (media != null) for (int i=0; i<media.length(); i++) {
            JSONObject entry = media.optJSONObject(i);
            JSONArray parts = entry == null ? null : entry.optJSONArray("Part");
            if (parts != null) for (int j=0; j<parts.length(); j++) {
                JSONObject part = parts.optJSONObject(j);
                if (part != null && request.partPath.equals(part.optString("key")))
                    return parseStreams(part, 250);
            }
        }
        throw new java.io.IOException("Playing media version not found");
    }

    Match download(Match candidate) throws Exception {
        if (candidate == null || !candidate.valid()) throw new IllegalArgumentException("Invalid match");
        java.util.HashSet<String> previous = new java.util.HashSet<>();
        for (Match match : currentStreams()) previous.add(match.path);
        call(metadataPath() + "/subtitles?key=" + Uri.encode(candidate.path), "PUT");
        // Search keys are temporary. Use only the confirmed permanent part stream.
        for (int i=0; i<8; i++) {
            Thread.sleep(1000);
            for (Match match : currentStreams()) {
                if (PlaybackMath.subtitleMatch(candidate.release, candidate.language, match.release,
                        match.language, match.selected, previous.contains(match.path))) return match;
            }
        }
        throw new java.io.IOException("Plex accepted the download, but attachment is not confirmed");
    }
}
