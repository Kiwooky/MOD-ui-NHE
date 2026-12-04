#!/bin/sh
# SPDX-FileCopyrightText: 2026 New Horizon Electronics
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# Decides, before the kiosk starts, which screen it uses, which way the
# picture turns and what draws it. Run as root by the nhe-kiosk service
# (ExecStartPre), with /etc/default/nhe-kiosk in its environment. Writes the
# decision to /run/nhe-kiosk/screen, which run.sh and session.sh read.
#
# DISPLAY_SERVER=auto  Wayland (labwc) when it's installed, else X
# DISPLAY_SERVER=wayland / x11  choose it yourself
#   On a Pi 5 a ribbon (DSI) screen can only be turned under Wayland: X's
#   turned picture never reaches it (the screen keeps showing the console).
#
# SCREEN=auto  the ribbon screen if one is connected, otherwise the first
#              connected screen
# SCREEN=DSI / HDMI / HDMI-A-2 ...  the connected screen whose name starts so
#   (on a Pi 5 the ribbon screen and HDMI are separate display devices, and X
#   left to itself can pick one with nothing on it)
#
# ROTATE=auto  a portrait screen (taller than wide) turns right, to
#              landscape; others stay as they are
# ROTATE=normal / left / right / inverted
#
# TOUCH=auto   touch follows the picture
# TOUCH=normal / left / right / inverted  turn touch this way instead (if
#              touch lands mirrored or a quarter off from where you tap)
#
# ACCEL (X only)=auto  X draws on the GPU, except for a ribbon screen turned
#              sideways: then in software. none / glamor to choose.
#
# Writes, for X: /etc/X11/xorg.conf.d/20-nhe-kiosk.conf; for Wayland:
# /run/nhe-kiosk/labwc/rc.xml (touch tied to the screen) and, with TOUCH
# set, /etc/udev/rules.d/90-nhe-kiosk-touch.rules (libinput's matrix).

ROOT=${NHE_ROOT:-}              # tests point it elsewhere
RUN=$ROOT/run/nhe-kiosk
CONF_X=$ROOT/etc/X11/xorg.conf.d/20-nhe-kiosk.conf
RULE=$ROOT/etc/udev/rules.d/90-nhe-kiosk-touch.rules
SYS=$ROOT/sys
DEV=$ROOT/dev
DISPLAY_SERVER=${DISPLAY_SERVER:-auto}
SCREEN=${SCREEN:-auto}
ROTATE=${ROTATE:-auto}
TOUCH=${TOUCH:-auto}
ACCEL=${ACCEL:-auto}

log() { echo "[nhe-kiosk] $*"; }

# ---- display server ---------------------------------------------------------
if [ "$DISPLAY_SERVER" = auto ]; then
    if command -v labwc >/dev/null 2>&1; then DISPLAY_SERVER=wayland; else DISPLAY_SERVER=x11; fi
fi
case "$DISPLAY_SERVER" in
    wayland) command -v labwc >/dev/null 2>&1 || { log "DISPLAY_SERVER=wayland but labwc isn't installed: X"; DISPLAY_SERVER=x11; } ;;
    x11) ;;
    *) log "DISPLAY_SERVER=$DISPLAY_SERVER? Use auto, wayland or x11. Using X."; DISPLAY_SERVER=x11 ;;
esac

# ---- the screen -------------------------------------------------------------
pick() {  # pick <name prefix>: prints "card name" of the first connected screen called so
    for s in "$SYS"/class/drm/card*-*/status; do
        [ -r "$s" ] && [ "$(cat "$s")" = connected ] || continue
        n=$(basename "$(dirname "$s")")      # card1-DSI-2
        case "${n#*-}" in "$1"*) echo "${n%%-*} ${n#*-}"; return ;; esac
    done
}
if [ "$SCREEN" = auto ]; then
    set -- $(pick DSI)
    [ -n "$1" ] || set -- $(pick "")
else
    set -- $(pick "$SCREEN")
fi
CARD=$1 OUTPUT=$2

# ---- the turn -----------------------------------------------------------------
ROT=$ROTATE
if [ "$ROT" = auto ]; then
    ROT=normal
    if [ -n "$CARD" ]; then
        mode=$(head -1 "$SYS/class/drm/$CARD-$OUTPUT/modes" 2>/dev/null)   # 720x1560
        w=${mode%%x*}; h=${mode#*x}; h=${h%%[!0-9]*}
        [ -n "$w" ] && [ -n "$h" ] && [ "$h" -gt "$w" ] 2>/dev/null && ROT=right
    fi
fi
case "$ROT" in normal|left|right|inverted) ;; *) log "ROTATE=$ROTATE? Use auto, normal, left, right or inverted."; ROT=normal ;; esac
case "$TOUCH" in auto|normal|left|right|inverted) ;; *) log "TOUCH=$TOUCH? Use auto, normal, left, right or inverted."; TOUCH=auto ;; esac

