#!/bin/bash
# gen3repair.sh — repair OC config for CMP 40HX PCIe Gen3 (EFI v3.5). Run as root.
# - backs up config.plist first, then:
#   * Misc->Tools: ensure 「CMP40HX Gen3 Unlock (EFI)」 entry with Path=40HXUNLK.EFI, RealPath=true, Enabled=true, Arguments=--return-to-bootloader
#   * Misc->Debug: ensure file logging bits (Target |= 0x42, DisplayLevel |= 0x40)
#   * NVRAM->Add->boot-args: append nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5
#   * create EFI/40HX/LOGS
# Does NOT replace NVRM.kext or download 40HXUNLK.EFI (reports their state instead).
# Optional: CMP_ESP_ROOT=/some/root for tests.
set -u

PY="/usr/bin/python3"
[ -x "$PY" ] || PY="$(command -v python3 2>/dev/null)"
[ -n "$PY" ] || { echo "RESULT=error"; echo "ERROR=python3 not found"; exit 0; }

MOUNTED=0
ROOT="${CMP_ESP_ROOT:-}"
if [ -n "$ROOT" ] && [ -f "$ROOT/EFI/OC/config.plist" ]; then
  MOUNTED=0
elif [ -f "/Volumes/EFI/EFI/OC/config.plist" ]; then
  ROOT="/Volumes/EFI"
