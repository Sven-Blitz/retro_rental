package com.svenblitz.retrorental;

import android.app.Activity;
import android.app.Dialog;
import android.app.Application;
import android.os.Bundle;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import androidx.media3.common.MediaItem;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.StateListDrawable;
import android.os.Handler;
import android.os.Looper;
import android.text.TextUtils;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.SeekBar;
import android.widget.TextView;
import android.widget.ScrollView;

import androidx.media3.common.AudioAttributes;
import androidx.media3.common.C;
import androidx.media3.common.Format;
import androidx.media3.common.PlaybackException;
import androidx.media3.common.Player;
import androidx.media3.common.TrackSelectionOverride;
import androidx.media3.common.Tracks;
import androidx.media3.common.util.UnstableApi;
import androidx.media3.datasource.DataSource;
import androidx.media3.datasource.okhttp.OkHttpDataSource;
import okhttp3.HttpUrl;
import okhttp3.OkHttpClient;
import okhttp3.Request;
import androidx.media3.exoplayer.ExoPlayer;
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory;
import androidx.media3.ui.PlayerView;

import java.util.HashMap;
import java.util.Map;
import java.util.Locale;

/** Media3 direct-play window retaining Retro Rental's focusable controller. */
@UnstableApi
final class RetroRentalPlayer extends Dialog {
    private static final int NAVY = 0xff101d32;
    private static final int PANEL = 0xff172b44;
    private static final int GOLD = 0xffefbd56;
    private static final int CREAM = 0xfff6eddc;
    private static final int MUTED = 0xffa9bbd1;
    private static final long HIDE_AFTER_MS = 2500;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private float listeningSpeed = 1f;
    private long sleepDeadline = 0;
    private final Runnable sleepTimer = () -> {
        sleepDeadline = 0;
        setPlaying(false);
    };
    private final FrameLayout frame;
    private final PlayerView video;
    private ExoPlayer player;
    private final LinearLayout chrome;
    private final boolean compactControls;
    private final LinearLayout messagePanel;
    private final TextView message;
    private final ProgressBar spinner;
    private final TextView elapsed;
    private final TextView total;
    private final SeekBar seek;
    private final Button play;
    private final Button rewind;
    private final Button forward;
    private final Button exit;
    private final Button audio;
    private final Button subtitles;
    private final Button more;
    private final Button markerButton;
    private final java.util.function.Consumer<String> navigate;
    private String quality;
    private String transcodeSession = "";
    private boolean fallbackAttempted;
    private final String plexToken;
    private final LinearLayout choicePanel;
    private final LinearLayout choiceRows;
    private final TextView choiceTitle;
    private final PlaybackRequest request;
    private final PlexPlaybackProgress progress;
    private final LocalPlaybackBookmark bookmark;
    private final int resumePosition;
    private final Activity activity;
    private final PlexSubtitleSearch subtitleSearch;
    private final List<MediaItem.SubtitleConfiguration> activeSubtitles;
    private final ExecutorService subtitleWorker = Executors.newSingleThreadExecutor();
    private Future<?> subtitleTask;
    private int subtitleGeneration;
    private boolean subtitleWorkflow;
    private boolean resumeAfterSubtitleSearch;
    private String pendingSubtitleLabel = "";
    private boolean lifecycleRegistered;
    private boolean replacingMedia;
    private boolean playbackInitializing;
    private final Application.ActivityLifecycleCallbacks lifecycle = new Application.ActivityLifecycleCallbacks() {
        @Override public void onActivityCreated(Activity a, Bundle b) {}
        @Override public void onActivityStarted(Activity a) {}
        @Override public void onActivityResumed(Activity a) {}
        @Override public void onActivityPaused(Activity a) { if (a == activity) checkpointAndPause(); }
        @Override public void onActivityStopped(Activity a) { if (a == activity) checkpointAndPause(); }
        @Override public void onActivitySaveInstanceState(Activity a, Bundle b) { if (a == activity) checkpointAndPause(); }
        @Override public void onActivityDestroyed(Activity a) { if (a == activity) dismiss(); }
    };
    private long lastBookmarkWrite;
    private String choiceMode = "";
    private View choiceOrigin;
    private boolean startedPlayback;
    private boolean completedPlayback;
    private int lastDuration;
    private int lastPosition;
    private long lastReport;
    private String lastState = "";
    private final Runnable release;
    private final Map<String, String> headers = new HashMap<>();
    private boolean prepared;
    private boolean buffering;
    private boolean failed;
    private boolean dragging;
    private boolean released;
    private boolean playRequested = true;
    private boolean receivedFocus;
    private int revealKey = KeyEvent.KEYCODE_UNKNOWN;
    private View lastFocus;

