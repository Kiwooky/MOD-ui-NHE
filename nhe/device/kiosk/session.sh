#!/bin/sh
# SPDX-FileCopyrightText: 2026 New Horizon Electronics
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# The kiosk's session on a Raspberry Pi with Patchbox OS / MODEP: MOD's web
# UI full screen in Chromium on the attached display. Runs inside labwc
# (Wayland) or X, as the Pi's user; run.sh starts it, and screen.sh has
# already decided the screen and its turn (/run/nhe-kiosk/screen).
# Settings: /etc/default/nhe-kiosk (written by kiosk/install.sh).
#
# Scale: a browser can't tell how big a screen is, so this works it out
# here and hands Chromium a device scale factor. The panel reports its size
# in mm (from its EDID); from that and the resolution comes the screen's
# pixel density, and SCALE=auto turns that into a factor:
#   density / 150 dpi, between 1 and 1.5, in steps of 0.05, and never so
#   large that fewer than 380 px of height are left for MOD's page.
# 5" 800 x 480 (187 dpi) -> 1.25; 7" 800 x 480 (133 dpi) -> 1;
# 7" 1024 x 600 (170 dpi) -> 1.1; 6.25" 1560 x 720 -> 1.5. Many screens
# (ribbon screens too) report no size or a made-up one (it doesn't match
# their shape, or it's under 3" or over 40"): then 1. Set SCALE=1.25 (or any
# number) to choose it yourself.
#
# Rotation: ROTATE=auto turns a portrait panel (taller than wide, like the
# Waveshare 6.25" 720 x 1560) to landscape, clockwise; others stay as they
# are. normal, left, right or inverted choose it yourself. Touch follows the
# picture; TOUCH=left/right/inverted/normal turns it on its own if it doesn't.

CONF=/etc/default/nhe-kiosk
URL=http://localhost/
SCALE=auto
ROTATE=auto
TOUCH=auto
[ -r "$CONF" ] && . "$CONF"
[ -r /run/nhe-kiosk/screen ] && . /run/nhe-kiosk/screen    # OUTPUT, ROT, TOUCH

log() { echo "[nhe-kiosk] $*"; }

# the factor from "width height width-mm height-mm" (as the screen is turned)
scale_for() {
    echo "$*" | awk '{
        w = $1 + 0; h = $2 + 0; mw = $3 + 0; mh = $4 + 0
        if (!w || !h || !mw || !mh) { print "1 no-size"; exit }
        diag = sqrt(mw * mw + mh * mh) / 25.4
        ratio = (w / h) / (mw / mh)
        # a turned screen may still report its size the unturned way
        if (ratio > 1.15 || ratio < 1 / 1.15) { t = mw; mw = mh; mh = t; ratio = (w / h) / (mw / mh) }
        if (diag < 3 || diag > 40 || ratio > 1.15 || ratio < 1 / 1.15) { print "1 size-looks-wrong"; exit }
        dpi = w / (mw / 25.4)
        s = dpi / 150
        if (s > 1.5) s = 1.5
        if (h / s < 380) s = h / 380
        if (s < 1) s = 1
        s = int(s * 20) / 20
        printf "%.2f %dx%d,%.1fin,%ddpi\n", s, w, h, diag, dpi
    }'
}

if [ -n "$WAYLAND_DISPLAY" ]; then
    # ---- Wayland (labwc) ------------------------------------------------------
    OZONE=--ozone-platform=wayland
    heads() { wlr-randr 2>/dev/null | awk '/^[^ \t]/ { print $1 }'; }
    out=$OUTPUT
    [ -n "$out" ] && heads | grep -qx "$out" || out=$(heads | head -1)
    r=${ROT:-normal}
    if [ -z "$out" ]; then
        log "no screen in wlr-randr"
    else
        # only the kiosk's screen
        for o in $(heads); do [ "$o" = "$out" ] || wlr-randr --output "$o" --off 2>/dev/null; done
        case "$r" in right) t=90 ;; left) t=270 ;; inverted) t=180 ;; *) r=normal; t=normal ;; esac
        wlr-randr --output "$out" --transform "$t" || log "wlr-randr could not turn $out"
        log "screen $out turned $r (transform $t), touch: ${TOUCH:-auto}"
    fi
    auto_scale() {
        set -- $(wlr-randr 2>/dev/null | awk -v out="$out" '
            /^[^ \t]/ { cur = ($1 == out) }
            cur && /Physical size:/ { split($3, p, "x"); mw = p[1]; mh = p[2] }
            cur && / px,/ && /current/ { split($1, m, "x"); w = m[1]; h = m[2] }
            END { print w + 0, h + 0, mw + 0, mh + 0 }')
        # wlr-randr gives the panel's own mode and size: turn them as the picture is
        case "$r" in left|right) scale_for "$2" "$1" "$4" "$3" ;; *) scale_for "$1" "$2" "$3" "$4" ;; esac
    }
