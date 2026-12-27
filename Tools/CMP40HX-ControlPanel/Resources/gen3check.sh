#!/bin/bash
# gen3check.sh — read-only environment check for CMP 40HX PCIe Gen3 (EFI v3.5)
# Run as root (needs to mount/read the ESP). Prints KEY=VALUE lines.
# Optional: CMP_ESP_ROOT=/some/root (tests / custom layout; expects $ROOT/EFI/OC/config.plist).
set -u

PY="/usr/bin/python3"
[ -x "$PY" ] || PY="$(command -v python3 2>/dev/null)"
[ -n "$PY" ] || { echo "ERROR=python3 not found"; exit 0; }

MOUNTED=0
ROOT="${CMP_ESP_ROOT:-}"
if [ -n "$ROOT" ] && [ -f "$ROOT/EFI/OC/config.plist" ]; then
  MOUNTED=0
elif [ -f "/Volumes/EFI/EFI/OC/config.plist" ]; then
  ROOT="/Volumes/EFI"
else
  ROOT=""
  for dev in $(/usr/sbin/diskutil list 2>/dev/null | /usr/bin/awk '/EFI/{print $NF}'); do
    /usr/sbin/diskutil mount readOnly "$dev" >/dev/null 2>&1 || true
  done
  for mp in /Volumes/*; do
    if [ -f "$mp/EFI/OC/config.plist" ]; then ROOT="$mp"; MOUNTED=1; break; fi
  done
fi
cleanup() { [ "$MOUNTED" = 1 ] && [ -n "$ROOT" ] && /usr/sbin/diskutil unmount "$ROOT" >/dev/null 2>&1 || true; }
trap cleanup EXIT

if [ -z "$ROOT" ]; then echo "ERROR=ESP not found"; exit 0; fi

BOOT=$(( $(/usr/sbin/sysctl -n kern.boottime 2>/dev/null | /usr/bin/awk '{print $4}' | tr -d ',') ))
[ -n "$BOOT" ] || BOOT=0
NVRAM_ARGS="$(/usr/sbin/nvram boot-args 2>/dev/null | sed -n 's/^boot-args[[:space:]]*//p' | head -1)"

"$PY" - "$ROOT" "$BOOT" "$NVRAM_ARGS" <<'PY'
import hashlib, os, plistlib, sys, glob, time

root = sys.argv[1]
boot = int(sys.argv[2] or 0)
nvram_args = sys.argv[3] if len(sys.argv) > 3 else ""
cfg_rel = 'EFI/OC/config.plist'
cfg = os.path.join(root, cfg_rel)

def sha(p):
    try:
        h = hashlib.sha256()
        with open(p, 'rb') as f:
            for chunk in iter(lambda: f.read(1 << 20), b''):
                h.update(chunk)
        return h.hexdigest()
    except Exception:
        return 'missing'

print('ESP=' + root)
print('CONFIG_SHA=' + sha(cfg))
print('NVRAM_BOOT_ARGS=' + nvram_args)

try:
    p = plistlib.load(open(cfg, 'rb'))
except Exception as e:
    print('ERROR=cannot parse config.plist: %s' % e)
    sys.exit(0)

ba = p.get('NVRAM', {}).get('Add', {}).get('7C436110-AB2A-4BBB-A880-FE41995C9F82', {}).get('boot-args', '')
print('BOOT_ARGS_CONFIG=' + str(ba))

tools = p.get('Misc', {}).get('Tools', []) or []
hits = [t for t in tools if t.get('Path') == '40HXUNLK.EFI']
if hits:
    t = hits[0]
    print('TOOL_ENTRY=present')
    print('TOOL_REALPATH=' + ('1' if t.get('RealPath') else '0'))
    print('TOOL_ENABLED=' + ('1' if t.get('Enabled') else '0'))
    print('TOOL_ARGS=' + str(t.get('Arguments', '')))
    print('TOOL_NAME=' + str(t.get('Name', '')))
else:
    print('TOOL_ENTRY=absent')
    print('TOOL_REALPATH=n/a')
    print('TOOL_ENABLED=n/a')
    print('TOOL_ARGS=')
    print('TOOL_NAME=')

dbg = p.get('Misc', {}).get('Debug', {}) or {}
print('DEBUG_TARGET=%d' % int(dbg.get('Target', 0) or 0))
print('DEBUG_LEVEL=0x%x' % int(dbg.get('DisplayLevel', 0) or 0))

nvrm = os.path.join(root, 'EFI/OC/Kexts/NVRM.kext/Contents/MacOS/NVRM')
unlk = os.path.join(root, 'EFI/OC/Tools/40HXUNLK.EFI')
print('NVRM_SHA=' + sha(nvrm))
print('NVRM_EXISTS=' + ('1' if os.path.isfile(nvrm) else '0'))
print('UNLOCKER_EXISTS=' + ('1' if os.path.isfile(unlk) else '0'))
print('UNLOCKER_SHA=' + sha(unlk))

logs_dir = os.path.join(root, 'EFI/40HX/LOGS')
print('LOGS_DIR=' + ('1' if os.path.isdir(logs_dir) else '0'))
logs = sorted(glob.glob(os.path.join(logs_dir, 'L*.LOG')), key=lambda f: os.path.getmtime(f))
if logs:
    latest = logs[-1]
    try:
        data = open(latest, 'rb').read()
        ok = (b'CMPUNLOCKER-GEN3: RESULT Ok(())' in data and b'gpu_tls=true' in data and b'port_tls=true' in data)
        mt = int(os.path.getmtime(latest))
        print('LATEST_LOG=' + os.path.basename(latest))
        print('LATEST_LOG_OK=' + ('1' if ok else '0'))
        print('LATEST_LOG_TIME=%d' % mt)
        # ESP/FAT timestamps are often stored as UTC while macOS renders them as local time;
        # accept either the raw or timezone-corrected mtime falling in [boot-10min, now+10min].
        tzoff = -((time.altzone if (time.daylight and time.localtime().tm_isdst > 0) else time.timezone))
        now = time.time()
        lo, hi = boot - 600, now + 600
        this_boot = bool((lo <= mt <= hi) or (lo <= mt + tzoff <= hi))
        print('LATEST_LOG_THIS_BOOT=' + ('1' if (boot > 0 and this_boot) else '0'))
        print('LOG_COUNT=%d' % len(logs))
    except Exception:
        print('LATEST_LOG=')
        print('LATEST_LOG_OK=0')
else:
    print('LATEST_LOG=')
    print('LATEST_LOG_OK=0')
    print('LATEST_LOG_THIS_BOOT=0')
    print('LOG_COUNT=0')
print('RESULT=ok')
PY