    RetroRentalPlayer(Activity activity, PlaybackRequest request, String token, Runnable release, java.util.function.Consumer<String> navigate) {
        super(activity, android.R.style.Theme_Material_NoActionBar_Fullscreen);
        this.activity = activity;
        this.request = request;
        this.navigate = navigate;
        this.plexToken = (request.isAlternateProvider() || request.isDemo()) ? "" : token;
        this.quality = request.canTranscode() ? request.quality : "direct";
        this.subtitleSearch = new PlexSubtitleSearch(request, plexToken);
        this.activeSubtitles = new ArrayList<>(request.subtitles);
        this.progress = new PlexPlaybackProgress(request, plexToken);
        this.bookmark = new LocalPlaybackBookmark(activity, request.scope, request.ratingKey, request.viewCount);
        int saved = bookmark.resolve(request.resumeMs, request.durationMs, request.viewedAt);
        // A user explicitly selecting Resume may have seen a valid preview just
        // before Plex changed metadata during a stop. Preserve that selection.
        this.resumePosition = saved > 0 ? saved :
                ("resume".equals(request.resumeMode) ? PlaybackMath.resumePosition(request.previewMs, request.durationMs) : 0);
        this.lastDuration = request.durationMs;
        String title = request.title;
        this.release = release;
        if (request.isDemo()) {
            // Bundled resources have no HTTP headers or network data source.
        } else if (request.isAlternateProvider()) {
            String authorization = PlaybackMath.providerAuthorization(request.provider, request.clientId, token);
            if (authorization.isEmpty()) throw new IllegalArgumentException("Invalid provider authentication");
            if ("jellyfin".equals(request.provider)) {
                headers.put("Authorization", authorization);
            } else {
                headers.put("X-Emby-Authorization", authorization);
                headers.put("X-Emby-Token", token);
            }
        } else {
            headers.put("X-Plex-Token", token);
            if (!request.clientId.isEmpty()) headers.put("X-Plex-Client-Identifier", request.clientId);
            headers.put("X-Plex-Product", "Retro Rental");
            headers.put("X-Plex-Platform", "Android");
        }
        setCancelable(true);
        setCanceledOnTouchOutside(false);

        frame = new FrameLayout(activity);
        frame.setBackgroundColor(Color.BLACK);
        frame.setFocusableInTouchMode(true);
        frame.setId(View.generateViewId());

        video = new PlayerView(activity);
        video.setUseController(false);
        video.setShowBuffering(PlayerView.SHOW_BUFFERING_NEVER);
        video.setFocusable(false);
        if (video.getSubtitleView() != null) {
            androidx.media3.ui.SubtitleView view = video.getSubtitleView();
            view.setApplyEmbeddedStyles(false);
            view.setApplyEmbeddedFontSizes(false);
            view.setFractionalTextSize("small".equals(request.subtitleSize) ? 0.042f :
                    ("large".equals(request.subtitleSize) ? 0.075f : 0.0533f));
            view.setBottomPaddingFraction("raised".equals(request.subtitlePosition) ? 0.18f : 0.08f);
            view.setStyle(new androidx.media3.ui.CaptionStyleCompat(
                    "yellow".equals(request.subtitleColor) ? Color.YELLOW : Color.WHITE,
                    Color.TRANSPARENT, Color.TRANSPARENT,
                    androidx.media3.ui.CaptionStyleCompat.EDGE_TYPE_OUTLINE, Color.BLACK, null));
        }
        video.setFocusableInTouchMode(false);
        frame.addView(video, new FrameLayout.LayoutParams(-1, -1, Gravity.CENTER));
        // The video surface reveals the overlay; it never toggles playback on a stray tap.
        video.setOnTouchListener((v, event) -> {
            if (event.getActionMasked() == MotionEvent.ACTION_UP) revealControls(true);
            return true;
        });
        frame.setOnClickListener(v -> revealControls(true));

        messagePanel = new LinearLayout(activity);
        messagePanel.setOrientation(LinearLayout.VERTICAL);
        messagePanel.setGravity(Gravity.CENTER);
        messagePanel.setPadding(dp(24), dp(16), dp(24), dp(16));
        messagePanel.setBackground(card(0xe6101d32, 0xff36516d, 12, 1));
        spinner = new ProgressBar(activity);
        messagePanel.addView(spinner, new LinearLayout.LayoutParams(dp(34), dp(34)));
        message = label("Preparing playback…", 18, CREAM);
        message.setGravity(Gravity.CENTER);
        message.setPadding(0, dp(12), 0, 0);
        messagePanel.addView(message);
        frame.addView(messagePanel, new FrameLayout.LayoutParams(-2, -2, Gravity.CENTER));

        chrome = new LinearLayout(activity);
        chrome.setOrientation(LinearLayout.VERTICAL);
        // One compact row of actions on wide displays; retain two rows when space is limited.
        android.content.res.Configuration configuration = getContext().getResources().getConfiguration();
        float usableWidth = configuration.screenWidthDp / Math.max(1f, configuration.fontScale);
        compactControls = usableWidth >= 720;
        boolean inlineTitle = usableWidth >= 600;
        chrome.setPadding(dp(12), dp(4), dp(12), dp(6));
        chrome.setBackgroundColor(0xe8101d32);
        View rule = new View(activity);
        rule.setBackgroundColor(GOLD);
        chrome.addView(rule, new LinearLayout.LayoutParams(-1, dp(2)));
        TextView heading = label(title == null || title.trim().isEmpty() ? "Retro Rental" : title, 17, CREAM);
        heading.setTypeface(Typeface.DEFAULT, Typeface.BOLD);
        heading.setSingleLine(true);
        heading.setEllipsize(TextUtils.TruncateAt.END);
        heading.setPadding(0, dp(2), dp(8), dp(2));
        if (!inlineTitle) chrome.addView(heading, new LinearLayout.LayoutParams(-1, -2));

        LinearLayout timeline = new LinearLayout(activity);
        timeline.setGravity(Gravity.CENTER_VERTICAL);
        if (inlineTitle) timeline.addView(heading, new LinearLayout.LayoutParams(0, -2, 0.65f));
        elapsed = label("0:00", 13, CREAM);
        elapsed.setGravity(Gravity.START | Gravity.CENTER_VERTICAL);
        timeline.addView(elapsed, new LinearLayout.LayoutParams(dp(56), dp(48)));
        seek = new SeekBar(activity);
        seek.setId(View.generateViewId());
        seek.setContentDescription("Playback position");
        seek.setFocusable(true);
        seek.setMax(1);
        seek.setProgressTintList(android.content.res.ColorStateList.valueOf(GOLD));
        seek.setThumbTintList(android.content.res.ColorStateList.valueOf(GOLD));
        seek.setProgressBackgroundTintList(android.content.res.ColorStateList.valueOf(0xff36516d));
        seek.setBackground(focusBackground(false, true));
        timeline.addView(seek, new LinearLayout.LayoutParams(0, dp(48), 1f));
        total = label("--:--", 13, MUTED);
        total.setGravity(Gravity.END | Gravity.CENTER_VERTICAL);
        timeline.addView(total, new LinearLayout.LayoutParams(dp(56), dp(48)));
        chrome.addView(timeline, new LinearLayout.LayoutParams(-1, -2));

        LinearLayout tracks = new LinearLayout(activity);
        tracks.setGravity(Gravity.CENTER_VERTICAL);
        audio = action("Audio", false, () -> showTrackChoices(C.TRACK_TYPE_AUDIO));
        subtitles = action(request.isAudio ? "Speed: 1.0x" : "Subtitles: Off", false,
                () -> { if (request.isAudio) showSpeed(); else showTrackChoices(C.TRACK_TYPE_TEXT); });
        audio.setSingleLine(true);
        audio.setEllipsize(TextUtils.TruncateAt.END);
        subtitles.setSingleLine(true);
        subtitles.setEllipsize(TextUtils.TruncateAt.END);
        markerButton = action("Skip intro", false, this::skipMarker);
        markerButton.setVisibility(View.GONE);
        more = action("More", false, this::showMore);

        LinearLayout buttons = new LinearLayout(activity);
        buttons.setGravity(Gravity.CENTER_VERTICAL);
        rewind = action("−10 sec", false, () -> skip(-10000));
        play = action("Pause", true, this::togglePlayback);
        forward = action("+30 sec", false, () -> skip(30000));
        exit = action(compactControls ? "Exit" : "Exit playback", false, this::dismiss);
        exit.setContentDescription("Exit playback");
        if (!compactControls) {
            addButton(tracks, audio, 1f);
            addButton(tracks, subtitles, 1f);
            addButton(tracks, markerButton, 0.8f);
            addButton(tracks, more, 0.65f);
            chrome.addView(tracks, new LinearLayout.LayoutParams(-1, -2));
        }
        addButton(buttons, rewind, 0.85f);
        addButton(buttons, play, 0.9f);
        addButton(buttons, forward, 0.85f);
        if (compactControls) {
            addButton(buttons, audio, 1.25f);
            addButton(buttons, subtitles, 1.35f);
            addButton(buttons, markerButton, 1f);
            addButton(buttons, more, 0.75f);
        }
        addButton(buttons, exit, compactControls ? 0.65f : 1.65f);
        chrome.addView(buttons, new LinearLayout.LayoutParams(-1, -2));
        frame.addView(chrome, new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM));

