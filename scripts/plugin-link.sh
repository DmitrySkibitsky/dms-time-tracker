#!/bin/sh
# Switches the DMS plugin link between this checkout (dev) and the build home-manager
# installed from the nix store, then restarts DMS.
#
#   plugin-link.sh dev      link the plugin to this checkout
#   plugin-link.sh nix      link the plugin back to the home-manager build
#   plugin-link.sh toggle   switch to the other mode
#   plugin-link.sh status   print the current mode and link target
#   plugin-link.sh restart  restart DMS only
#
# DMS is restarted twice, RESTART_DELAY seconds apart: a single restart does not always pick
# up changed `ui/` components and ES modules. Set NO_RESTART=1 to skip it.
set -eu

PLUGIN_ID=${PLUGIN_ID:-timeTracker}
PLUGINS_DIR=${DMS_PLUGINS_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/dms/plugins}
LINK="$PLUGINS_DIR/$PLUGIN_ID"
HM_GCROOT=${HM_GCROOT:-${XDG_STATE_HOME:-$HOME/.local/state}/home-manager/gcroots/current-home}
RESTART_DELAY=${RESTART_DELAY:-2}
REPO=$(cd "$(dirname "$0")/.." && pwd -P)

die() {
    echo "plugin-link: $*" >&2
    exit 1
}

# The link home-manager creates: <home-manager-files>/.config/dms/plugins/<id>.
nix_target() {
    files=$(readlink -f "$HM_GCROOT/home-files" 2>/dev/null) || die "no home-manager generation at $HM_GCROOT"
    target="$files/.config/dms/plugins/$PLUGIN_ID"
    [ -e "$target" ] || die "the current home-manager generation has no $PLUGIN_ID plugin ($target)"
    echo "$target"
}

current_mode() {
    if [ ! -L "$LINK" ]; then
        [ -e "$LINK" ] && echo other || echo none
    elif [ "$(readlink -f "$LINK")" = "$REPO" ]; then
        echo dev
    else
        echo nix
    fi
}

relink() {
    if [ -e "$LINK" ] && [ ! -L "$LINK" ]; then
        die "$LINK is not a symlink, refusing to replace it"
    fi
    mkdir -p "$PLUGINS_DIR"
    ln -sfn "$1" "$LINK"
    echo "$LINK -> $1"
}

restart() {
    [ "${NO_RESTART:-0}" = 1 ] && return
    command -v dms >/dev/null 2>&1 || die "dms is not on PATH"
    echo "Restarting DMS (1/2)"
    dms restart
    sleep "$RESTART_DELAY"
    echo "Restarting DMS (2/2)"
    dms restart
}

use_dev() {
    relink "$REPO"
    restart
}

use_nix() {
    relink "$(nix_target)"
    restart
}

case "${1:-status}" in
dev) use_dev ;;
nix) use_nix ;;
toggle)
    if [ "$(current_mode)" = dev ]; then use_nix; else use_dev; fi
    ;;
status)
    echo "mode: $(current_mode)"
    if [ -L "$LINK" ]; then echo "$LINK -> $(readlink "$LINK")"; fi
    ;;
restart) NO_RESTART=0 restart ;;
*) die "unknown command '$1' (dev, nix, toggle, status, restart)" ;;
esac
