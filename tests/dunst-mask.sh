#!/usr/bin/env bash
# Regression test for the notification-ownership guard in `dots install`.
#
# dunst (legacy hyprland stack) ships a static systemd user unit that is
# D-Bus activated by the first notify-send; it then holds
# org.freedesktop.Notifications for the session, so the shell's compact,
# theme-following popups never appear and dunst's old style wins. `dots
# install` must mask the unit before reloading the shell.
#
# The real dots script is sourced with the harmless `help` command against a
# throwaway HOME and a stubbed systemctl, so nothing touches the live session.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DOTS="$ROOT/dots"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/dots-dunst-test.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

export HOME="$TMP/home"
export XDG_CONFIG_HOME="$HOME/.config"
export XDG_DATA_HOME="$HOME/.local/share"
export PATH="$TMP/bin:$PATH"
export SYSTEMCTL_LOG="$TMP/systemctl.log"

QS="$XDG_CONFIG_HOME/hypr/scripts/quickshell"
mkdir -p "$TMP/bin" "$QS"

cat > "$TMP/bin/systemctl" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$SYSTEMCTL_LOG"
exit 0
STUB
cat > "$TMP/bin/dunst" <<'STUB'
#!/usr/bin/env bash
exit 0
STUB
chmod +x "$TMP/bin/systemctl" "$TMP/bin/dunst"
touch "$QS/Shell.qml"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

# Source the real definitions; `help` only prints usage.
# shellcheck source=/dev/null
source "$DOTS" help >/dev/null

# 1. A deployed shell + installed dunst => mask (and stop) the unit.
: > "$SYSTEMCTL_LOG"
ensure_shell_notifications >/dev/null
grep -qx -- '--user mask --now dunst.service' "$SYSTEMCTL_LOG" \
    || fail "install must mask dunst.service (calls: $(tr '\n' ';' < "$SYSTEMCTL_LOG"))"

# 2. No shell deployed => leave dunst alone (nothing owns the bus yet).
rm -f "$QS/Shell.qml"
: > "$SYSTEMCTL_LOG"
ensure_shell_notifications >/dev/null
[[ ! -s "$SYSTEMCTL_LOG" ]] || fail "must not mask dunst without a deployed shell"

printf 'ok: dunst-mask\n'
