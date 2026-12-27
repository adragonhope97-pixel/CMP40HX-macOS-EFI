#!/bin/bash
# gen3auto-install.sh — install/uninstall the boot-time auto-Gen3 LaunchDaemon
# Usage (root): gen3auto-install.sh install <helper-binary> | uninstall | status
# Installs:
#   /usr/local/libexec/cmp40hx-gen3-helper    (helper auto mode)
#   /Library/LaunchDaemons/com.cmp40hx.gen3auto.plist (RunAtLoad, runs once per boot)
# Log: /Library/Logs/CMP40HX-gen3auto.log
set -u

LABEL="com.cmp40hx.gen3auto"
HELPER_DST="/usr/local/libexec/cmp40hx-gen3-helper"
PLIST="/Library/LaunchDaemons/${LABEL}.plist"
LOG="/Library/Logs/CMP40HX-gen3auto.log"
ACTION="${1:-status}"

case "$ACTION" in
  install)
    [ "$(id -u)" = "0" ] || { echo "ERROR=needs root"; exit 1; }
    SRC="${2:-}"
    [ -f "$SRC" ] || { echo "ERROR=helper source missing ($SRC)"; exit 1; }
    /usr/bin/install -d -m 755 -o root -g wheel /usr/local/libexec 2>/dev/null || /bin/mkdir -p /usr/local/libexec
    /usr/bin/install -m 755 -o root -g wheel "$SRC" "$HELPER_DST" || { echo "ERROR=copy helper failed"; exit 1; }
    cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>${LABEL}</string>
  <key>ProgramArguments</key>
  <array>
    <string>${HELPER_DST}</string>
    <string>auto</string>
    <string>--log</string>
    <string>${LOG}</string>
    <string>--timeout</string>
    <string>300</string>
    <string>--interval</string>
    <string>2</string>
  </array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key>
  <dict><key>SuccessfulExit</key><false/></dict>
  <key>ThrottleInterval</key><integer>10</integer>
  <key>ProcessType</key><string>Background</string>
  <key>Nice</key><integer>5</integer>
</dict>
</plist>
PLIST
    /usr/sbin/chown root:wheel "$PLIST" 2>/dev/null || true
    /bin/chmod 644 "$PLIST"
    if ! /usr/bin/plutil -lint "$PLIST" >/dev/null 2>&1; then
      echo "ERROR=generated plist invalid"; /bin/rm -f "$PLIST"; exit 1
    fi
    /usr/bin/touch "$LOG" 2>/dev/null && /bin/chmod 644 "$LOG" 2>/dev/null || true
    /bin/launchctl bootout "system/${LABEL}" >/dev/null 2>&1 || true
    if ! /bin/launchctl bootstrap system "$PLIST" >/tmp/cmp40hx-gen3auto-bootstrap.out 2>&1; then
      echo "ERROR=launchctl bootstrap failed: $(/bin/cat /tmp/cmp40hx-gen3auto-bootstrap.out)"
      exit 1
    fi
    /bin/rm -f /tmp/cmp40hx-gen3auto-bootstrap.out
    echo "INSTALLED=1"
    if /bin/launchctl print "system/${LABEL}" >/dev/null 2>&1; then echo "LOADED=1"; else echo "LOADED=0"; fi
    echo "HELPER=$HELPER_DST"
    echo "PLIST=$PLIST"
    echo "LOG=$LOG"
    ;;
  uninstall)
    [ "$(id -u)" = "0" ] || { echo "ERROR=needs root"; exit 1; }
    /bin/launchctl bootout "system/${LABEL}" >/dev/null 2>&1 || true
    /bin/rm -f "$PLIST" "$HELPER_DST"
    echo "INSTALLED=0"
    if /bin/launchctl print "system/${LABEL}" >/dev/null 2>&1; then echo "LOADED=1"; else echo "LOADED=0"; fi
    echo "NOTE=log kept at $LOG"
    ;;
  status)
    if [ -f "$PLIST" ]; then echo "INSTALLED=1"; else echo "INSTALLED=0"; fi
    if /bin/launchctl print "system/${LABEL}" >/dev/null 2>&1; then echo "LOADED=1"; else echo "LOADED=0"; fi
    echo "LOG=$LOG"
    if [ -f "$LOG" ]; then
      /usr/bin/tail -n 8 "$LOG" | while IFS= read -r l; do echo "LOG_LINE=$l"; done
    fi
    ;;
  *)
    echo "ERROR=usage: $0 install <helper> | uninstall | status"; exit 2
    ;;
esac
