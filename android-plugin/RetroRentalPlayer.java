package com.svenblitz.retrorental;

import android.app.Activity;
import android.app.Dialog;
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
import androidx.media3.datasource.DefaultHttpDataSource;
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
    private static final long HIDE_AFTER_MS = 5000;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final FrameLayout frame;
    private final PlayerView video;
    private ExoPlayer player;
    private final LinearLayout chrome;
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
    private final LinearLayout choicePanel;
    private final LinearLayout choiceRows;
    private final TextView choiceTitle;
    private final PlaybackRequest request;
    private final PlexPlaybackProgress progress;
    private final LocalPlaybackBookmark bookmark;
    private final int resumePosition;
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

    RetroRentalPlayer(Activity activity, PlaybackRequest request, String token, Runnable release) {
        super(activity, android.R.style.Theme_Material_NoActionBar_Fullscreen);
        this.request = request;
        this.progress = new PlexPlaybackProgress(request, token);
        this.bookmark = new LocalPlaybackBookmark(activity, request.scope, request.ratingKey, request.viewCount);
        this.resumePosition = bookmark.resolve(request.resumeMs, request.durationMs, request.viewedAt);
        this.lastDuration = request.durationMs;
        String title = request.title;
        this.release = release;
        headers.put("X-Plex-Token", token);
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
        chrome.setPadding(dp(20), dp(12), dp(20), dp(14));
        chrome.setBackgroundColor(0xe8101d32);
        View rule = new View(activity);
        rule.setBackgroundColor(GOLD);
        chrome.addView(rule, new LinearLayout.LayoutParams(-1, dp(2)));
        TextView heading = label(title == null || title.trim().isEmpty() ? "Retro Rental" : title, 21, CREAM);
        heading.setTypeface(Typeface.DEFAULT, Typeface.BOLD);
        heading.setSingleLine(true);
        heading.setEllipsize(TextUtils.TruncateAt.END);
        heading.setPadding(0, dp(8), 0, dp(4));
        chrome.addView(heading, new LinearLayout.LayoutParams(-1, -2));

        LinearLayout timeline = new LinearLayout(activity);
        timeline.setGravity(Gravity.CENTER_VERTICAL);
        elapsed = label("0:00", 15, CREAM);
        elapsed.setGravity(Gravity.START | Gravity.CENTER_VERTICAL);
        timeline.addView(elapsed, new LinearLayout.LayoutParams(dp(78), dp(48)));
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
        total = label("--:--", 15, MUTED);
        total.setGravity(Gravity.END | Gravity.CENTER_VERTICAL);
        timeline.addView(total, new LinearLayout.LayoutParams(dp(78), dp(48)));
        chrome.addView(timeline, new LinearLayout.LayoutParams(-1, -2));

        LinearLayout tracks = new LinearLayout(activity);
        tracks.setGravity(Gravity.CENTER_VERTICAL);
        audio = action("Audio", false, () -> showTrackChoices(C.TRACK_TYPE_AUDIO));
        subtitles = action("Subtitles: Off", false, () -> showTrackChoices(C.TRACK_TYPE_TEXT));
        audio.setSingleLine(true);
        audio.setEllipsize(TextUtils.TruncateAt.END);
        subtitles.setSingleLine(true);
        subtitles.setEllipsize(TextUtils.TruncateAt.END);
        addButton(tracks, audio, 1f);
        addButton(tracks, subtitles, 1f);
        chrome.addView(tracks, new LinearLayout.LayoutParams(-1, -2));

        LinearLayout buttons = new LinearLayout(activity);
        buttons.setGravity(Gravity.CENTER_VERTICAL);
        rewind = action("−10 sec", false, () -> skip(-10000));
        play = action("Pause", true, this::togglePlayback);
        forward = action("+30 sec", false, () -> skip(30000));
        exit = action("Exit playback", false, this::dismiss);
        addButton(buttons, rewind, 1f);
        addButton(buttons, play, 1.15f);
        addButton(buttons, forward, 1f);
        addButton(buttons, exit, 1.65f);
        chrome.addView(buttons, new LinearLayout.LayoutParams(-1, -2));
        frame.addView(chrome, new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM));

        Button[] row = {rewind, play, forward, exit};
        for (int i = 0; i < row.length; i++) {
            row[i].setNextFocusLeftId(row[Math.max(0, i - 1)].getId());
            row[i].setNextFocusRightId(row[Math.min(row.length - 1, i + 1)].getId());
            row[i].setNextFocusUpId((i < 2 ? audio : subtitles).getId());
            row[i].setNextFocusDownId(row[i].getId());
        }
        audio.setNextFocusLeftId(audio.getId());
        audio.setNextFocusRightId(subtitles.getId());
        subtitles.setNextFocusLeftId(audio.getId());
        subtitles.setNextFocusRightId(subtitles.getId());
        audio.setNextFocusUpId(seek.getId());
        subtitles.setNextFocusUpId(seek.getId());
        audio.setNextFocusDownId(play.getId());
        subtitles.setNextFocusDownId(exit.getId());
        seek.setNextFocusDownId(audio.getId());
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
        Window window = getWindow();
        if (window != null) {
            window.setLayout(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT);
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON |
                            WindowManager.LayoutParams.FLAG_FULLSCREEN);
        }
        exit.requestFocus();
        if (resumePosition > 0) {
            openChooser("resume", "Continue watching?");
            addChoice("Resume from " + PlaybackMath.timeLabel(resumePosition), () -> startAt(resumePosition), true);
            addChoice("Start from beginning", () -> startAt(0), false);
            addChoice("Exit playback", this::dismiss, false);
            choiceRows.getChildAt(0).requestFocus();
        } else {
            startAt(0);
        }
    }

    private void startAt(int offset) {
        if (released || player != null) return;
        choicePanel.setVisibility(View.GONE);
        choiceMode = "";
        chrome.setVisibility(View.VISIBLE);
        showMessage("Preparing playback…", true);
        exit.requestFocus();
        try {
            DefaultHttpDataSource.Factory http = new DefaultHttpDataSource.Factory()
                    .setDefaultRequestProperties(headers)
                    .setAllowCrossProtocolRedirects(false)
                    .setUserAgent("Retro Rental");
            player = new ExoPlayer.Builder(getContext())
                    .setMediaSourceFactory(new DefaultMediaSourceFactory(http))
                    .build();
            player.setAudioAttributes(AudioAttributes.DEFAULT, true);
            player.setHandleAudioBecomingNoisy(true);
            player.setTrackSelectionParameters(player.getTrackSelectionParameters().buildUpon()
                    .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, !request.enableSubtitles).build());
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
                            bookmark.save(duration, duration);
                            progress.report("stopped", duration, duration);
                        }
                        dismiss();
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
                    if (!released && !failed) refreshControls();
                }
                @Override public void onPlayerError(PlaybackException error) { showFailure(); }
            });
            video.setPlayer(player);
            player.setMediaItem(request.mediaItem(), offset);
            player.setPlayWhenReady(playRequested);
            player.prepare();
            handler.post(tick);
        } catch (RuntimeException ignored) {
            showFailure();
        }
    }

    private void openChooser(String mode, String title) {
        choiceMode = mode;
        choiceOrigin = getCurrentFocus();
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
        choiceMode = "";
        choicePanel.setVisibility(View.GONE);
        chrome.setVisibility(View.VISIBLE);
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
            TextView none = label(text ? "No compatible subtitles. Exit playback and use Find subtitles on the title page." : "No compatible audio tracks are available.", 17, MUTED);
            none.setPadding(0, dp(12), 0, dp(12));
            choiceRows.addView(none);
        }
        addChoice("Cancel", this::closeChooser, false);
        choiceRows.getChildAt(0).requestFocus();
    }

    private int durationMs() {
        if (player == null) return lastDuration;
        long duration = player.getDuration();
        if (duration > 0 && duration != C.TIME_UNSET) lastDuration = PlaybackMath.boundedTime(duration);
        return lastDuration;
    }

    private void sendProgress(String state, boolean force) {
        if (!startedPlayback || completedPlayback || player == null) return;
        int duration = durationMs();
        if (duration <= 0) return;
        int current = PlaybackMath.boundedTime(player.getCurrentPosition());
        if (failed && current == 0) current = lastPosition;
        lastPosition = current;
        long now = android.os.SystemClock.uptimeMillis();
        if (force || now - lastBookmarkWrite >= 5000) {
            bookmark.save(current, duration);
            lastBookmarkWrite = now;
        }
        if (!force && state.equals(lastState) && now - lastReport < 10000) return;
        if (force && state.equals(lastState) && now - lastReport < 500) return;
        lastReport = now;
        lastState = state;
        progress.report(state, current, duration);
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
        LinearLayout.LayoutParams layout = new LinearLayout.LayoutParams(0, dp(50), weight);
        layout.setMargins(dp(4), dp(4), dp(4), 0);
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
        showMessage("Playback unavailable. This format may require transcoding.\nExit playback to return to the title.", false);
        revealControls(true);
        exit.requestFocus();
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
        audio.setEnabled(ready && hasTrack(C.TRACK_TYPE_AUDIO));
        subtitles.setEnabled(ready);
        audio.setText("Audio: " + selectedTrackName(C.TRACK_TYPE_AUDIO, "Automatic"));
        subtitles.setText("Subtitles: " + selectedTrackName(C.TRACK_TYPE_TEXT, "Off"));
        seek.setEnabled(canSeek);
        play.setText(playRequested && !failed ? "Pause" : "Play");
        if (!ready || !canSeek) total.setText("--:--");
        View focus = getCurrentFocus();
        if (chrome.getVisibility() == View.VISIBLE && focus != null && !focus.isEnabled())
            (ready ? play : exit).requestFocus();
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
        lastFocus = getCurrentFocus();
        chrome.setVisibility(View.GONE);
        frame.requestFocus();
    }

    private void scheduleHide() {
        handler.removeCallbacks(hideControls);
        if (!released && choiceMode.isEmpty() && prepared && !failed && !buffering && !dragging && playRequested)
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
        if (!choiceMode.isEmpty() && (code == KeyEvent.KEYCODE_BACK ||
                code == KeyEvent.KEYCODE_BUTTON_B || code == KeyEvent.KEYCODE_ESCAPE)) {
            if (event.getAction() == KeyEvent.ACTION_UP && !event.isCanceled()) closeChooser();
            return true;
        }
        if (!choiceMode.isEmpty() && code == KeyEvent.KEYCODE_BUTTON_A && getCurrentFocus() instanceof Button) {
            if (event.getAction() == KeyEvent.ACTION_UP && !event.isCanceled())
                getCurrentFocus().performClick();
            return true;
        }
        if (!choiceMode.isEmpty()) return super.dispatchKeyEvent(event);
        // Android Back uses the dialog's normal cancel action (no controller popup).
        // Controller B and Escape explicitly dismiss from either overlay state.
        if (code == KeyEvent.KEYCODE_BUTTON_B || code == KeyEvent.KEYCODE_ESCAPE ||
                code == KeyEvent.KEYCODE_MEDIA_STOP) {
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
        } else if (receivedFocus && !released && !failed && playRequested) {
            // Going Home, locking the phone or changing apps should not keep playing audio,
            // even if the player was still preparing when the window lost focus.
            playRequested = false;
            if (player != null) player.setPlayWhenReady(false);
            refreshControls();
            revealControls(false);
        }
    }

    private void cleanUp() {
        if (released) return;
        sendProgress("stopped", true);
        released = true;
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

    @Override public void onBackPressed() {
        if (!choiceMode.isEmpty()) closeChooser();
        else dismiss();
    }

    @Override public void dismiss() {
        try { super.dismiss(); }
        finally { cleanUp(); }
    }
}
