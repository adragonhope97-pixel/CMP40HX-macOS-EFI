#!/bin/bash
# =============================================================================
# CMP40HX-install-gen3-efi.command — install Cyridd/cmpunlocker v3.1.5 FULL EFI
# as an OpenCore picker tool and enable the NVRM Gen3 registry boot-arg.
#
#   install (default): deploy 40HXUNLK.EFI to EFI/OC/Tools/, create
#                      EFI/40HX/LOGS, add Misc->Tools entry
#                      ("CMP40HX Gen3 Unlock (EFI)", Arguments "--return-to-bootloader",
#                      RealPath=true so LoadedImage.DeviceHandle is the real ESP volume:
#                      with RealPath=false OpenCore passes its dummy storage handle and
#                      40HXUNLK fails with LOG_FAILED before touching the GPU),
#                      append "nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5"
#                      to NVRAM boot-args, and enable OpenCore file logging
#                      (Target |= 0x42, DisplayLevel |= 0x40) for post-mortem logs.
#                      Backs up config.plist and validates with ocvalidate when available.
#   rollback:          restore the newest config-before-gen3-*.plist backup.
#   status:            show the current tool entry / boot-arg state.
#
#   Run as root:  sudo bash CMP40HX-install-gen3-efi.command install
#   Optional env: CMP_ESP (default /Volumes/EFI),
#                 CMP_GEN3_EFI_SRC (path to 40HXUNLK.EFI; otherwise downloaded,
#                 SHA-256 pinned), CMP_OCVALIDATE (path to OpenCore 1.0.8
#                 ocvalidate binary; optional).
# =============================================================================
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
MODE="${1:-install}"
ESP="${CMP_ESP:-/Volumes/EFI}"
EFI_URL="https://github.com/Cyridd/cmpunlocker/releases/download/v3.1.5/CMP40HX-Windows-v3.1.5.zip"
EFI_SHA="43fd27228f94fc9df801730d9c917971c0555f442c88df6aa86025c09695c89f"
EFI_NAME="40HXUNLK.EFI"
TOOL_NAME="CMP40HX Gen3 Unlock (EFI)"
TOOL_ARGS="--return-to-bootloader"
BOOTARG="nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5"
CFG="$ESP/EFI/OC/config.plist"

say()  { printf '%s\n' "$*"; }
fail() { printf '✗ %s\n' "$*"; exit 1; }

[ "$(id -u)" = "0" ] || fail "run as root (sudo bash $0 $MODE)"

# ---------- locate ESP --------------------------------------------------------
if [ ! -f "$CFG" ]; then
  for dev in $(/usr/sbin/diskutil list 2>/dev/null | /usr/bin/awk '/^[[:space:]]*[0-9]+:[[:space:]]+EFI/{print $NF}'); do
    /usr/sbin/diskutil mount "$dev" >/dev/null 2>&1 || true
  done
  /bin/sleep 1
fi
[ -f "$CFG" ] || fail "OpenCore config.plist not found (mount ESP manually and set CMP_ESP=/Volumes/...)"

PY="/usr/bin/python3"
[ -x "$PY" ] || PY="$(command -v python3)"
[ -n "$PY" ] || fail "python3 not found"

# ---------- status ------------------------------------------------------------
if [ "$MODE" = "status" ]; then
  "$PY" - "$CFG" "$TOOL_NAME" <<'PY'
import plistlib, sys
cfg, tool = sys.argv[1], sys.argv[2]
p = plistlib.load(open(cfg, 'rb'))
ba = p['NVRAM']['Add'].get('7C436110-AB2A-4BBB-A880-FE41995C9F82', {}).get('boot-args', '')
tools = p.get('Misc', {}).get('Tools', [])
print('boot-args:', ba)
print('tool entries:', [t.get('Name') for t in tools])
hit = [t for t in tools if t.get('Path') == '40HXUNLK.EFI']
print('gen3 tool entry:', hit if hit else 'absent')
PY
  /bin/ls -l "$ESP/EFI/OC/Tools/$EFI_NAME" 2>/dev/null || echo "EFI file: absent"
  exit 0
fi

# ---------- rollback ----------------------------------------------------------
if [ "$MODE" = "rollback" ]; then
  BAK="$(/bin/ls -t "$ESP"/EFI/OC/config-before-gen3-*.plist 2>/dev/null | /usr/bin/head -1 || true)"
  [ -n "$BAK" ] && [ -f "$BAK" ] || fail "no config-before-gen3-*.plist backup on $ESP"
  /bin/cp -p "$BAK" "$CFG" || fail "restore failed"
  say "✓ restored $CFG from $BAK"
  exit 0
fi

[ "$MODE" = "install" ] || fail "unknown mode: $MODE (install|rollback|status)"

# ---------- source EFI --------------------------------------------------------
SRC_EFI="${CMP_GEN3_EFI_SRC:-$HERE/third_party/cmpunlocker-v3.1.5/$EFI_NAME}"
TMPD="$(/usr/bin/mktemp -d /tmp/cmp-gen3-install.XXXXXX)" || fail "mktemp failed"
trap 'rm -rf "$TMPD"' EXIT
if [ ! -f "$SRC_EFI" ]; then
  say "[1/5] 40HXUNLK.EFI not staged; downloading cmp unlocker v3.1.5 release ..."
  /usr/bin/curl -fL --retry 3 -o "$TMPD/release.zip" "$EFI_URL" || fail "download failed: $EFI_URL"
  "$PY" - "$TMPD/release.zip" "$TMPD/$EFI_NAME" <<'PY' || fail "extract 40HXUNLK.EFI failed"
import sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
open(sys.argv[2], 'wb').write(z.read('files/40HXUNLK.EFI'))
PY
  SRC_EFI="$TMPD/$EFI_NAME"
fi
GOT="$("$PY" -c 'import hashlib,sys;print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$SRC_EFI")" || fail "hash failed"
[ "$GOT" = "$EFI_SHA" ] || fail "40HXUNLK.EFI SHA-256 mismatch: got $GOT expected $EFI_SHA"
say "40HXUNLK.EFI SHA-256 OK: $GOT"

# ---------- backup ------------------------------------------------------------
TS="$(/bin/date +%Y%m%d-%H%M%S)"
BAK="$ESP/EFI/OC/config-before-gen3-$TS.plist"
/bin/cp -p "$CFG" "$BAK" || fail "cannot back up config.plist (is $ESP read-only?)"
[ -f "$BAK" ] || fail "backup not created"
say "[2/5] backup: $BAK"

# ---------- patch config ------------------------------------------------------
"$PY" - "$CFG" "$TMPD/config.new.plist" "$TOOL_NAME" "$TOOL_ARGS" "$BOOTARG" <<'PY' || fail "config patch failed"
import plistlib, sys
cfg, out, tool_name, tool_args, bootarg = sys.argv[1:6]
p = plistlib.load(open(cfg, 'rb'))
ba = p['NVRAM']['Add'].setdefault('7C436110-AB2A-4BBB-A880-FE41995C9F82', {}).get('boot-args', '')
toks = ba.split()
if bootarg not in toks:
    ba = (ba + ' ' + bootarg).strip()
p['NVRAM']['Add']['7C436110-AB2A-4BBB-A880-FE41995C9F82']['boot-args'] = ba
tools = p['Misc'].setdefault('Tools', [])
tools[:] = [t for t in tools if t.get('Path') != '40HXUNLK.EFI']
tools.append({
    'Arguments': tool_args,
    'Auxiliary': False,
    'Comment': 'Cyridd cmp unlocker v3.1.5 FULL EFI: volatile fuse shadows (compute/RT/PCIe Gen3), returns to OpenCore',
    'Enabled': True,
    'Flavour': 'Auto',
    'FullNvramAccess': False,
    'Name': tool_name,
    'Path': '40HXUNLK.EFI',
    'RealPath': True,
    'TextMode': False,
})
dbg = p['Misc'].setdefault('Debug', {})
dbg['Target'] = int(dbg.get('Target', 0)) | 0x42
dbg['DisplayLevel'] = int(dbg.get('DisplayLevel', 0)) | 0x40
plistlib.dump(p, open(out, 'wb'))
print('new boot-args:', ba)
print('new tool entries:', [t.get('Name') for t in tools])
print('debug: Target', dbg['Target'], 'DisplayLevel', hex(dbg['DisplayLevel']))
PY

OCV="${CMP_OCVALIDATE:-$HERE/ocvalidate}"
if [ -x "$OCV" ]; then
  if ! "$OCV" "$TMPD/config.new.plist" > "$TMPD/ocv.log" 2>&1; then
    /bin/cat "$TMPD/ocv.log" || true
    fail "ocvalidate rejected the patched config; ESP left untouched (backup: $BAK)"
  fi
  say "[3/5] ocvalidate: OK"
else
  say "[3/5] ocvalidate not available (skipped)"
fi

# ---------- deploy files ------------------------------------------------------
/bin/mkdir -p "$ESP/EFI/OC/Tools" "$ESP/EFI/40HX/LOGS" || fail "cannot create directories on $ESP"
/bin/cp "$SRC_EFI" "$ESP/EFI/OC/Tools/$EFI_NAME" || fail "cannot copy EFI to ESP"
H2="$("$PY" -c 'import hashlib,sys;print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$ESP/EFI/OC/Tools/$EFI_NAME")" || fail "hash readback failed"
[ "$H2" = "$EFI_SHA" ] || fail "ESP copy hash mismatch: $H2"

OWNER="$(/usr/bin/stat -f '%u:%g' "$CFG")"
/bin/cp "$TMPD/config.new.plist" "$ESP/EFI/OC/config.plist.new" || fail "cannot stage config on ESP"
/bin/mv -f "$ESP/EFI/OC/config.plist.new" "$CFG" || fail "cannot replace config.plist"
/usr/sbin/chown "$OWNER" "$CFG" 2>/dev/null || true
/bin/sync
say "[4/5] deployed EFI/OC/Tools/$EFI_NAME ($EFI_SHA)"

# ---------- verify ------------------------------------------------------------
"$PY" - "$CFG" "$ESP/EFI/40HX" <<'PY' || fail "post-install verification failed"
import plistlib, sys, os
cfg, d40 = sys.argv[1], sys.argv[2]
p = plistlib.load(open(cfg, 'rb'))
ba = p['NVRAM']['Add']['7C436110-AB2A-4BBB-A880-FE41995C9F82']['boot-args']
assert 'nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5' in ba.split(), ba
t = [x for x in p['Misc']['Tools'] if x.get('Path') == '40HXUNLK.EFI']
assert len(t) == 1 and t[0]['Enabled'] and t[0]['Arguments'] == '--return-to-bootloader', t
assert t[0].get('RealPath') is True, t
assert int(p['Misc']['Debug']['Target']) & 0x40, p['Misc']['Debug']
assert os.path.isdir(os.path.join(d40, 'LOGS')), d40
print('verified boot-args:', ba)
print('verified tool:', t[0]['Name'], '|', t[0]['Path'], t[0]['Arguments'])
PY
say "[5/5] done. Backup kept at: $BAK"
