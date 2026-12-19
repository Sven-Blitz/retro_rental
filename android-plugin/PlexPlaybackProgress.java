package com.svenblitz.retrorental;

import android.util.Log;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** Best-effort ordered timeline reports, never blocking the playback UI. */
final class PlexPlaybackProgress {
    private static final ExecutorService NETWORK = Executors.newSingleThreadExecutor();
    private final PlaybackRequest request;
    private final String token;
    private String pending;
    private boolean running;
    private boolean stopped;

    PlexPlaybackProgress(PlaybackRequest request, String token) {
        this.request = request;
        this.token = token;
    }

    synchronized void report(String state, int time, int duration) {
        if (request.ratingKey.isEmpty() || request.clientId.isEmpty() || stopped) return;
        String path = PlaybackMath.timelinePath(request.ratingKey, state, time, duration);
        if (path.isEmpty()) return;
        // Coalesce rapid seeks/pauses to the newest state, including final stop.
        pending = path;
        if ("stopped".equals(state)) stopped = true;
        if (!running) {
            running = true;
            NETWORK.execute(this::drain);
        }
    }

    private void drain() {
        while (true) {
            String path;
            synchronized (this) {
                path = pending;
                pending = null;
                if (path == null) {
                    running = false;
                    return;
                }
            }
            HttpURLConnection connection = null;
            try {
                connection = (HttpURLConnection) new URL(request.server + path).openConnection();
                connection.setInstanceFollowRedirects(false);
                connection.setConnectTimeout(3000);
                connection.setReadTimeout(3000);
                connection.setRequestMethod("GET");
                connection.setRequestProperty("X-Plex-Token", token);
                connection.setRequestProperty("X-Plex-Client-Identifier", request.clientId);
                connection.setRequestProperty("X-Plex-Product", "Retro Rental");
                connection.setRequestProperty("X-Plex-Platform", "Android");
                connection.setRequestProperty("X-Plex-Platform-Version", android.os.Build.VERSION.RELEASE);
                connection.setRequestProperty("X-Plex-Version", "0.1");
                connection.setRequestProperty("X-Plex-Device", "Android");
                connection.setRequestProperty("X-Plex-Device-Name", "Retro Rental");
                int code = connection.getResponseCode();
                if (code < 200 || code >= 300)
                    Log.w("RetroRental", "Plex timeline response: " + code);
            } catch (Exception ignored) {
                Log.w("RetroRental", "Plex timeline temporarily unavailable");
            } finally {
                if (connection != null) connection.disconnect();
            }
        }
    }
}
