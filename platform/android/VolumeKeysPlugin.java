package com.godot.game;

import android.view.KeyEvent;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.util.Collections;
import java.util.Set;

public final class VolumeKeysPlugin extends GodotPlugin {
    private static final SignalInfo BUTTON = new SignalInfo("volume_button_pressed", Integer.class);
    private volatile boolean captureEnabled;
    private int heldKeys;

    VolumeKeysPlugin(Godot godot) {
        super(godot);
    }

    @Override
    public String getPluginName() {
        return "GremlinVolumeKeys";
    }

    @Override
    public Set<SignalInfo> getPluginSignals() {
        return Collections.singleton(BUTTON);
    }

    @UsedByGodot
    public void set_capture_enabled(boolean enabled) {
        captureEnabled = enabled;
    }

    @Override
    public void onMainPause() {
        captureEnabled = false;
        heldKeys = 0;
    }

    boolean handle(KeyEvent event) {
        int code = event.getKeyCode();
        if (code != KeyEvent.KEYCODE_VOLUME_UP && code != KeyEvent.KEYCODE_VOLUME_DOWN) {
            return false;
        }
        int bit = code == KeyEvent.KEYCODE_VOLUME_UP ? 1 : 2;

        if (event.getAction() == KeyEvent.ACTION_UP && (heldKeys & bit) != 0) {
            heldKeys &= ~bit;
            return true;
        }
        if (event.getAction() != KeyEvent.ACTION_DOWN) {
            return false;
        }
        if ((heldKeys & bit) != 0) {
            return true;
        }
        if (!captureEnabled || event.getRepeatCount() != 0) {
            return false;
        }

        heldKeys |= bit;
        emitSignal(BUTTON, bit == 1 ? 1 : -1);
        return true;
    }
}
