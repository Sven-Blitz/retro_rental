package com.svenblitz.retrorental;

import android.app.Activity;
import android.content.Context;
import android.content.SharedPreferences;
import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyProperties;
import android.util.AtomicFile;
import android.util.Base64;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;
import org.json.JSONObject;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.nio.charset.StandardCharsets;
import java.security.KeyStore;
import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;

/** Stores a Plex token encrypted with a non-exportable Android Keystore key. */
public final class RetroRentalVault extends GodotPlugin {
    private static final String ALIAS = "retro_rental_plex_session_v1";
    private static final String FILE = "plex_session_v1";
    public RetroRentalVault(Godot godot) { super(godot); }
    @Override public String getPluginName() { return "RetroRentalVault"; }

    private final java.util.concurrent.atomic.AtomicBoolean playbackOpen =
            new java.util.concurrent.atomic.AtomicBoolean();

    private final java.util.concurrent.atomic.AtomicReference<String> playbackNavigation = new java.util.concurrent.atomic.AtomicReference<>("");
    @UsedByGodot public String takePlaybackNavigation() { return playbackNavigation.getAndSet(""); }

    @UsedByGodot public String listResume(String scope) {
        Activity activity = getActivity();
        if (activity == null || scope == null || !scope.matches("[0-9a-fA-F]{64}")) return "[]";
        java.util.ArrayList<JSONObject> entries = new java.util.ArrayList<>();
        for (java.util.Map.Entry<String, ?> entry : activity.getSharedPreferences("retro_rental_resume_v1", Context.MODE_PRIVATE).getAll().entrySet()) {
            if (!entry.getKey().startsWith(scope + ":") || !(entry.getValue() instanceof String)) continue;
            try {
                String key = entry.getKey().substring(scope.length() + 1);
                if (!PlaybackMath.validRatingKey(key)) continue;
                JSONObject value = new JSONObject((String) entry.getValue());
                if (PlaybackMath.resumePosition(value.optInt("position"), value.optInt("duration")) <= 0) continue;
                value.put("ratingKey", key);
                entries.add(value);
            } catch (Exception ignored) { }
        }
        entries.sort((a,b) -> Long.compare(b.optLong("savedAt"), a.optLong("savedAt")));
        org.json.JSONArray result = new org.json.JSONArray();
        for (int i=0; i<Math.min(100, entries.size()); i++) result.put(entries.get(i));
        return result.toString();
    }

    @UsedByGodot public boolean playMedia(String url, String token) {
        return playMediaWithTitle(url, token, "Retro Rental");
    }

    @UsedByGodot public boolean playMediaWithTitle(String url, String token, String title) {
        if (url == null) return false;
        return openPlayback(PlaybackRequest.direct(url, title), token);
    }

    @UsedByGodot public boolean playAdvancedMedia(String server, String token, String clientId, String payload) {
        try {
            return openPlayback(PlaybackRequest.parse(server, clientId, payload), token);
        } catch (Exception ignored) {
            return false;
        }
    }

    /** HTTPS-only direct playback for Jellyfin or Emby. No Plex APIs are used. */
    @UsedByGodot public boolean playProviderMedia(String provider, String server, String token,
                                                   String clientId, String payload) {
        if (!PlaybackMath.validProviderId(token)) return false;
        try {
            return openPlayback(PlaybackRequest.providerDirect(provider, server, clientId, payload), token);
        } catch (Exception ignored) {
            return false;
        }
    }

    /** No Plex session or remote URL is accepted for the bundled demo. */
    @UsedByGodot public boolean playDemoMedia(String payload) {
        try {
            return openPlayback(PlaybackRequest.demo(getActivity(), payload), "");
        } catch (Exception ignored) {
            return false;
        }
    }

