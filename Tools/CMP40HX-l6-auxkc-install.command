#!/bin/bash
# CMP40HX L6 Metal userland installer (NullMoth 3.1 AuxKC + Metal userland).
#
# Why AuxKC: OpenCore prelink injection cannot vtable-patch kexts that subclass
# IOAcceleratorFamily2 / IOGraphicsFamily / AppleGraphicsDeviceControl (OCAK:
# "Vtable patching failed for kext com.cmp40hx.NVAccel"), so the three aux kexts
# are compiled into /Library/KernelCollections/AuxiliaryKernelExtensions.kc via
# Apple's kmutil (the same mechanism as NullMoth's own install.sh).
#
# Layout expected beside this script (from EFI-v3.0-METAL-VERIFIED):
#   Kexts/       NVAccel.kext NVRMFB.kext NVRMAGDC.kext   (com.cmp40hx.*, built for macOS 26)
#   GPUBundles/  NVMTLDriver.bundle nvmtl nvmtl-allow.txt (NullMoth 3.1 Metal userland)
#
# Requirements:
#   - NVRM.kext (com.cmp40hx.nvrm7) is injected by OpenCore from the EFI tree.
#   - boot-args contain nvaccel=1 nvfb=1 (already set in the v3.0 config.plist).
#   - NVRAM csr-active-config = 0x0A43 (config.plist sets it via NVRAM->Add + Delete).
#   - GPUBundles/ present (extract CMP40HX-L6-GPUBundles-3.1.tar.gz here, or copy
#     Library/GPUBundles from the official NullMoth 3.1 package).
#
# Usage: sudo bash install-l6-auxkc.command [install|rollback|status]
set -e

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO_SRC="$HERE/Kexts"
USERLAND="$HERE/GPUBundles"
STAGE_REPO="/Library/NullMoth/l6-aux-repo"
EXT="/Library/Extensions"
GB="/Library/GPUBundles"
KC="/Library/KernelCollections/AuxiliaryKernelExtensions.kc"
KB="/System/Library/KernelCollections/BootKernelExtensions.kc"
KS="/System/Library/KernelCollections/SystemKernelExtensions.kc"
KERNEL="/System/Library/Kernels/kernel"
NAMES="NVAccel NVRMFB NVRMAGDC"
BAKROOT="/Library/NullMoth/l6-backup"