mkdir -p "$RUN/labwc"
chmod 755 "$RUN" "$RUN/labwc"
cat > "$RUN/screen" <<EOF
DISPLAY_SERVER=$DISPLAY_SERVER
OUTPUT=$OUTPUT
ROT=$ROT
TOUCH=$TOUCH
EOF
chmod 644 "$RUN/screen"

# ---- touch, for Wayland --------------------------------------------------------
# labwc ties each touch screen to the output (mapToOutput), so a tap lands on
# the turned picture. TOUCH=<turn> instead sets libinput's own matrix.
touch_names() {   # one per line (NHE_TOUCH_NAMES: tests)
    [ -n "$NHE_TOUCH_NAMES" ] && { printf '%s\n' "$NHE_TOUCH_NAMES"; return; }
    for e in "$SYS"/class/input/event*; do
        [ -r "$e/device/name" ] || continue
        udevadm info -q property -p "$e" 2>/dev/null | grep -q '^ID_INPUT_TOUCHSCREEN=1' && cat "$e/device/name"
    done
}
xml() { sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g; s/"/\&quot;/g'; }

rule_old=$(cat "$RULE" 2>/dev/null)
rule_new=""
if [ "$DISPLAY_SERVER" = wayland ]; then
    {
        echo '<?xml version="1.0"?>'
        echo '<!-- Written by the NHE kiosk (nhe/device/kiosk/screen.sh) on every start -->'
        echo '<labwc_config>'
        if [ -n "$OUTPUT" ]; then
            touch_names | while IFS= read -r n; do
                [ -n "$n" ] && echo "  <touch deviceName=\"$(printf '%s' "$n" | xml)\" mapToOutput=\"$OUTPUT\" />"
            done
        fi
        echo '</labwc_config>'
    } > "$RUN/labwc/rc.xml"
    chmod 644 "$RUN/labwc/rc.xml"
    case "$TOUCH" in
        left)     m="0 -1 1 1 0 0" ;;
        right)    m="0 1 0 -1 0 1" ;;
        inverted) m="-1 0 1 0 -1 1" ;;
        *)        m="" ;;
    esac
    [ -n "$m" ] && rule_new="# Written by the NHE kiosk (screen.sh): TOUCH=$TOUCH in /etc/default/nhe-kiosk
ENV{ID_INPUT_TOUCHSCREEN}==\"1\", ENV{LIBINPUT_CALIBRATION_MATRIX}=\"$m\""
fi
# X sets touch itself (xinput); a udev matrix as well would turn it twice
if [ "$rule_new" != "$rule_old" ]; then
    if [ -n "$rule_new" ]; then printf '%s\n' "$rule_new" > "$RULE"; else rm -f "$RULE"; fi
    udevadm control --reload 2>/dev/null
    udevadm trigger --subsystem-match=input --action=change 2>/dev/null
    udevadm settle 2>/dev/null
fi

# ---- X's device ----------------------------------------------------------------
if [ "$DISPLAY_SERVER" = x11 ] && [ -n "$CARD" ] && [ -e "$DEV/dri/$CARD" ]; then
    accel=""
    case "$ACCEL" in
        none) accel=none ;;
        glamor) accel=glamor ;;
        *) case "$OUTPUT" in DSI*) [ "$ROT" = left ] || [ "$ROT" = right ] && accel=none ;; esac ;;
    esac
    opt=""
    [ -n "$accel" ] && opt="    Option \"AccelMethod\" \"$accel\""
    mkdir -p "$(dirname "$CONF_X")"
    cat > "$CONF_X" <<EOF
# Written by the NHE kiosk (nhe/device/kiosk/screen.sh) on every start:
# X drives the device with the screen on it. SCREEN in /etc/default/nhe-kiosk.
Section "Device"
    Identifier "nhe-kiosk"
    Driver "modesetting"
    Option "kmsdev" "/dev/dri/$CARD"
$opt
EndSection
EOF
    log "X: screen $OUTPUT on /dev/dri/$CARD, turned $ROT, drawing: ${accel:-default}"
else
    rm -f "$CONF_X"
    if [ "$DISPLAY_SERVER" = wayland ]; then
        log "Wayland: screen ${OUTPUT:-(first)}, turned $ROT, touch: $TOUCH"
    else
        log "X: no connected screen matches SCREEN=$SCREEN; X chooses"
    fi
fi
exit 0
