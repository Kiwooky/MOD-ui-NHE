#!/bin/sh
# SPDX-FileCopyrightText: 2026 New Horizon Electronics
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# Starts the kiosk's display server, as the Pi's user, on the first console:
# labwc (Wayland) or X, as screen.sh decided (DISPLAY_SERVER in
# /etc/default/nhe-kiosk), with session.sh inside it. The nhe-kiosk service
# (kiosk/install.sh) runs it.

HERE=$(cd "$(dirname "$0")" && pwd)
CONF=/etc/default/nhe-kiosk
X_ARGS=-nocursor
[ -r "$CONF" ] && . "$CONF"
[ -r /run/nhe-kiosk/screen ] && . /run/nhe-kiosk/screen

if [ "$DISPLAY_SERVER" = wayland ]; then
    # labwc with the kiosk's own config (touch tied to the screen), not the
    # user's ~/.config/labwc. session.sh ends labwc when Chromium ends, so
    # the service starts it all again.
    exec labwc -C /run/nhe-kiosk/labwc -s "/bin/sh $HERE/session.sh"
fi
exec startx /bin/sh "$HERE/session.sh" -- vt1 -keeptty $X_ARGS