else
  ROOT=""
  for dev in $(/usr/sbin/diskutil list 2>/dev/null | /usr/bin/awk '/EFI/{print $NF}'); do
    /usr/sbin/diskutil mount "$dev" >/dev/null 2>&1 || true
  done
  for mp in /Volumes/*; do
    if [ -f "$mp/EFI/OC/config.plist" ]; then ROOT="$mp"; MOUNTED=1; break; fi
  done
fi
cleanup() { [ "$MOUNTED" = 1 ] && [ -n "$ROOT" ] && /usr/sbin/diskutil unmount "$ROOT" >/dev/null 2>&1 || true; }
trap cleanup EXIT

if [ -z "$ROOT" ]; then echo "RESULT=error"; echo "ERROR=ESP not found"; exit 0; fi

OUT="$("$PY" - "$ROOT" <<'PY'
import os, plistlib, shutil, sys, time
root = sys.argv[1]
cfg = os.path.join(root, 'EFI/OC/config.plist')
changes = []
warnings = []
try:
    p = plistlib.load(open(cfg, 'rb'))
except Exception as e:
    print('RESULT=error'); print('ERROR=cannot parse config.plist: %s' % e); sys.exit(0)

# --- Misc->Tools entry ---
tools = p.setdefault('Misc', {}).setdefault('Tools', [])
if not isinstance(tools, list):
    print('RESULT=error'); print('ERROR=Misc.Tools is not an array'); sys.exit(0)
hits = [t for t in tools if isinstance(t, dict) and t.get('Path') == '40HXUNLK.EFI']
if not hits:
    tools.append({
        'Arguments': '--return-to-bootloader', 'Auxiliary': False,
        'Comment': 'Cyridd cmp unlocker v3.1.5 FULL EFI: volatile fuse shadows (compute/RT/PCIe Gen3), returns to OpenCore',
        'Enabled': True, 'Flavour': 'Auto', 'FullNvramAccess': False,
        'Name': 'CMP40HX Gen3 Unlock (EFI)', 'Path': '40HXUNLK.EFI',
        'RealPath': True, 'TextMode': False,
    })
    changes.append('tools-entry-added')
else:
    t = hits[0]
    want = [('RealPath', True), ('Enabled', True), ('Auxiliary', False),
            ('TextMode', False), ('FullNvramAccess', False),
            ('Arguments', '--return-to-bootloader')]
    for k, v in want:
        if t.get(k) != v:
            t[k] = v; changes.append('tool-' + k)
    if not t.get('Name'):
        t['Name'] = 'CMP40HX Gen3 Unlock (EFI)'; changes.append('tool-Name')
    if not t.get('Comment'):
        t['Comment'] = 'Cyridd cmp unlocker v3.1.5 FULL EFI: volatile fuse shadows (compute/RT/PCIe Gen3), returns to OpenCore'
        changes.append('tool-Comment')
    if not t.get('Flavour'):
        t['Flavour'] = 'Auto'; changes.append('tool-Flavour')

# keep at most the 3 default entries before our entry? no reordering needed.

# --- Debug file logging ---
dbg = p.setdefault('Misc', {}).setdefault('Debug', {})
tgt = int(dbg.get('Target', 0) or 0)
if (tgt & 0x42) != 0x42:
    dbg['Target'] = tgt | 0x42; changes.append('debug-target')
lvl = int(dbg.get('DisplayLevel', 0) or 0)
if (lvl & 0x40) == 0:
    dbg['DisplayLevel'] = lvl | 0x40; changes.append('display-level')

# --- boot-args nvregdwords ---
GUID = '7C436110-AB2A-4BBB-A880-FE41995C9F82'
nv = p.setdefault('NVRAM', {}).setdefault('Add', {})
entry = nv.setdefault(GUID, {})
ba = str(entry.get('boot-args', ''))
toks = ba.split()
need = 'nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5'
if need not in toks:
    toks.append(need)
    entry['boot-args'] = ' '.join(toks)
    changes.append('boot-args-nvregdwords')
if 'nvaccel=1' not in toks or 'nvfb=1' not in toks:
    warnings.append('boot-args 缺少 nvaccel=1/nvfb=1（L6 Metal 需要；Gen3 调速不依赖）')
if 'nvregdwords=' in ba and need not in ba:
    warnings.append('boot-args 已有其他 nvregdwords=… 值（本修复仅在完全缺失时追加）')
elif 'nvregdwords=' in ba and need not in toks:
    pass

backup = 'none'
if changes:
    backup = os.path.join(root, 'EFI/OC', 'config-before-repair-%s.plist' % time.strftime('%Y%m%d-%H%M%S'))
    try:
        shutil.copy2(cfg, backup)
        tmp = cfg + '.repair.tmp'
        with open(tmp, 'wb') as f:
            plistlib.dump(p, f, sort_keys=False)
        os.replace(tmp, cfg)
    except Exception as e:
        print('RESULT=error'); print('ERROR=write failed: %s' % e); sys.exit(0)

print('CHANGED=' + ('1' if changes else '0'))
print('CHANGES=' + (','.join(changes) if changes else 'none'))
print('BACKUP=' + backup)
for w in warnings:
    print('WARN=' + w)
print('RESULT=ok')
PY
)"
echo "$OUT"
case "$OUT" in *"RESULT=ok"*) ;; *) exit 0 ;; esac

/bin/mkdir -p "$ROOT/EFI/40HX/LOGS" 2>/dev/null && echo "LOGS_DIR=1" || echo "LOGS_DIR=0"

NVRM="$ROOT/EFI/OC/Kexts/NVRM.kext/Contents/MacOS/NVRM"
UNLK="$ROOT/EFI/OC/Tools/40HXUNLK.EFI"
if [ -f "$NVRM" ]; then
  S="$(/usr/bin/shasum -a 256 "$NVRM" | /usr/bin/awk '{print $1}')"
  echo "NVRM_SHA=$S"
  [ "$S" = "2dca251197e27e1538edbdbb094abd92c20c0cabb45035bbc2f1ca4db1d8aff1" ] && echo "NVRM_OK=1" || echo "NVRM_OK=0"
else
  echo "NVRM_SHA=missing"; echo "NVRM_OK=0"
fi
if [ -f "$UNLK" ]; then
  S="$(/usr/bin/shasum -a 256 "$UNLK" | /usr/bin/awk '{print $1}')"
  echo "UNLOCKER_SHA=$S"
  [ "$S" = "43fd27228f94fc9df801730d9c917971c0555f442c88df6aa86025c09695c89f" ] && echo "UNLOCKER_OK=1" || echo "UNLOCKER_OK=0"
else
  echo "UNLOCKER_SHA=missing"; echo "UNLOCKER_OK=0"
fi
if /usr/bin/plutil -lint "$ROOT/EFI/OC/config.plist" >/dev/null 2>&1; then echo "PLIST_OK=1"; else echo "PLIST_OK=0"; fi
echo "RESULT=ok"
