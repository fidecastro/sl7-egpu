#!/bin/bash
# Install sl7-egpu as a system command, and optionally its automatic mode.
#
#   sudo ./install.sh                 the command only
#   sudo ./install.sh --enable-auto   also the plug, sleep and shutdown hooks
#   sudo ./install.sh --disable-auto  remove the hooks, keep the command
#   sudo ./install.sh --uninstall     remove everything but /etc/sl7-egpu
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
bin=/usr/local/bin/sl7-egpu
units=/etc/systemd/system
rule=/etc/udev/rules.d/80-sl7-egpu.rules
conf=/etc/sl7-egpu
hooks=(sl7-egpu-sleep.service sl7-egpu-shutdown.service)

[[ $EUID -eq 0 ]] || { echo "install.sh: run it with sudo" >&2; exit 1; }

disable_auto() {
    systemctl disable --now "${hooks[@]}" 2>/dev/null || true
    rm -f "$rule" "$units/sl7-egpu-auto.service" "${hooks[@]/#/$units/}"
    systemctl daemon-reload
    udevadm control --reload
}

case "${1:-}" in
"")
    install -m 0755 "$here/sl7-egpu" "$bin"
    install -d -m 0755 "$conf"
    install -m 0600 "$here/system/auto.conf.example" "$conf/auto.conf.example"
    if [[ -e $rule ]]; then
        echo "Installed $bin. Automatic attach stays on."
    else
        echo "Installed $bin. Automatic attach is off; see docs/auto.md."
    fi
    ;;
--enable-auto)
    install -m 0755 "$here/sl7-egpu" "$bin"
    install -d -m 0755 "$conf"
    install -m 0600 "$here/system/auto.conf.example" "$conf/auto.conf.example"
    install -m 0644 "$here"/system/sl7-egpu-*.service "$units/"
    install -m 0644 "$here/system/80-sl7-egpu.rules" "$rule"
    systemctl daemon-reload
    udevadm control --reload
    # The sleep hook runs a detach when started: enable it for the next sleep,
    # and start only the shutdown hook, which does nothing until shutdown.
    systemctl enable sl7-egpu-sleep.service
    systemctl enable --now sl7-egpu-shutdown.service
    if [[ -f $conf/auto.conf ]]; then
        echo "Automatic attach is on for the entries in $conf/auto.conf."
    else
        echo "Hooks installed. Nothing is attached until you write $conf/auto.conf"
        echo "(start from auto.conf.example; \"sl7-egpu docks\" prints your dock's value)."
    fi
    ;;
--disable-auto)
    disable_auto
    echo "Automatic attach is off. $conf/auto.conf was left as it is."
    ;;
--uninstall)
    disable_auto
    rm -f "$bin"
    echo "Removed. $conf was left as it is."
    ;;
*)
    sed -n '2,7p' "$0" >&2
    exit 1
    ;;
esac