else
    # ---- X --------------------------------------------------------------------
    OZONE=""
    # keep the screen on
    xset s off 2>/dev/null
    xset s noblank 2>/dev/null
    xset -dpms 2>/dev/null
    matrix() {   # X's Coordinate Transformation Matrix for a turn
        case "$1" in
            left)     echo "0 -1 1 1 0 0 0 0 1" ;;
            right)    echo "0 1 0 -1 0 1 0 0 1" ;;
            inverted) echo "-1 0 1 0 -1 1 0 0 1" ;;
            *)        echo "1 0 0 0 1 0 0 0 1" ;;
        esac
    }
    rotate_screen() {
        # screen.sh's choice (SCREEN) if X knows it by that name, else the first connected
        out=$OUTPUT
        [ -n "$out" ] && xrandr --query 2>/dev/null | awk -v o="$out" '$1 == o && / connected/ { f = 1 } END { exit !f }' || \
            out=$(xrandr --query 2>/dev/null | awk '/ connected/ { print $1; exit }')
        [ -n "$out" ] || { log "no connected screen to rotate"; return; }
        r=${ROT:-$ROTATE}
        if [ "$r" = auto ]; then
            set -- $(xrandr --query 2>/dev/null | awk '/ connected/ && match($0, /[0-9]+x[0-9]+\+/) { split(substr($0, RSTART, RLENGTH - 1), a, "x"); print a[1], a[2]; exit }')
            if [ -n "$2" ] && [ "$2" -gt "$1" ]; then r=right; else r=normal; fi
        fi
        case "$r" in normal|left|right|inverted) ;; *) log "ROTATE=$ROTATE? Use auto, normal, left, right or inverted."; return ;; esac
        tr=$r
        case "$TOUCH" in normal|left|right|inverted) tr=$TOUCH ;; esac
        m=$(matrix "$tr")
        # only the kiosk's screen: a Pi 3 with fkms reports its composite
        # output (or HDMI with hdmi_force_hotplug) as connected too, and X
        # laid the page's screen out across both
        for o in $(xrandr --query 2>/dev/null | awk '/ connected/ { print $1 }'); do
            [ "$o" = "$out" ] || { xrandr --output "$o" --off 2>/dev/null && log "screen $o off"; }
        done
        xrandr --output "$out" --rotate "$r" --pos 0x0 || log "xrandr could not rotate $out"
        # touch screens (and pens): the absolute devices libinput can calibrate
        for id in $(xinput list --id-only 2>/dev/null); do
            xinput list-props "$id" 2>/dev/null | grep -q 'libinput Calibration Matrix' || continue
            xinput set-prop "$id" 'Coordinate Transformation Matrix' $m && log "touch: $(xinput list --name-only "$id") turned $tr"
        done
        log "screen $out turned $r (ROTATE=$ROTATE)"
    }
    rotate_screen
    auto_scale() {
        set -- $(xrandr --query 2>/dev/null | awk '
            / connected/ && !seen {
                seen = 1
                if (match($0, /[0-9]+x[0-9]+\+/)) { split(substr($0, RSTART, RLENGTH - 1), r, "x") }
                if (match($0, /[0-9]+mm x [0-9]+mm/)) { s = substr($0, RSTART, RLENGTH); gsub(/mm/, "", s); split(s, m, " x ") }
            }
            END { print r[1] + 0, r[2] + 0, m[1] + 0, m[2] + 0 }')
        scale_for "$@"
    }
fi

if [ "$SCALE" = auto ]; then
    set -- $(auto_scale)
    SCALE=${1:-1}
    log "scale $SCALE (auto: ${2:-unknown})"
else
    log "scale $SCALE (set in $CONF)"
fi

# MOD's web UI comes up after the desktop on boot: wait for it
until wget -q -O /dev/null "$URL" 2>/dev/null || curl -fs -o /dev/null "$URL" 2>/dev/null; do
    log "waiting for $URL"
    sleep 2
done

# POINTER=hide (default): NHE hides the pointer over MOD's page (?nhe-kiosk,
# loader.js); under Wayland the compositor would show one even with only a
# touch screen. POINTER=show keeps it, for a mouse.
if [ "${POINTER:-hide}" != show ]; then
    case "$URL" in *\?*) URL="$URL&nhe-kiosk" ;; *) URL="$URL?nhe-kiosk" ;; esac
