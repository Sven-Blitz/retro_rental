package com.svenblitz.retrorental;

import android.app.Activity;
import android.app.Dialog;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.StateListDrawable;
import android.media.MediaPlayer;
import android.net.Uri;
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
import android.widget.VideoView;

import java.util.HashMap;
import java.util.Map;

/** Native fullscreen direct-play window, with one focusable controller in the dialog. */
final class RetroRentalPlayer extends Dialog {
    private static final int NAVY = 0xff101d32;
    private static final int PANEL = 0xff172b44;
    private static final int GOLD = 0xffefbd56;
    private static final int CREAM = 0xfff6eddc;
    private static final int MUTED = 0xffa9bbd1;
    private static final long HIDE_AFTER_MS = 5000;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final FrameLayout frame;
    private final VideoView video;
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
    private final Runnable release;
    private final Uri uri;
    private final Map<String, String> headers = new HashMap<>();
    private boolean prepared;
    private boolean buffering;
    private boolean failed;
    private boolean dragging;
    private boolean released;
    private boolean playRequested = true;
    private boolean receivedFocus;
    private int revealKey = KeyEvent.KEYCODE_UNKNOWN;
    private int pendingSeek = -1;
    private long seekStarted;
    private View lastFocus;

    RetroRentalPlayer(Activity activity, Uri uri, String token, String title, Runnable release) {
        super(activity, android.R.style.Theme_Material_NoActionBar_Fullscreen);
        this.uri = uri;
        this.release = release;
        headers.put("X-Plex-Token", token);
        setCancelable(true);
        setCanceledOnTouchOutside(false);

        frame = new FrameLayout(activity);
        frame.setBackgroundColor(Color.BLACK);
        frame.setFocusableInTouchMode(true);
        frame.setId(View.generateViewId());

        video = new VideoView(activity);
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
            row[i].setNextFocusUpId(seek.getId());
            row[i].setNextFocusDownId(row[i].getId());
        }
        seek.setNextFocusDownId(play.getId());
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

        video.setOnPreparedListener(player -> {
            if (released || failed) return;
            prepared = true;
            buffering = false;
            hideMessage();
            refreshControls();
            if (playRequested) video.start();
            else video.pause();
            revealControls(true);
        });
        video.setOnInfoListener((player, what, extra) -> {
            if (released || failed) return true;
            if (what == MediaPlayer.MEDIA_INFO_BUFFERING_START) {
                buffering = true;
                showMessage("Buffering…", true);
                revealControls(false);
            } else if (what == MediaPlayer.MEDIA_INFO_BUFFERING_END ||
                    (prepared && what == MediaPlayer.MEDIA_INFO_VIDEO_RENDERING_START)) {
                buffering = false;
                hideMessage();
                scheduleHide();
            }
            return true;
        });
        video.setOnErrorListener((player, what, extra) -> {
            showFailure();
            return true;
        });
        video.setOnCompletionListener(player -> dismiss());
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
        try {
            video.setVideoURI(uri, headers);
            video.start();
            handler.post(tick);
        } catch (RuntimeException ignored) {
            showFailure();
        }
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
        messagePanel.setVisibility(View.VISIBLE);
    }

    private void hideMessage() { messagePanel.setVisibility(View.GONE); }

    private void showFailure() {
        if (released || failed) return;
        failed = true;
        buffering = false;
        playRequested = false;
        pendingSeek = -1;
        handler.removeCallbacks(hideControls);
        showMessage("Playback unavailable. This format may require transcoding.\nExit playback to return to the title.", false);
        refreshControls();
        revealControls(true);
        exit.requestFocus();
    }

    private boolean seekable() {
        return prepared && !failed && video.getDuration() > 0;
    }

    private void refreshControls() {
        boolean ready = prepared && !failed;
        boolean canSeek = seekable();
        play.setEnabled(ready);
        rewind.setEnabled(canSeek && video.canSeekBackward());
        forward.setEnabled(canSeek && video.canSeekForward());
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
        if (value) video.start();
        else video.pause();
        refreshControls();
        revealControls(false);
    }

    private void togglePlayback() { setPlaying(!playRequested); }

    private int effectivePosition() {
        int position = Math.max(0, video.getCurrentPosition());
        if (pendingSeek >= 0) {
            // VideoView seeks asynchronously. Keep the requested position until
            // it catches up so repeated skips accumulate rather than cancel out.
            if (Math.abs((long) position - pendingSeek) <= 1500 ||
                    android.os.SystemClock.uptimeMillis() - seekStarted > 2500) {
                pendingSeek = -1;
            } else {
                return pendingSeek;
            }
        }
        return position;
    }

    private void skip(int delta) {
        if (!seekable()) return;
        if ((delta < 0 && !video.canSeekBackward()) ||
                (delta > 0 && !video.canSeekForward())) return;
        seekTo(PlaybackMath.seekTarget(effectivePosition(), delta, video.getDuration()));
    }

    private void seekTo(int target) {
        if (!seekable()) return;
        int current = effectivePosition();
        if ((target < current && !video.canSeekBackward()) ||
                (target > current && !video.canSeekForward())) return;
        pendingSeek = PlaybackMath.seekTarget(target, 0, video.getDuration());
        seekStarted = android.os.SystemClock.uptimeMillis();
        video.seekTo(pendingSeek);
        seek.setProgress(pendingSeek);
        elapsed.setText(PlaybackMath.timeLabel(pendingSeek));
    }

    private final Runnable tick = new Runnable() {
        @Override public void run() {
            if (released || !isShowing()) return;
            refreshControls();
            if (seekable()) {
                int duration = video.getDuration();
                int position = PlaybackMath.seekTarget(effectivePosition(), 0, duration);
                if (!dragging) {
                    seek.setMax(duration);
                    seek.setKeyProgressIncrement(10000);
                    seek.setProgress(position);
                    elapsed.setText(PlaybackMath.timeLabel(position));
                }
                total.setText(PlaybackMath.timeLabel(duration));
            }
            handler.postDelayed(this, 500);
        }
    };

    private final Runnable hideControls = this::hideWhenIdle;

    private void hideWhenIdle() {
        if (released || !prepared || failed || buffering || dragging || !playRequested || !video.isPlaying())
            return;
        lastFocus = getCurrentFocus();
        chrome.setVisibility(View.GONE);
        frame.requestFocus();
    }

    private void scheduleHide() {
        handler.removeCallbacks(hideControls);
        if (!released && prepared && !failed && !buffering && !dragging && playRequested)
            handler.postDelayed(hideControls, HIDE_AFTER_MS);
    }

    private void revealControls(boolean focus) {
        if (released) return;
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
            video.pause();
            refreshControls();
            revealControls(false);
        }
    }

    private void cleanUp() {
        if (released) return;
        released = true;
        handler.removeCallbacksAndMessages(null);
        video.setOnPreparedListener(null);
        video.setOnInfoListener(null);
        video.setOnErrorListener(null);
        video.setOnCompletionListener(null);
        try { video.stopPlayback(); }
        finally {
            headers.clear();
            release.run();
        }
    }

    @Override public void dismiss() {
        try { super.dismiss(); }
        finally { cleanUp(); }
    }
}