die() { echo "ERR: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "must run as root: sudo bash \"$0\" ${1:-install}"

status() {
  echo "== AuxKC =="
  ls -la "$KC" 2>/dev/null || echo "  (missing)"
  if [ -f "$KC" ]; then
    kmutil inspect -a x86_64 -A "$KC" 2>/dev/null | grep -iE "com\.cmp40hx\.|com\.nullmoth\." | head -10 || true
  fi
  echo "== /Library/Extensions =="
  for k in $NAMES NVRM; do
    p="$EXT/$k.kext/Contents/Info.plist"
    [ -f "$p" ] && echo "  $k: $(plutil -extract CFBundleIdentifier raw "$p" 2>/dev/null) $(plutil -extract CFBundleShortVersionString raw "$p" 2>/dev/null)" || echo "  $k: missing"
  done
  echo "== /Library/GPUBundles =="
  for b in NVMTLDriver.bundle nvmtl nvmtl-allow.txt; do
    [ -e "$GB/$b" ] && echo "  $b: $(stat -f '%Su:%Sg %Sp' "$GB/$b")" || echo "  $b: missing"
  done
  echo "== staged repo =="; ls "$STAGE_REPO" 2>/dev/null || echo "  (missing)"
}

install_l6() {
  [ -d "$REPO_SRC" ] || die "missing $REPO_SRC (Kexts/)"
  [ -d "$USERLAND" ] || die "missing $USERLAND (GPUBundles/). Extract CMP40HX-L6-GPUBundles-3.1.tar.gz into $HERE first"
  for k in $NAMES; do [ -d "$REPO_SRC/$k.kext" ] || die "missing $REPO_SRC/$k.kext"; done
  [ -d "$USERLAND/NVMTLDriver.bundle" ] && [ -d "$USERLAND/nvmtl" ] || die "GPUBundles incomplete"

  if ! touch "/Library/KernelCollections/.l6-write-test" 2>/dev/null; then
    die "/Library/KernelCollections not writable. Set NVRAM csr-active-config=0x0A43 (the v3.0 config.plist does this) and reboot first."
  fi
  rm -f "/Library/KernelCollections/.l6-write-test"

  TS=$(date '+%Y%m%d-%H%M%S')
  BAK="${BAKROOT}-${TS}"
  mkdir -p "$BAK"
  echo "[1/6] backup -> $BAK"
  [ -f "$KC" ] && cp -p "$KC" "$BAK/AuxiliaryKernelExtensions.kc"
  for b in NVMTLDriver.bundle nvmtl nvmtl-allow.txt; do
    [ -e "$GB/$b" ] && cp -R "$GB/$b" "$BAK/GB-$b"
  done
  for k in $NAMES NVRM; do
    [ -d "$EXT/$k.kext" ] && cp -R "$EXT/$k.kext" "$BAK/L-E-$k.kext"
  done
  echo "$TS" > "${BAKROOT}-latest"

  echo "[2/6] install aux kexts -> $STAGE_REPO and $EXT"
  rm -rf "$STAGE_REPO"; mkdir -p "$STAGE_REPO"
  for k in $NAMES; do
    cp -R "$REPO_SRC/$k.kext" "$STAGE_REPO/$k.kext"
    chown -R root:wheel "$STAGE_REPO/$k.kext"; chmod -R go-w,a+rX "$STAGE_REPO/$k.kext"
    rm -rf "$EXT/$k.kext"
    cp -R "$REPO_SRC/$k.kext" "$EXT/$k.kext"
    chown -R root:wheel "$EXT/$k.kext"; chmod -R go-w,a+rX "$EXT/$k.kext"
  done

  # Old NullMoth 2.6.5 NVRM in /L/E would enter AuxKC and compete with the
  # OpenCore-injected com.cmp40hx.nvrm7 for the PCI device: move it aside.
  if [ -f "$EXT/NVRM.kext/Contents/Info.plist" ] && \
     [ "$(plutil -extract CFBundleIdentifier raw "$EXT/NVRM.kext/Contents/Info.plist" 2>/dev/null)" = "com.nullmoth.NVRM" ]; then
    mv "$EXT/NVRM.kext" "$BAK/L-E-NVRM-moved.kext"
  fi

  echo "[3/6] install Metal userland -> $GB"
  for b in NVMTLDriver.bundle nvmtl; do
    if [ -e "$GB/$b" ]; then mv "$GB/$b" "$BAK/GB-old-$b"; fi
    cp -R "$USERLAND/$b" "$GB/$b"
  done
  cp "$USERLAND/nvmtl-allow.txt" "$GB/nvmtl-allow.txt"
  chown -R root:wheel "$GB/NVMTLDriver.bundle" "$GB/nvmtl" "$GB/nvmtl-allow.txt"
  chmod -R go-w,a+rX "$GB/NVMTLDriver.bundle" "$GB/nvmtl"
  chmod 644 "$GB/nvmtl-allow.txt"
  mkdir -p "$GB/nvmtl/aircache" "$GB/nvmtl/spvcache"
  chown -R _windowserver:wheel "$GB/nvmtl/aircache" "$GB/nvmtl/spvcache"
  chmod 755 "$GB/nvmtl/aircache" "$GB/nvmtl/spvcache"

  echo "[4/6] build AuxKC via kmutil create (Apple kxld)"
  TMPKC="/tmp/l6-aux-${TS}.kc"
  kmutil create -n aux --volume-root / --allow-missing-kdk --kernel "$KERNEL" \
    -B "$KB" -S "$KS" --repository "$EXT" -A "$TMPKC" -z \
    > "/tmp/l6-auxkmutil-${TS}.log" 2>&1 || { tail -30 "/tmp/l6-auxkmutil-${TS}.log"; die "kmutil create failed"; }
  [ -s "$TMPKC" ] || die "kmutil produced empty AuxKC"
  INS=$(kmutil inspect -a x86_64 -A "$TMPKC" 2>/dev/null)
  for id in com.cmp40hx.NVAccel com.cmp40hx.NVRMFB com.cmp40hx.NVRMAGDC; do
    printf '%s\n' "$INS" | grep -q "$id" || die "$id missing from AuxKC"
  done
  if printf '%s\n' "$INS" | grep -q "com.nullmoth"; then
    die "old com.nullmoth.* leaked into AuxKC (would conflict with com.cmp40hx.nvrm7)"
  fi

  echo "[5/6] publish AuxKC -> $KC"
  mv -f "$TMPKC" "$KC"
  chown root:wheel "$KC"; chmod 644 "$KC"

  echo "[6/6] verify"
  status
  echo
  echo "done. Reboot, wait ~2-3 min for auto-go + headless MetalPluginName restore, then check:"
  echo "  kmutil showloaded | grep -i cmp40hx"
  echo "  ioreg -r -c NVAccel -l -w0 | grep -E 'MetalPluginName|IOAccelRevision'"
  echo "  bash CMP40HX-7layer-audit.command"
}

rollback_l6() {
  LATEST=$(cat "${BAKROOT}-latest" 2>/dev/null || true)
  [ -n "$LATEST" ] && BAK="${BAKROOT}-${LATEST}" || BAK=$(ls -dt "${BAKROOT}-"* 2>/dev/null | head -1)
  [ -d "$BAK" ] || die "no backup under ${BAKROOT}-*"
  echo "rollback from $BAK"
  if [ -f "$BAK/AuxiliaryKernelExtensions.kc" ]; then cp -p "$BAK/AuxiliaryKernelExtensions.kc" "$KC"; else rm -f "$KC"; fi
  for b in NVMTLDriver.bundle nvmtl nvmtl-allow.txt; do
    rm -rf "$GB/$b"
    if [ -e "$BAK/GB-$b" ]; then cp -R "$BAK/GB-$b" "$GB/$b"; chown -R root:wheel "$GB/$b"; fi
  done
  for k in $NAMES NVRM; do
    rm -rf "$EXT/$k.kext"
    if [ -d "$BAK/L-E-$k.kext" ]; then cp -R "$BAK/L-E-$k.kext" "$EXT/$k.kext"; chown -R root:wheel "$EXT/$k.kext"; fi
  done
  [ -d "$BAK/L-E-NVRM-moved.kext" ] && {
    rm -rf "$EXT/NVRM.kext"; mv "$BAK/L-E-NVRM-moved.kext" "$EXT/NVRM.kext"; chown -R root:wheel "$EXT/NVRM.kext"
  }
  rm -rf "$STAGE_REPO"
  status
  echo "rollback done; reboot to return to the pre-L6 state."
}

case "${1:-install}" in
  install) install_l6 ;;
  rollback) rollback_l6 ;;
  status) status ;;
  *) die "usage: $0 [install|rollback|status]" ;;
esac
