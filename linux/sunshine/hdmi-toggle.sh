#!/usr/bin/env bash
# Enable or disable the HDMI monitor used for Sunshine streaming.
# On "on", also makes sure hyprpaper is running and sets the wallpaper
# on the HDMI monitor only.
# usage: hdmi-toggle.sh on|off

MON="HDMI-A-1"
MODE="1920x1080@60"
POSITION="-1620x1080"   # below DP-1 (1920x1080 at 0x0)
SCALE="1"
WALLPAPER="/home/tutturuu/Pictures/Wallpapers/1ef932e61e3564d848d8d6c4226e16dd_upscale-20260908-032523.png"
HYPRPAPER_LOG="/tmp/hyprpaper.log"

INACTIVE_OPACITY_ON="1.0"    # while the 2nd monitor is active
INACTIVE_OPACITY_OFF="0.8"   # your normal global value

# Sunshine often runs without the Hyprland environment,
# so locate the runtime dir and the running instance manually.
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
if [ -z "$HYPRLAND_INSTANCE_SIGNATURE" ]; then
    export HYPRLAND_INSTANCE_SIGNATURE="$(ls -t "$XDG_RUNTIME_DIR/hypr" 2>/dev/null | head -1)"
fi

# Start hyprpaper in the background only if it is not already running.
# The log is overwritten on every start. All file descriptors are
# redirected and the process is detached, so Sunshine does not wait for it.
ensure_hyprpaper() {
    if pgrep -x hyprpaper >/dev/null; then
        return 0
    fi

    setsid nohup hyprpaper >"$HYPRPAPER_LOG" 2>&1 </dev/null &

    # Wait until hyprpaper answers over IPC (max ~5 seconds).
    for _ in $(seq 1 25); do
        hyprctl hyprpaper listactive >/dev/null 2>&1 && return 0
        sleep 0.2
    done
    return 1
}

set_inactive_opacity() {
    hyprctl eval "hl.config({ decoration = { inactive_opacity = $1 } })" >/dev/null 2>&1
}

case "$1" in
  on)
    ensure_hyprpaper

    # disabled = false must be explicit, otherwise the previous
    # "disabled = true" rule sticks and the monitor stays off.
    hyprctl eval "hl.monitor({ output = \"$MON\", disabled = false, mode = \"$MODE\", position = \"$POSITION\", scale = \"$SCALE\" })"

    # Wait until the monitor is actually active (max ~5 seconds).
    for _ in $(seq 1 25); do
        hyprctl monitors -j | grep -q "\"name\": \"$MON\"" && break
        sleep 0.2
    done

    # Set the wallpaper only on this monitor. Retry a few times,
    # because hyprpaper may need a moment to notice the new output.
    for _ in $(seq 1 10); do
        hyprctl hyprpaper wallpaper "$MON, $WALLPAPER, cover" >/dev/null 2>&1
        hyprctl hyprpaper listactive 2>/dev/null | grep -q "^$MON:" && break
        sleep 0.3
    done

    # Two monitors active: no window should look "inactive" on either one.
    set_inactive_opacity "$INACTIVE_OPACITY_ON"

    # Give the output a moment to settle before Sunshine starts capturing.
    sleep 1
    ;;
  off)
    # hyprpaper is left running on purpose, so the next "on" is faster.
    hyprctl eval "hl.monitor({ output = \"$MON\", disabled = true })"
    # Back to a single monitor: follow the global setting again.
    set_inactive_opacity "$INACTIVE_OPACITY_OFF"
    ;;
  *)
    echo "usage: $0 on|off"
    exit 1
    ;;
esac