fi

BROWSER=$(command -v chromium || command -v chromium-browser)
[ -n "$BROWSER" ] || { log "no chromium installed (run kiosk/install.sh again)"; sleep 30; exit 1; }

# a browser that was switched off mid-session asks to restore its tabs: it didn't crash
PROFILE=$HOME/.config/nhe-kiosk
sed -i 's/"exited_cleanly":false/"exited_cleanly":true/; s/"exit_type":"[^"]*"/"exit_type":"Normal"/' \
    "$PROFILE/Default/Preferences" 2>/dev/null

set -- \
    --kiosk --start-fullscreen --window-position=0,0 \
    --user-data-dir="$PROFILE" \
    --force-device-scale-factor="$SCALE" \
    --touch-events=enabled --disable-pinch --overscroll-history-navigation=0 \
    --noerrdialogs --disable-infobars --disable-session-crashed-bubble \
    --disable-features=Translate,TouchpadOverscrollHistoryNavigation \
    --check-for-update-interval=31536000 --password-store=basic
[ -n "$OZONE" ] && set -- "$@" "$OZONE"
# X has no window manager here, and Chromium's window came up short of the
# screen (780 x 460 on an 800 x 480 panel): give it the screen's size, in
# page px (the screen's pixels / SCALE). labwc makes the window full screen.
if [ -z "$WAYLAND_DISPLAY" ] && [ -n "$out" ]; then
    size=$(xrandr --query 2>/dev/null | awk -v o="$out" -v s="$SCALE" '
        $1 == o && match($0, /[0-9]+x[0-9]+\+/) {
            split(substr($0, RSTART, RLENGTH - 1), a, "x")
            if (s + 0 <= 0) s = 1
            w = a[1] / s; h = a[2] / s
            printf "%d,%d\n", (w == int(w) ? w : int(w) + 1), (h == int(h) ? h : int(h) + 1)
            exit
        }')
    [ -n "$size" ] && set -- "$@" --window-size="$size" && log "window $size"
fi
# CHROMIUM_ARGS: more options for Chromium, from the settings (e.g. --disable-gpu).
# auto (or empty): --disable-gpu-compositing for a ribbon (DSI) screen turned
# sideways under Wayland. On a Pi 5 the DSI output is a device apart from the
# GPU, and Chromium's GPU-composited frames reached it only in part: menus
# half gone, black patches, slow updates. none: nothing added.
case "${CHROMIUM_ARGS:-auto}" in
    auto) CHROMIUM_ARGS=""
          if [ -n "$WAYLAND_DISPLAY" ]; then
              case "$out:$r" in DSI*:left|DSI*:right) CHROMIUM_ARGS=--disable-gpu-compositing ;; esac
          fi ;;
    none) CHROMIUM_ARGS="" ;;
esac
[ -n "$CHROMIUM_ARGS" ] && set -- "$@" $CHROMIUM_ARGS && log "chromium options: $CHROMIUM_ARGS"

if [ -n "$WAYLAND_DISPLAY" ]; then
    # labwc stays up when its startup command ends: end it with Chromium, so
    # the service starts the kiosk again
    "$BROWSER" "$@" "$URL"
    log "chromium ended ($?): ending labwc"
    labwc --exit 2>/dev/null || kill "$LABWC_PID" 2>/dev/null
    exit 0
fi
exec "$BROWSER" "$@" "$URL"
