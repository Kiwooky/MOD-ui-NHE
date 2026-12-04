#!/bin/sh
# SPDX-FileCopyrightText: 2026 New Horizon Electronics
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# Picks the display the kiosk's X server drives, before X starts. Run as
# root by the nhe-kiosk service (ExecStartPre), with /etc/default/nhe-kiosk
# in its environment.
#
# Why: on a Pi 5 the ribbon (DSI) screen and HDMI are separate display
# devices (/dev/dri/card1 and card2, and card0 draws but shows nothing), so
# X left to itself can pick one with no screen on it. This finds the device
# with a connected screen and tells X to use it.
#
# SCREEN=auto  the ribbon screen if one is connected, otherwise the first
#              connected screen
# SCREEN=DSI / HDMI / HDMI-A-2 ...  the connected screen whose name starts so
#
# ACCEL=auto   X draws on the GPU (glamor), except when a ribbon (DSI) screen
#              is turned sideways (ROTATE): then X draws in software. On a
#              Pi 5 the DSI output is a device apart from the GPU, and X's
#              GPU rotation never reaches it (the screen keeps its old
#              picture); its software rotation does.
# ACCEL=none / glamor  choose it yourself
#
# Writes /etc/X11/xorg.conf.d/20-nhe-kiosk.conf, or removes it when it finds
# nothing (then X chooses, as before).

CONF_X=/etc/X11/xorg.conf.d/20-nhe-kiosk.conf
SCREEN=${SCREEN:-auto}
ROTATE=${ROTATE:-auto}
ACCEL=${ACCEL:-auto}

log() { echo "[nhe-kiosk] $*"; }

pick() {  # pick <name prefix>: prints the card of the first connected screen called so
    for s in /sys/class/drm/card*-*/status; do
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

# turned sideways? (as session.sh decides it: auto turns a portrait screen)
sideways() {  # sideways <card> <name>
    case "$ROTATE" in
        left|right) return 0 ;;
        auto) mode=$(head -1 "/sys/class/drm/$1-$2/modes" 2>/dev/null)   # 720x1560
              w=${mode%%x*}; h=${mode#*x}; h=${h%%[!0-9]*}
              [ -n "$w" ] && [ -n "$h" ] && [ "$h" -gt "$w" ] 2>/dev/null ;;
        *) return 1 ;;
    esac
}

if [ -n "$1" ] && [ -e "/dev/dri/$1" ]; then
    accel=""
    case "$ACCEL" in
        none) accel=none ;;
        glamor) accel=glamor ;;
        *) case "$2" in DSI*) sideways "$1" "$2" && accel=none ;; esac ;;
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
    Option "kmsdev" "/dev/dri/$1"
$opt
EndSection
EOF
    log "screen $2 on /dev/dri/$1 (SCREEN=$SCREEN), drawing: ${accel:-default} (ACCEL=$ACCEL)"
else
    rm -f "$CONF_X"
    log "no connected screen matches SCREEN=$SCREEN; X chooses"
fi
exit 0