    @UsedByGodot public int previewResume(String scope, String ratingKey, String metadata) {
        try {
            Activity activity = getActivity();
            if (activity == null) return 0;
            JSONObject info = new JSONObject(metadata);
            LocalPlaybackBookmark bookmark = new LocalPlaybackBookmark(activity, scope, ratingKey, info.optInt("view_count"));
            return bookmark.resolve(info.optInt("resume_ms"), info.optInt("duration_ms"), info.optLong("viewed_at"));
        } catch (Exception ignored) { return 0; }
    }

    private boolean openPlayback(PlaybackRequest request, String token) {
        Activity activity = getActivity();
        if (activity == null || activity.isFinishing() || activity.isDestroyed() ||
                request == null || token == null || (!request.isDemo() && token.isEmpty()) ||
                !playbackOpen.compareAndSet(false, true)) return false;
        activity.runOnUiThread(() -> {
            if (activity.isFinishing() || activity.isDestroyed()) {
                playbackOpen.set(false);
                return;
            }
            RetroRentalPlayer player = null;
            try {
                player = new RetroRentalPlayer(activity, request, token, () -> playbackOpen.set(false),
                        target -> playbackNavigation.set(request.scope + ":" + request.ratingKey + ":" + target));
                player.open();
            } catch (RuntimeException ignored) {
                try {
                    if (player != null) player.dismiss();
                } finally {
                    playbackOpen.set(false);
                    android.widget.Toast.makeText(activity, "Unable to open playback.", android.widget.Toast.LENGTH_LONG).show();
                }
            }
        });
        return true;
    }

    private AtomicFile file() {
        Activity activity = getActivity();
        if (activity == null) throw new IllegalStateException();
        return new AtomicFile(new File(activity.getNoBackupFilesDir(), FILE));
    }
    private SecretKey key(boolean create) throws Exception {
        KeyStore store = KeyStore.getInstance("AndroidKeyStore");
        store.load(null);
        if (store.containsAlias(ALIAS)) return (SecretKey) store.getKey(ALIAS, null);
        if (!create) return null;
        KeyGenerator generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore");
        generator.init(new KeyGenParameterSpec.Builder(ALIAS,
                KeyProperties.PURPOSE_ENCRYPT | KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256).build());
        return generator.generateKey();
    }

    @UsedByGodot public boolean saveSession(String token, String serverId) {
        if (token == null || token.isEmpty() || serverId == null || serverId.isEmpty()) return false;
        AtomicFile target = null;
        FileOutputStream output = null;
        try {
            JSONObject session = new JSONObject();
            session.put("token", token);
            session.put("serverId", serverId);
            Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
            cipher.init(Cipher.ENCRYPT_MODE, key(true));
            byte[] encrypted = cipher.doFinal(session.toString().getBytes(StandardCharsets.UTF_8));
            JSONObject envelope = new JSONObject();
            envelope.put("v", 1);
            envelope.put("iv", Base64.encodeToString(cipher.getIV(), Base64.NO_WRAP));
            envelope.put("data", Base64.encodeToString(encrypted, Base64.NO_WRAP));
            target = file();
            output = target.startWrite();
            output.write(envelope.toString().getBytes(StandardCharsets.UTF_8));
            target.finishWrite(output);
            return true;
        } catch (Exception ignored) {
            if (target != null && output != null) target.failWrite(output);
            return false;
        }
    }

