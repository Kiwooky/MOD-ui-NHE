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
# Writes /etc/X11/xorg.conf.d/20-nhe-kiosk.conf, or removes it when it finds
# nothing (then X chooses, as before).

CONF_X=/etc/X11/xorg.conf.d/20-nhe-kiosk.conf
SCREEN=${SCREEN:-auto}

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

if [ -n "$1" ] && [ -e "/dev/dri/$1" ]; then
    mkdir -p "$(dirname "$CONF_X")"
    cat > "$CONF_X" <<EOF
# Written by the NHE kiosk (nhe/device/kiosk/screen.sh) on every start:
# X drives the device with the screen on it. SCREEN in /etc/default/nhe-kiosk.
Section "Device"
    Identifier "nhe-kiosk"
    Driver "modesetting"
    Option "kmsdev" "/dev/dri/$1"
EndSection
EOF
    log "screen $2 on /dev/dri/$1 (SCREEN=$SCREEN)"
else
    rm -f "$CONF_X"
    log "no connected screen matches SCREEN=$SCREEN; X chooses"
fi
exit 0
