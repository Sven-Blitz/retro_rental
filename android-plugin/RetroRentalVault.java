package com.shawnmcdonald.retrorental;

import android.app.Activity;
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

    @UsedByGodot public boolean playMedia(String url, String token) {
        Activity activity = getActivity();
        if (activity == null || url == null || token == null) return false;
        android.net.Uri uri = android.net.Uri.parse(url);
        if (!"http".equals(uri.getScheme()) && !"https".equals(uri.getScheme())) return false;
        activity.runOnUiThread(() -> {
            android.app.Dialog dialog = new android.app.Dialog(activity, android.R.style.Theme_Material_NoActionBar_Fullscreen);
            android.widget.VideoView video = new android.widget.VideoView(activity);
            android.widget.FrameLayout frame = new android.widget.FrameLayout(activity);
            frame.setBackgroundColor(android.graphics.Color.BLACK);
            android.widget.FrameLayout.LayoutParams params = new android.widget.FrameLayout.LayoutParams(-1, -1, android.view.Gravity.CENTER);
            frame.addView(video, params);
            dialog.setContentView(frame);
            android.widget.MediaController controls = new android.widget.MediaController(activity);
            controls.setAnchorView(video);
            video.setMediaController(controls);
            java.util.HashMap<String, String> headers = new java.util.HashMap<>();
            headers.put("X-Plex-Token", token);
            dialog.setOnDismissListener(d -> video.stopPlayback());
            video.setOnErrorListener((mp, what, extra) -> {
                android.widget.Toast.makeText(activity, "Playback unavailable. This format may require transcoding.", android.widget.Toast.LENGTH_LONG).show();
                dialog.dismiss();
                return true;
            });
            video.setOnCompletionListener(mp -> dialog.dismiss());
            dialog.show();
            video.setVideoURI(uri, headers);
            video.requestFocus();
            video.start();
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