    @UsedByGodot public String loadSession() {
        try {
            AtomicFile source = file();
            if (!source.getBaseFile().exists()) return "{\"state\":\"missing\"}";
            if (source.getBaseFile().length() > 65536) return "{\"state\":\"error\"}";
            byte[] raw;
            try (FileInputStream stream = source.openRead()) {
                java.io.ByteArrayOutputStream out = new java.io.ByteArrayOutputStream();
                byte[] chunk = new byte[4096]; int count;
                while ((count = stream.read(chunk)) != -1) {
                    out.write(chunk, 0, count);
                    if (out.size() > 65536) return "{\"state\":\"error\"}";
                }
                raw = out.toByteArray();
            }
            JSONObject envelope = new JSONObject(new String(raw, StandardCharsets.UTF_8));
            if (envelope.getInt("v") != 1) return "{\"state\":\"error\"}";
            SecretKey secret = key(false);
            if (secret == null) return "{\"state\":\"error\"}";
            Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
            byte[] iv = Base64.decode(envelope.getString("iv"), Base64.NO_WRAP);
            if (iv.length != 12) return "{\"state\":\"error\"}";
            cipher.init(Cipher.DECRYPT_MODE, secret, new GCMParameterSpec(128, iv));
            JSONObject session = new JSONObject(new String(cipher.doFinal(
                Base64.decode(envelope.getString("data"), Base64.NO_WRAP)), StandardCharsets.UTF_8));
            if (session.optString("token").isEmpty() || session.optString("serverId").isEmpty())
                return "{\"state\":\"error\"}";
            session.put("state", "ok");
            return session.toString();
        } catch (Exception ignored) {
            return "{\"state\":\"error\"}";
        }
    }

    @UsedByGodot public boolean clearSession() {
        try {
            AtomicFile source = file();
            source.delete();
            KeyStore store = KeyStore.getInstance("AndroidKeyStore");
            store.load(null);
            if (store.containsAlias(ALIAS)) store.deleteEntry(ALIAS);
            return !source.getBaseFile().exists() && !store.containsAlias(ALIAS);
        } catch (Exception ignored) { return false; }
    }
}

/** Private, per-account/server playback checkpoints; never stores credentials or titles. */
final class LocalPlaybackBookmark {
    private static final String PREFS = "retro_rental_resume_v1";
    private final SharedPreferences prefs;
    private final String key;
    private final int viewCount;

    LocalPlaybackBookmark(Context context, String scope, String ratingKey, int viewCount) {
        prefs = context.getApplicationContext().getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        key = safeKey(scope, ratingKey);
        this.viewCount = viewCount;
    }

    private static String safeKey(String scope, String ratingKey) {
        if (scope == null || !scope.matches("[0-9a-fA-F]{64}") ||
                ratingKey == null || !ratingKey.matches("[1-9][0-9]*")) return "";
        return scope + ":" + ratingKey;
    }

    int resolve(int serverOffset, int serverDuration, long serverViewedAt) {
        if (key.isEmpty()) return PlaybackMath.resumePosition(serverOffset, serverDuration);
        try {
            String value = prefs.getString(key, null);
            if (value != null) {
                JSONObject json = new JSONObject(value);
                return PlaybackMath.resolveResume(serverOffset, serverDuration, viewCount, serverViewedAt,
                        json.optInt("position"), json.optInt("duration"), json.optInt("viewCount"),
                        json.optLong("savedAt"), System.currentTimeMillis() / 1000);
            }
        } catch (Exception ignored) { }
        return PlaybackMath.resumePosition(serverOffset, serverDuration);
    }

    boolean save(int position, int duration, boolean durable) {
        if (key.isEmpty()) {
            if (durable) android.util.Log.w("RetroRental", "Playback checkpoint unavailable: invalid title or scope");
            return false;
        }
        try {
            JSONObject json = new JSONObject();
            // Store zero when completed, or when the viewer explicitly started over.
            json.put("position", PlaybackMath.resumePosition(position, duration));
            json.put("duration", duration);
            json.put("viewCount", viewCount);
            json.put("savedAt", System.currentTimeMillis() / 1000);
            SharedPreferences.Editor editor = prefs.edit().putString(key, json.toString());
            if (durable) {
                boolean saved = editor.commit();
                android.util.Log.i("RetroRental", "Playback checkpoint " + (saved ? "saved" : "write failed") +
                        " at " + PlaybackMath.timeLabel(json.optInt("position")));
                return saved;
            }
            editor.apply();
            return true;
        } catch (Exception ignored) {
            android.util.Log.w("RetroRental", "Playback checkpoint write failed");
            return false;
        }
    }
}