        if (!compactControls) {
            Button[] row = {rewind, play, forward, exit};
            for (int i = 0; i < row.length; i++) {
                row[i].setNextFocusLeftId(row[Math.max(0, i - 1)].getId());
                row[i].setNextFocusRightId(row[Math.min(row.length - 1, i + 1)].getId());
                row[i].setNextFocusUpId((i < 2 ? audio : subtitles).getId());
                row[i].setNextFocusDownId(row[i].getId());
            }
            exit.setNextFocusUpId(more.getId());
            audio.setNextFocusLeftId(audio.getId());
            audio.setNextFocusRightId(subtitles.getId());
            subtitles.setNextFocusLeftId(audio.getId());
            subtitles.setNextFocusRightId(more.getId());
            more.setNextFocusLeftId(subtitles.getId());
            more.setNextFocusUpId(seek.getId());
            more.setNextFocusDownId(exit.getId());
            markerButton.setNextFocusLeftId(subtitles.getId());
            markerButton.setNextFocusRightId(more.getId());
            markerButton.setNextFocusUpId(seek.getId());
            markerButton.setNextFocusDownId(forward.getId());
            audio.setNextFocusUpId(seek.getId());
            subtitles.setNextFocusUpId(seek.getId());
            audio.setNextFocusDownId(play.getId());
            subtitles.setNextFocusDownId(exit.getId());
            seek.setNextFocusDownId(audio.getId());
        }
        seek.setNextFocusUpId(seek.getId());

        seek.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            @Override public void onStartTrackingTouch(SeekBar bar) {
                dragging = true;
                handler.removeCallbacks(hideControls);
            }
            @Override public void onProgressChanged(SeekBar bar, int value, boolean fromUser) {
                if (!fromUser) return;
                elapsed.setText(PlaybackMath.timeLabel(value));
                // D-pad presses are user changes without a touch-drag lifecycle.
                if (!dragging) seekTo(value);
                scheduleHide();
            }
            @Override public void onStopTrackingTouch(SeekBar bar) {
                dragging = false;
                seekTo(bar.getProgress());
                scheduleHide();
            }
        });

        // One in-window chooser means remote focus never escapes the playback dialog.
        choicePanel = new LinearLayout(activity);
        choicePanel.setOrientation(LinearLayout.VERTICAL);
        choicePanel.setPadding(dp(28), dp(18), dp(28), dp(18));
        choicePanel.setBackgroundColor(0xf4101d32);
        choiceTitle = label("", 24, GOLD);
        choiceTitle.setTypeface(Typeface.DEFAULT, Typeface.BOLD);
        choicePanel.addView(choiceTitle);
        ScrollView choicesScroll = new ScrollView(activity);
        choicesScroll.setFillViewport(true);
        choiceRows = new LinearLayout(activity);
        choiceRows.setOrientation(LinearLayout.VERTICAL);
        choicesScroll.addView(choiceRows);
        choicePanel.addView(choicesScroll, new LinearLayout.LayoutParams(-1, 0, 1f));
        frame.addView(choicePanel, new FrameLayout.LayoutParams(-1, -1));
        choicePanel.setVisibility(View.GONE);
        setContentView(frame);
        setOnDismissListener(dialog -> cleanUp());
        refreshControls();
    }

    void open() {
        show();
        activity.getApplication().registerActivityLifecycleCallbacks(lifecycle);
        lifecycleRegistered = true;
        Window window = getWindow();
        if (window != null) {
            window.setLayout(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT);
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON |
                            WindowManager.LayoutParams.FLAG_FULLSCREEN);
        }
        exit.requestFocus();
        if ("restart".equals(request.resumeMode)) {
            startAt(0);
        } else if ("resume".equals(request.resumeMode) && resumePosition > 0) {
            startAt(resumePosition);
        } else if ("resume".equals(request.resumeMode)) {
            openChooser("resume", "No saved position available");
            addChoice("Start from beginning", () -> startAt(0), true);
            addChoice("Exit playback", this::dismiss, false);
            choiceRows.getChildAt(0).requestFocus();
        } else if (resumePosition > 0) {
            openChooser("resume", request.isAudio ? "Continue listening?" : "Continue watching?");
            addChoice("Resume from " + PlaybackMath.timeLabel(resumePosition), () -> startAt(resumePosition), true);
            addChoice("Start from beginning", () -> startAt(0), false);
            addChoice("Exit playback", this::dismiss, false);
            choiceRows.getChildAt(0).requestFocus();
        } else {
            startAt(0);
        }
    }

    private DataSource.Factory plexDataSource() {
        HttpUrl serverUrl = HttpUrl.get(request.server.isEmpty() ? request.uri.toString() : request.server);
        // Bind credentials to the selected HTTPS Plex origin on every hop,
        // including HLS segments, subtitle requests and redirected media.
        OkHttpClient client = new OkHttpClient.Builder().addNetworkInterceptor(chain -> {
            Request current = chain.request();
            HttpUrl url = current.url();
            boolean plexOrigin = PlaybackMath.sameOrigin(serverUrl.scheme(), serverUrl.host(), serverUrl.port(),
                    url.scheme(), url.host(), url.port());
            if (!url.isHttps()) throw new java.io.IOException("Insecure Plex media connection");
            Request.Builder outbound = current.newBuilder();
            for (Map.Entry<String, String> header : headers.entrySet()) {
                outbound.removeHeader(header.getKey());
                if (plexOrigin) outbound.header(header.getKey(), header.getValue());
            }
            return chain.proceed(outbound.build());
        }).build();
        return new OkHttpDataSource.Factory(client).setUserAgent("Retro Rental");
    }

    private DataSource.Factory providerDataSource() {
        HttpUrl serverUrl = HttpUrl.get(request.server);
        OkHttpClient client = new OkHttpClient.Builder()
                .followRedirects(false)
                .followSslRedirects(false)
                .addNetworkInterceptor(chain -> {
                    Request current = chain.request();
                    HttpUrl url = current.url();
                    if (!url.isHttps() || !PlaybackMath.sameOrigin(serverUrl.scheme(), serverUrl.host(), serverUrl.port(),
                            url.scheme(), url.host(), url.port())) {
                        throw new java.io.IOException("Playback source outside the configured server");
                    }
                    Request.Builder outbound = current.newBuilder();
                    for (Map.Entry<String, String> header : headers.entrySet()) {
                        outbound.header(header.getKey(), header.getValue());
                    }
                    return chain.proceed(outbound.build());
                }).build();
        return new OkHttpDataSource.Factory(client).setUserAgent("Retro Rental");
    }

    private void startAt(int offset) {
        if (released || player != null) return;
        lastPosition = offset;
        playbackInitializing = true;
        choicePanel.setVisibility(View.GONE);
        choiceMode = "";
        chrome.setVisibility(View.VISIBLE);
        showMessage("Preparing playback…", true);
        exit.requestFocus();
        try {
            DataSource.Factory http = request.isDemo() ? new androidx.media3.datasource.DefaultDataSource.Factory(getContext()) :
                    (request.isAlternateProvider() ? providerDataSource() : plexDataSource());
            player = new ExoPlayer.Builder(getContext())
                    .setMediaSourceFactory(new DefaultMediaSourceFactory(http))
                    .build();
            player.setAudioAttributes(request.isAudiobook ? new AudioAttributes.Builder()
                    .setContentType(C.AUDIO_CONTENT_TYPE_SPEECH).setUsage(C.USAGE_MEDIA).build() : AudioAttributes.DEFAULT, true);
            player.setHandleAudioBecomingNoisy(true);
            player.setTrackSelectionParameters(player.getTrackSelectionParameters().buildUpon()
                     .setPreferredAudioLanguage(request.audioLanguage.isEmpty() ? null : request.audioLanguage)
                    .setPreferredTextLanguage(request.subtitleLanguage.matches("[a-z]{2}") ? request.subtitleLanguage : null)
                    .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, "off".equals(request.subtitleLanguage) ||
                            ("automatic".equals(request.subtitleLanguage) && !request.enableSubtitles)).build());
            player.addListener(new Player.Listener() {
                @Override public void onPlaybackStateChanged(int state) {
                    if (released || failed) return;
                    if (state == Player.STATE_BUFFERING) {
                        buffering = true;
                        showMessage(prepared ? "Buffering…" : "Preparing playback…", true);
                        revealControls(false);
                        sendProgress(playRequested ? "buffering" : "paused", true);
                    } else if (state == Player.STATE_READY) {
                        boolean first = !prepared;
                        playbackInitializing = false;
                        replacingMedia = false;
                        prepared = true;
                        buffering = false;
                        hideMessage();
                        refreshControls();
                        if (first) revealControls(true);
                        scheduleHide();
                    } else if (state == Player.STATE_ENDED) {
                        if (startedPlayback) {
                            int duration = durationMs();
                            completedPlayback = true;
                            if (!request.isAlternateProvider()) bookmark.save(0, duration, true);
                            progress.report("stopped", duration, duration);
                        }
                        if (request.autoplay && startedPlayback && !request.nextKey.isEmpty() && sleepDeadline == 0)
                            navigateEpisode(request.nextKey, "auto");
                        else dismiss();
                    }
                }
                @Override public void onIsPlayingChanged(boolean isPlaying) {
                    if (released || failed) return;
                    if (isPlaying) {
                        startedPlayback = true;
                        sendProgress("playing", true);
                        scheduleHide();
                    } else if (startedPlayback) {
                        sendProgress(playRequested && buffering ? "buffering" : "paused", true);
                    }
                }
                @Override public void onPlayWhenReadyChanged(boolean playWhenReady, int reason) {
                    if (released || failed) return;
                    playRequested = playWhenReady;
                    refreshControls();
                    if (!playWhenReady) sendProgress("paused", true);
                }
                @Override public void onTracksChanged(Tracks tracks) {
                    if (!released && !failed) {
                        activatePendingSubtitle(tracks);
                        refreshControls();
                    }
                }
                @Override public void onPlayerError(PlaybackException error) {
                    if (!released && !fallbackAttempted && "auto".equals(quality) && request.canTranscode()) {
                        fallbackAttempted = true;
                        int position = Math.max(0, effectivePosition());
                        handler.post(() -> { if (!released) switchQuality("1080p", position); });
                    } else showFailure();
                }
            });
            video.setPlayer(player);
            player.setMediaItem(currentMedia(), offset);
            player.setPlayWhenReady(playRequested);
            player.prepare();
            handler.post(tick);
        } catch (RuntimeException ignored) {
            showFailure();
        }
    }

    private MediaItem currentMedia() {
        MediaItem.Builder builder = new MediaItem.Builder().setSubtitleConfigurations(activeSubtitles);
        if (quality.endsWith("p") && request.canTranscode()) {
            if (transcodeSession.isEmpty()) transcodeSession = java.util.UUID.randomUUID().toString();
            builder.setUri(request.transcodeUri(quality, transcodeSession))
                    .setMimeType(androidx.media3.common.MimeTypes.APPLICATION_M3U8);
        } else builder.setUri(request.uri);
        return builder.build();
    }

    private void stopTranscode() {
        String session = transcodeSession;
        transcodeSession = "";
        if (session.isEmpty()) return;
        new Thread(() -> {
            java.net.HttpURLConnection connection = null;
            try {
                connection = (java.net.HttpURLConnection) new java.net.URL(request.server +
                        "/video/:/transcode/universal/stop?session=" + session).openConnection();
                connection.setInstanceFollowRedirects(false);
                connection.setConnectTimeout(5000);
                connection.setReadTimeout(5000);
                connection.setRequestProperty("X-Plex-Token", plexToken);
                connection.setRequestProperty("X-Plex-Client-Identifier", request.clientId);
                connection.getResponseCode();
            } catch (Exception ignored) { }
            finally { if (connection != null) connection.disconnect(); }
        }, "RetroRentalTranscodeStop").start();
    }

    private void switchQuality(String value, int position) {
        if (player == null || released || (!request.canTranscode() && value.endsWith("p"))) return;
        boolean resume = playRequested;
        if (failed) resume = true;
        closeChooser();
        lastPosition = position;
        if (startedPlayback && !request.isAlternateProvider()) bookmark.save(position, durationMs(), true);
        player.stop();
        stopTranscode();
        quality = value;
        failed = false;
        prepared = false;
        playbackInitializing = true;
        buffering = true;
        playRequested = resume;
        showMessage("Preparing " + (quality.endsWith("p") ? quality + " Plex stream…" : "original video…"), true);
        try {
            player.setTrackSelectionParameters(player.getTrackSelectionParameters().buildUpon().clearOverridesOfType(C.TRACK_TYPE_VIDEO)
                    .clearOverridesOfType(C.TRACK_TYPE_AUDIO).clearOverridesOfType(C.TRACK_TYPE_TEXT).build());
            player.setMediaItem(currentMedia(), position);
            player.setPlayWhenReady(resume);
            player.prepare();
        } catch (RuntimeException error) { showFailure(); }
    }

    private PlaybackRequest.Marker activeMarker() {
        if (player == null || !prepared) return null;
        int position = effectivePosition();
        for (PlaybackRequest.Marker marker : request.markers)
            if (position >= marker.start && position < marker.end) return marker;
        return null;
    }
    private void skipMarker() {
        PlaybackRequest.Marker marker = activeMarker();
        if (marker != null && seekable()) seekTo(marker.end);
        scheduleHide();
    }
    private void navigateEpisode(String key, String mode) {
        if (key.isEmpty() || released) return;
        dismiss();
        navigate.accept(key + ":" + mode);
    }
    private void showMore() {
        openChooser("more", "Playback options");
        if (request.canTranscode()) {
            for (String option : new String[]{"auto", "direct", "1080p", "720p", "480p"}) {
                String name = "auto".equals(option) ? "Automatic (direct first)" :
                        ("direct".equals(option) ? "Original / direct play" : option + " — Plex transcode (beta)");
                addChoice(name, () -> switchQuality(option, effectivePosition()), quality.equals(option));
            }
        }
        if (request.isAudio) {
            addChoice("Sleep timer", this::showSleepTimer, false);
        }
        if (!request.previousKey.isEmpty()) addChoice(request.isAudio ? "Previous track / chapter" : "Previous episode", () -> navigateEpisode(request.previousKey, "auto"), false);
        if (!request.nextKey.isEmpty()) addChoice(request.isAudio ? "Next track / chapter" : "Next episode", () -> navigateEpisode(request.nextKey, "auto"), false);
        Format format = player == null ? null : player.getVideoFormat();
        Format audioFormat = player == null ? null : player.getAudioFormat();
        String info = (quality.endsWith("p") ? "Plex HLS" : "Direct play") +
                (format == null ? "" : " • " + format.width + "×" + format.height + " • " + format.sampleMimeType) +
                (audioFormat == null ? "" : " • " + audioFormat.channelCount + "ch " + audioFormat.sampleMimeType);
        addChoice(info, this::closeChooser, false);
        addChoice("Back to playback", this::closeChooser, false);
        choiceRows.getChildAt(0).requestFocus();
    }

    private void showSpeed() {
        openChooser("speed", "Listening speed");
        for (float speed : new float[]{0.75f, 1f, 1.25f, 1.5f, 1.75f, 2f}) {
            addChoice(speed + "x", () -> {
                listeningSpeed = speed;
                if (player != null) player.setPlaybackSpeed(speed);
                closeChooser();
                refreshControls();
            }, Math.abs(listeningSpeed - speed) < 0.01f);
        }
        addChoice("Back to playback", this::closeChooser, false);
        choiceRows.getChildAt(0).requestFocus();
    }

    private void showSleepTimer() {
        long remaining = Math.max(0, (sleepDeadline - android.os.SystemClock.uptimeMillis()) / 60000);
        openChooser("sleep", sleepDeadline == 0 ? "Sleep timer" : "Sleep timer • " + remaining + " min remaining");
        addChoice("Off", () -> setSleepTimer(0), sleepDeadline == 0);
        for (int minutes : new int[]{15, 30, 45, 60}) {
            addChoice(minutes + " minutes", () -> setSleepTimer(minutes), false);
        }
        addChoice("Back to playback", this::closeChooser, false);
        choiceRows.getChildAt(0).requestFocus();
    }

    private void setSleepTimer(int minutes) {
        handler.removeCallbacks(sleepTimer);
        sleepDeadline = minutes == 0 ? 0 : android.os.SystemClock.uptimeMillis() + minutes * 60000L;
        if (minutes > 0) handler.postDelayed(sleepTimer, minutes * 60000L);
        closeChooser();
    }

    private void openChooser(String mode, String title) {
        if (choiceMode.isEmpty()) choiceOrigin = getCurrentFocus();
        choiceMode = mode;
        handler.removeCallbacks(hideControls);
        choiceTitle.setText(title);
        choiceRows.removeAllViews();
        chrome.setVisibility(View.GONE);
        messagePanel.setVisibility(View.GONE);
        choicePanel.setVisibility(View.VISIBLE);
    }

    private void addChoice(String text, Runnable action, boolean selected) {
        Button button = action(text, selected, action);
        button.setGravity(Gravity.CENTER_VERTICAL | Gravity.START);
        LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(-1, dp(50));
        params.setMargins(0, dp(6), 0, 0);
        choiceRows.addView(button, params);
    }

    private void closeChooser() {
        if (choiceMode.isEmpty()) return;
        if ("resume".equals(choiceMode)) {
            dismiss();
            return;
        }
        cancelSubtitleTask();
        boolean resumeSearch = subtitleWorkflow && resumeAfterSubtitleSearch;
        subtitleWorkflow = false;
        resumeAfterSubtitleSearch = false;
        choiceMode = "";
        choicePanel.setVisibility(View.GONE);
        chrome.setVisibility(View.VISIBLE);
        if (resumeSearch && player != null && !failed && !released) {
            playRequested = true;
            player.setPlayWhenReady(true);
        }
        if (buffering) showMessage("Buffering…", true);
        if (choiceOrigin != null && choiceOrigin.isEnabled()) choiceOrigin.requestFocus();
        else play.requestFocus();
        scheduleHide();
    }

    private String trackName(Format format, int type, int ordinal) {
        String language = format.language;
        String name = format.label;
        if (name == null || name.trim().isEmpty()) {
            name = language == null || language.equals("und") ? "Unknown language" :
                    Locale.forLanguageTag(language).getDisplayLanguage();
            if (name.isEmpty()) name = language;
        }
        if (type == C.TRACK_TYPE_AUDIO && format.channelCount > 0) {
            if (format.channelCount == 6) name += " • 5.1";
            else if (format.channelCount == 8) name += " • 7.1";
            else name += " • " + format.channelCount + " ch";
        }
        return "Track " + ordinal + " • " + name;
    }

    private String selectedTrackName(int type, String fallback) {
        if (player == null) return fallback;
        int ordinal = 0;
        for (Tracks.Group group : player.getCurrentTracks().getGroups()) {
            if (group.getType() != type) continue;
            for (int i = 0; i < group.length; i++) {
                if (group.isTrackSupported(i)) {
                    ordinal++;
                    if (group.isTrackSelected(i)) return trackName(group.getTrackFormat(i), type, ordinal);
                }
            }
        }
        return fallback;
    }

    private boolean hasTrack(int type) {
        if (player == null) return false;
        for (Tracks.Group group : player.getCurrentTracks().getGroups())
            if (group.getType() == type)
                for (int i = 0; i < group.length; i++)
                    if (group.isTrackSupported(i)) return true;
        return false;
    }

    private void showTrackChoices(int type) {
        if (player == null || !prepared || failed) return;
        boolean text = type == C.TRACK_TYPE_TEXT;
        openChooser(text ? "text" : "audio", text ? "Subtitles" : "Audio tracks");
        addChoice(text ? "Off" : "Automatic (device default)", () -> {
            player.setTrackSelectionParameters(player.getTrackSelectionParameters().buildUpon()
                    .clearOverridesOfType(type).setTrackTypeDisabled(type, text).build());
            closeChooser();
        }, text && selectedTrackName(type, "").isEmpty());
        int ordinal = 0;
        for (Tracks.Group group : player.getCurrentTracks().getGroups()) {
            if (group.getType() != type) continue;
            for (int i = 0; i < group.length; i++) {
                if (!group.isTrackSupported(i)) continue;
                final int index = i;
                String name = trackName(group.getTrackFormat(i), type, ++ordinal);
                addChoice(name, () -> {
                    player.setTrackSelectionParameters(player.getTrackSelectionParameters().buildUpon()
                            .setTrackTypeDisabled(type, false)
                            .setOverrideForType(new TrackSelectionOverride(group.getMediaTrackGroup(), index))
                            .build());
                    closeChooser();
                }, group.isTrackSelected(i));
            }
        }
        if (ordinal == 0) {
            TextView none = label(text ? "No compatible subtitles are available." : "No compatible audio tracks are available.", 17, MUTED);
            none.setPadding(0, dp(12), 0, dp(12));
            choiceRows.addView(none);
        }
        if (text && subtitleSearch.available()) {
            addChoice(ordinal == 0 ? "Find subtitles online" : "Find more subtitles online", this::showSubtitleLanguages, ordinal == 0);
        }
        addChoice("Cancel", this::closeChooser, false);
        choiceRows.getChildAt(text && ordinal == 0 && subtitleSearch.available() ?
                choiceRows.getChildCount() - 2 : 0).requestFocus();
    }

    private void cancelSubtitleTask() {
        subtitleGeneration++;
        if (subtitleTask != null) { subtitleTask.cancel(true); subtitleTask = null; }
    }

    private void showSubtitleLanguages() {
        if (released || failed || player == null) return;
        cancelSubtitleTask();
        if (!subtitleWorkflow) {
            subtitleWorkflow = true;
            resumeAfterSubtitleSearch = playRequested;
            playRequested = false;
            player.setPlayWhenReady(false);
            sendProgress("paused", true);
        }
        openChooser("subtitle_language", "Find subtitles online — language");
        String[][] languages = {{"English","en"},{"Spanish","es"},{"French","fr"},{"German","de"},
                {"Italian","it"},{"Portuguese","pt"},{"Japanese","ja"},{"Korean","ko"},{"Chinese","zh"},
                {"Arabic","ar"},{"Russian","ru"},{"Hindi","hi"},{"Dutch","nl"},{"Polish","pl"},{"Swedish","sv"}};
        String preferred = Locale.getDefault().getLanguage();
        int focus = 0;
        for (int i=0; i<languages.length; i++) {
            String[] language = languages[i];
            if (preferred.equals(language[1])) focus = i;
            addChoice(language[0], () -> searchSubtitleLanguage(language[1]), preferred.equals(language[1]));
        }
        addChoice("Cancel", this::closeChooser, false);
        choiceRows.getChildAt(focus).requestFocus();
    }

    private void subtitleMessage(String text) {
        TextView info = label(text, 17, MUTED);
        info.setPadding(0, dp(12), 0, dp(12));
        choiceRows.addView(info);
    }

    private void showSubtitleProblem(String caption) {
        openChooser("subtitle_results", "Find subtitles online");
        subtitleMessage(caption);
        addChoice("Choose language / retry", this::showSubtitleLanguages, true);
        addChoice("Return to playback", this::closeChooser, false);
        choiceRows.getChildAt(1).requestFocus();
    }

    private boolean currentSubtitleTask(int generation) {
        return !released && !failed && generation == subtitleGeneration &&
                subtitleWorkflow && player != null;
    }

    private void searchSubtitleLanguage(String language) {
        cancelSubtitleTask();
        int generation = subtitleGeneration;
        openChooser("subtitle_search", "Searching Plex subtitles…");
        subtitleMessage("Looking for matching releases through Plex.");
        addChoice("Cancel", this::closeChooser, false);
        choiceRows.getChildAt(1).requestFocus();
        subtitleTask = subtitleWorker.submit(() -> {
            try {
                List<PlexSubtitleSearch.Match> matches = subtitleSearch.search(language);
                handler.post(() -> {
                    if (!currentSubtitleTask(generation)) return;
                    openChooser("subtitle_results", "Choose a matching subtitle");
                    if (matches.isEmpty()) subtitleMessage("No compatible subtitle matches found.");
                    for (PlexSubtitleSearch.Match match : matches)
                        addChoice(match.caption(), () -> downloadSubtitle(match), false);
                    addChoice("Change language", this::showSubtitleLanguages, matches.isEmpty());
                    addChoice("Cancel", this::closeChooser, false);
                    choiceRows.getChildAt(matches.isEmpty() ? 1 : 0).requestFocus();
                });
            } catch (Exception error) {
                handler.post(() -> {
                    if (currentSubtitleTask(generation)) showSubtitleProblem("Plex subtitle search unavailable. Check server access and try again.");
                });
            }
        });
    }

    private void downloadSubtitle(PlexSubtitleSearch.Match match) {
        cancelSubtitleTask();
        int generation = subtitleGeneration;
        openChooser("subtitle_download", "Downloading subtitle…");
        subtitleMessage("Waiting for Plex to attach the selected subtitle.");
        addChoice("Cancel", this::closeChooser, false);
        choiceRows.getChildAt(1).requestFocus();
        subtitleTask = subtitleWorker.submit(() -> {
            try {
                PlexSubtitleSearch.Match attached = subtitleSearch.download(match);
                handler.post(() -> {
                    if (currentSubtitleTask(generation)) applyDownloadedSubtitle(attached);
                });
            } catch (Exception error) {
                handler.post(() -> {
                    if (currentSubtitleTask(generation)) showSubtitleProblem("Subtitle download could not be confirmed. Try another match or return to playback.");
                });
            }
        });
    }

    private void applyDownloadedSubtitle(PlexSubtitleSearch.Match match) {
        if (player == null || released || failed) return;
        int position = effectivePosition();
        boolean resumeAfter = resumeAfterSubtitleSearch;
        // Keep the current playback position before changing the source.
        lastPosition = position;
        bookmark.save(position, durationMs(), true);
        MediaItem.SubtitleConfiguration selected = match.configuration(request.server);
        activeSubtitles.removeIf(existing -> existing.uri.equals(selected.uri));
        activeSubtitles.add(selected);
        pendingSubtitleLabel = match.trackLabel();
        replacingMedia = true;
        playbackInitializing = true;
        prepared = false;
        buffering = true;
        // Closing the chooser must not start the old source before replacement.
        resumeAfterSubtitleSearch = false;
        closeChooser();
        showMessage("Loading downloaded subtitle…", true);
        try {
            player.setTrackSelectionParameters(player.getTrackSelectionParameters().buildUpon()
                    .clearOverridesOfType(C.TRACK_TYPE_TEXT)
                    .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
                    .setPreferredTextLanguage(match.language.isEmpty() ? null : match.language)
                    .build());
            MediaItem updated = currentMedia();
            player.setMediaItem(updated, position);
            playRequested = resumeAfter;
            player.setPlayWhenReady(resumeAfter);
            player.prepare();
        } catch (RuntimeException error) {
            playbackInitializing = false;
            replacingMedia = false;
            showFailure();
        }
    }

    private void activatePendingSubtitle(Tracks tracks) {
        if (pendingSubtitleLabel.isEmpty()) return;
        for (Tracks.Group group : tracks.getGroups()) {
            if (group.getType() != C.TRACK_TYPE_TEXT) continue;
            for (int i=0; i<group.length; i++) {
                if (group.isTrackSupported(i) && pendingSubtitleLabel.equals(group.getTrackFormat(i).label)) {
                    pendingSubtitleLabel = "";
                    player.setTrackSelectionParameters(player.getTrackSelectionParameters().buildUpon()
                            .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
                            .setOverrideForType(new TrackSelectionOverride(group.getMediaTrackGroup(), i)).build());
                    return;
                }
            }
        }
    }

    private int durationMs() {
        if (player == null) return lastDuration;
        long duration = player.getDuration();
        if (duration > 0 && duration != C.TIME_UNSET) lastDuration = PlaybackMath.boundedTime(duration);
        return lastDuration;
    }

    private void sendProgress(String state, boolean force) {
        if (completedPlayback || player == null || (!startedPlayback && !prepared)) return;
        int duration = durationMs();
        // While reloading/taking focus, Media3 may briefly expose a zero
        // position; never let that erase the last confirmed checkpoint.
        int current = PlaybackMath.boundedTime(player.getCurrentPosition());
        current = PlaybackMath.checkpointPosition(current, lastPosition);
        if (playbackInitializing && !startedPlayback) return;
        lastPosition = current;
        long now = android.os.SystemClock.uptimeMillis();
        boolean durable = force && ("paused".equals(state) || "stopped".equals(state));
        if (!request.isAlternateProvider() && (force || now - lastBookmarkWrite >= 2000)) {
            bookmark.save(current, duration, durable);
            lastBookmarkWrite = now;
        }
        if (duration <= 0) return;
        if (!force && state.equals(lastState) && now - lastReport < 10000) return;
        if (force && state.equals(lastState) && now - lastReport < 500 && !"stopped".equals(state)) return;
        lastReport = now;
        lastState = state;
        progress.report(state, current, duration);
    }

    private void checkpointAndPause() {
        if (released || player == null || completedPlayback) return;
        if (subtitleWorkflow) resumeAfterSubtitleSearch = false;
        sendProgress("paused", true);
        playRequested = false;
        player.setPlayWhenReady(false);
        refreshControls();
    }

    private int dp(int amount) {
        return Math.round(amount * getContext().getResources().getDisplayMetrics().density);
    }

    private GradientDrawable card(int fill, int border, int radius, int stroke) {
        GradientDrawable shape = new GradientDrawable();
        shape.setColor(fill);
        shape.setCornerRadius(dp(radius));
        shape.setStroke(dp(stroke), border);
        return shape;
    }

    private StateListDrawable focusBackground(boolean primary, boolean slider) {
        StateListDrawable states = new StateListDrawable();
        int fill = slider ? Color.TRANSPARENT : (primary ? GOLD : PANEL);
        states.addState(new int[]{-android.R.attr.state_enabled},
                card(slider ? Color.TRANSPARENT : NAVY, 0xff26374b, 10, 1));
        states.addState(new int[]{android.R.attr.state_focused},
                card(fill, CREAM, 10, 3));
        states.addState(new int[]{android.R.attr.state_pressed},
                card(fill, GOLD, 10, 3));
        states.addState(new int[]{}, card(fill, slider ? Color.TRANSPARENT : 0xff36516d, 10, 1));
        return states;
    }

    private TextView label(String value, int size, int color) {
        TextView text = new TextView(getContext());
        text.setText(value);
        text.setTextSize(size);
        text.setTextColor(color);
        return text;
    }

    private Button action(String caption, boolean primary, Runnable onClick) {
        Button button = new Button(getContext());
        button.setId(View.generateViewId());
        button.setAllCaps(false);
        button.setText(caption);
        button.setTextSize(16);
        button.setTypeface(Typeface.DEFAULT, Typeface.BOLD);
        button.setTextColor(new android.content.res.ColorStateList(
                new int[][]{{-android.R.attr.state_enabled}, {}},
                new int[]{MUTED, primary ? NAVY : CREAM}));
        button.setMinWidth(0);
        button.setMinimumWidth(0);
        button.setMinHeight(dp(48));
        button.setPadding(dp(6), 0, dp(6), 0);
        button.setBackgroundTintList(null);
        button.setBackground(focusBackground(primary, false));
        button.setFocusable(true);
        button.setOnClickListener(view -> {
            onClick.run();
            if (!released) scheduleHide();
        });
        return button;
    }

    private void addButton(LinearLayout row, Button button, float weight) {
        button.setTextSize(14);
        button.setSingleLine(true);
        button.setEllipsize(TextUtils.TruncateAt.END);
        LinearLayout.LayoutParams layout = new LinearLayout.LayoutParams(0, dp(48), weight);
        layout.setMargins(dp(2), dp(2), dp(2), 0);
        row.addView(button, layout);
    }

    private void showMessage(String text, boolean loading) {
        message.setText(text);
        spinner.setVisibility(loading ? View.VISIBLE : View.GONE);
        if (choiceMode.isEmpty()) messagePanel.setVisibility(View.VISIBLE);
    }

    private void hideMessage() { messagePanel.setVisibility(View.GONE); }

    private void showFailure() {
        if (released || failed) return;
        failed = true;
        buffering = false;
        playRequested = false;
        sendProgress("stopped", true);
        if (player != null) player.setPlayWhenReady(false);
        handler.removeCallbacks(hideControls);
        refreshControls();
        choiceMode = "";
        choicePanel.setVisibility(View.GONE);
        showMessage(request.isDemo() ? "Bundled demo playback unavailable. Try another sample or update the app." : request.isAlternateProvider() ? "Direct playback unavailable. Check the server connection or try another title." :
                request.isTrailer ? "This trailer couldn’t be played from Plex." :
                "Playback unavailable. Try a different quality in More, or exit playback.", false);
        revealControls(true);
        (more.isEnabled() ? more : exit).requestFocus();
    }

    private boolean seekable() {
        return player != null && prepared && !failed && player.isCurrentMediaItemSeekable() && durationMs() > 0;
    }

    private void refreshControls() {
        boolean ready = prepared && !failed;
        boolean canSeek = seekable();
        play.setEnabled(ready);
        rewind.setEnabled(canSeek);
        forward.setEnabled(canSeek);
        PlaybackRequest.Marker marker = activeMarker();
        markerButton.setVisibility(ready && marker != null ? View.VISIBLE : View.GONE);
        if (marker != null) markerButton.setText("Skip " + marker.type);
        subtitles.setNextFocusRightId(markerButton.getVisibility() == View.VISIBLE ? markerButton.getId() : more.getId());
        more.setNextFocusLeftId(markerButton.getVisibility() == View.VISIBLE ? markerButton.getId() : subtitles.getId());
        more.setEnabled(player != null);
        audio.setEnabled(ready && hasTrack(C.TRACK_TYPE_AUDIO));
        subtitles.setEnabled(ready);
        String audioLabel = "Audio: " + selectedTrackName(C.TRACK_TYPE_AUDIO, "Automatic");
        String selectedSubtitle = selectedTrackName(C.TRACK_TYPE_TEXT, "Off");
        String subtitleLabel = request.isAudio ? "Speed: " + listeningSpeed + "x" :
                "Subtitles: " + selectedSubtitle;
        audio.setText(compactControls ? "Audio" : audioLabel);
        audio.setContentDescription(audioLabel);
        subtitles.setText(compactControls && !request.isAudio ? ("Off".equals(selectedSubtitle) ? "Subs: Off" : "Subs: On") : subtitleLabel);
        subtitles.setContentDescription(subtitleLabel);
        if (compactControls) updateCompactFocus();
        seek.setEnabled(canSeek);
        play.setText(playRequested && !failed ? "Pause" : "Play");
        if (!ready || !canSeek) total.setText("--:--");
        View focus = getCurrentFocus();
        if (chrome.getVisibility() == View.VISIBLE && focus != null && !focus.isEnabled())
            (ready ? play : more.isEnabled() ? more : exit).requestFocus();
    }

    private void updateCompactFocus() {
        Button[] row = markerButton.getVisibility() == View.VISIBLE ?
                new Button[]{rewind, play, forward, audio, subtitles, markerButton, more, exit} :
                new Button[]{rewind, play, forward, audio, subtitles, more, exit};
        for (int i = 0; i < row.length; i++) {
            row[i].setNextFocusLeftId(row[Math.max(0, i - 1)].getId());
            row[i].setNextFocusRightId(row[Math.min(row.length - 1, i + 1)].getId());
            row[i].setNextFocusUpId(seek.getId());
            row[i].setNextFocusDownId(row[i].getId());
        }
        seek.setNextFocusDownId(play.getId());
    }

    private void setPlaying(boolean value) {
        if (!prepared || failed || released) return;
        playRequested = value;
        player.setPlayWhenReady(value);
        refreshControls();
        revealControls(false);
    }

    private void togglePlayback() { setPlaying(!playRequested); }

    private int effectivePosition() {
        return player == null ? 0 : PlaybackMath.boundedTime(player.getCurrentPosition());
    }

    private void skip(int delta) {
        if (seekable()) seekTo(PlaybackMath.seekTarget(effectivePosition(), delta, durationMs()));
    }

    private void seekTo(int target) {
        if (!seekable()) return;
        int position = PlaybackMath.seekTarget(target, 0, durationMs());
        lastPosition = position;
        player.seekTo(position);
        seek.setProgress(position);
        elapsed.setText(PlaybackMath.timeLabel(position));
        sendProgress(playRequested ? "playing" : "paused", true);
    }

    private final Runnable tick = new Runnable() {
        @Override public void run() {
            if (released || !isShowing()) return;
            refreshControls();
            if (seekable()) {
                int duration = durationMs();
                int position = PlaybackMath.seekTarget(effectivePosition(), 0, duration);
                if (!dragging) {
                    seek.setMax(duration);
                    seek.setKeyProgressIncrement(10000);
                    seek.setProgress(position);
                    elapsed.setText(PlaybackMath.timeLabel(position));
                }
                total.setText(PlaybackMath.timeLabel(duration));
            }
            if (startedPlayback && player != null && !failed)
                sendProgress(player.isPlaying() ? "playing" : (playRequested && buffering ? "buffering" : "paused"), false);
            handler.postDelayed(this, 500);
        }
    };

    private final Runnable hideControls = this::hideWhenIdle;

    private void hideWhenIdle() {
        if (released || !choiceMode.isEmpty() || !prepared || failed || buffering || dragging || !playRequested || (player == null || !player.isPlaying()))
            return;
        dismissControls();
    }

    private void dismissControls() {
        handler.removeCallbacks(hideControls);
        if (chrome.getVisibility() == View.VISIBLE) {
            lastFocus = getCurrentFocus();
            chrome.setVisibility(View.GONE);
            frame.requestFocus();
        }
    }

    private void handlePlaybackBack() {
        if (!choiceMode.isEmpty()) {
            // The initial resume prompt has no active playback to return to.
            if ("resume".equals(choiceMode)) {
                closeChooser();
                return;
            }
            closeChooser();
            dismissControls();
        } else if (chrome.getVisibility() == View.VISIBLE) {
            dismissControls();
        } else {
            dismiss();
        }
    }

    private void scheduleHide() {
        handler.removeCallbacks(hideControls);
        if (!request.isAudio && !released && choiceMode.isEmpty() && prepared && !failed && !buffering && !dragging && playRequested)
            handler.postDelayed(hideControls, HIDE_AFTER_MS);
    }

    private void revealControls(boolean focus) {
        if (released || !choiceMode.isEmpty()) return;
        boolean wasHidden = chrome.getVisibility() != View.VISIBLE;
        chrome.setVisibility(View.VISIBLE);
        if (focus || wasHidden) {
            if (lastFocus != null && lastFocus.isEnabled() && lastFocus != frame && lastFocus.isShown())
                lastFocus.requestFocus();
            else (prepared && !failed ? play : exit).requestFocus();
        }
        scheduleHide();
    }

    private boolean navigationKey(int code) {
        return code == KeyEvent.KEYCODE_DPAD_UP || code == KeyEvent.KEYCODE_DPAD_DOWN ||
                code == KeyEvent.KEYCODE_DPAD_LEFT || code == KeyEvent.KEYCODE_DPAD_RIGHT ||
                code == KeyEvent.KEYCODE_DPAD_CENTER || code == KeyEvent.KEYCODE_ENTER ||
                code == KeyEvent.KEYCODE_NUMPAD_ENTER || code == KeyEvent.KEYCODE_BUTTON_A ||
                code == KeyEvent.KEYCODE_SPACE;
    }

    @Override public boolean dispatchKeyEvent(KeyEvent event) {
        int code = event.getKeyCode();
        boolean down = event.getAction() == KeyEvent.ACTION_DOWN;
        if (code == KeyEvent.KEYCODE_BACK || code == KeyEvent.KEYCODE_BUTTON_B ||
                code == KeyEvent.KEYCODE_ESCAPE) {
            if (event.getAction() == KeyEvent.ACTION_UP && !event.isCanceled()) handlePlaybackBack();
            return true;
        }
        if (!choiceMode.isEmpty() && code == KeyEvent.KEYCODE_BUTTON_A && getCurrentFocus() instanceof Button) {
            if (event.getAction() == KeyEvent.ACTION_UP && !event.isCanceled())
                getCurrentFocus().performClick();
            return true;
        }
        if (!choiceMode.isEmpty()) return super.dispatchKeyEvent(event);
        // Media Stop is an explicit stop command, unlike Back.
        if (code == KeyEvent.KEYCODE_MEDIA_STOP) {
            if (event.getAction() == KeyEvent.ACTION_UP && !event.isCanceled()) dismiss();
            return true;
        }
        if (code == revealKey) {
            if (event.getAction() == KeyEvent.ACTION_UP) revealKey = KeyEvent.KEYCODE_UNKNOWN;
            return true;
        }
        if (navigationKey(code) && chrome.getVisibility() != View.VISIBLE && down) {
            revealKey = code;
            revealControls(true);
            return true;
        }
        if (navigationKey(code)) scheduleHide();
        if (code == KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE || code == KeyEvent.KEYCODE_BUTTON_START ||
                code == KeyEvent.KEYCODE_MEDIA_PLAY || code == KeyEvent.KEYCODE_MEDIA_PAUSE) {
            if (down && event.getRepeatCount() == 0) {
                if (code == KeyEvent.KEYCODE_MEDIA_PLAY) setPlaying(true);
                else if (code == KeyEvent.KEYCODE_MEDIA_PAUSE) setPlaying(false);
                else togglePlayback();
                revealControls(false);
            }
            return true;
        }
        if (code == KeyEvent.KEYCODE_MEDIA_REWIND || code == KeyEvent.KEYCODE_BUTTON_L1 ||
                code == KeyEvent.KEYCODE_MEDIA_FAST_FORWARD || code == KeyEvent.KEYCODE_BUTTON_R1) {
            if (down && event.getRepeatCount() == 0) {
                skip(code == KeyEvent.KEYCODE_MEDIA_REWIND || code == KeyEvent.KEYCODE_BUTTON_L1 ? -10000 : 30000);
                revealControls(false);
            }
            return true;
        }
        if (code == KeyEvent.KEYCODE_BUTTON_A && getCurrentFocus() instanceof Button) {
            if (event.getAction() == KeyEvent.ACTION_UP && !event.isCanceled())
                getCurrentFocus().performClick();
            return true;
        }
        return super.dispatchKeyEvent(event);
    }

    @Override public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus) {
            receivedFocus = true;
        } else if (receivedFocus && !released && !failed) {
            checkpointAndPause();
            revealControls(false);
        }
    }

    private void cleanUp() {
        if (released) return;
        sendProgress("stopped", true);
        released = true;
        cancelSubtitleTask();
        subtitleWorker.shutdownNow();
        stopTranscode();
        if (lifecycleRegistered) {
            activity.getApplication().unregisterActivityLifecycleCallbacks(lifecycle);
            lifecycleRegistered = false;
        }
        handler.removeCallbacksAndMessages(null);
        try {
            video.setPlayer(null);
            if (player != null) player.release();
        } finally {
            player = null;
            headers.clear();
            release.run();
        }
    }

    @Override protected void onStop() {
        checkpointAndPause();
        super.onStop();
    }

    @Override public void onBackPressed() {
        handlePlaybackBack();
    }

    @Override public void dismiss() {
        try { cleanUp(); }
        finally { super.dismiss(); }
    }
}
