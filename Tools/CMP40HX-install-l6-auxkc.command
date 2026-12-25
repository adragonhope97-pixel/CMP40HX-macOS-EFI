#!/bin/bash
# CMP40HX L6 Metal (NullMoth 3.1 aux kexts + userland) via AuxKC — official NullMoth mechanism.
#
# Why AuxKC: OpenCore Kernel->Add prelink injection cannot vtable-patch kexts that
# subclass IOAcceleratorFamily2 / IOGraphicsFamily / AppleGraphicsDeviceControl,
# because those kexts are not in Boot KC (OCAK: "Vtable patching failed for kext
# com.cmp40hx.NVAccel"). Apple's kxld via kmutil create handles them correctly.
#
# Requirements: CsrActiveConfig=0x0A43 active (OpenCore Misc->Security), so that
# /Library/KernelCollections and /Library/GPUBundles are writable by root.
#
# Usage: sudo bash CMP40HX-install-l6-auxkc.command [install|rollback|status]
set -e
L6="/Volumes/系统/CMP40HX-L6"
REPO="${L6}/AuxKC-repo"
USERLAND="${L6}/GPUBundles"
KC="/Library/KernelCollections/AuxiliaryKernelExtensions.kc"
KB="/System/Library/KernelCollections/BootKernelExtensions.kc"
KS="/System/Library/KernelCollections/SystemKernelExtensions.kc"
KERNEL="/System/Library/Kernels/kernel"
GB="/Library/GPUBundles"
EXT="/Library/Extensions"
NAMES="NVAccel NVRMFB NVRMAGDC"
STAGE_REPO="/Library/NullMoth/l6-aux-repo"
BAKROOT="/Library/NullMoth/l6-backup"

die() { echo "ERR: $*" >&2; exit 1; }

status() {
  echo "== AuxKC =="
  ls -la "$KC" 2>/dev/null || echo "  (missing)"
  if [ -f "$KC" ]; then
    kmutil inspect -a x86_64 -A "$KC" 2>/dev/null | grep -iE "cmp40hx|cmp40hx\." | head -10 || true
  fi
  echo "== /Library/Extensions =="
  for k in $NAMES; do
    [ -f "$EXT/$k.kext/Contents/Info.plist" ] && echo "  $k: $(plutil -extract CFBundleIdentifier raw "$EXT/$k.kext/Contents/Info.plist") $(plutil -extract CFBundleShortVersionString raw "$EXT/$k.kext/Contents/Info.plist")" || echo "  $k: missing"
  done
  echo "== /Library/GPUBundles =="
  for b in NVMTLDriver.bundle nvmtl nvmtl-allow.txt; do
    [ -e "$GB/$b" ] && echo "  $b $(stat -f '%Su:%Sg %Sp' "$GB/$b")" || echo "  $b missing"
  done
  echo "== staged repo =="; ls "$REPO" 2>/dev/null || echo "  (missing)"
}

install_l6() {
  [ -d "$REPO" ] || die "missing $REPO"
  if ! touch "/Library/KernelCollections/.l6-write-test" 2>/dev/null; then
    die "/Library/KernelCollections not writable (SIP not 0x0A43?). Reboot with OpenCore CsrActiveConfig=0x0A43 first."
  fi
  rm -f "/Library/KernelCollections/.l6-write-test"

  TS=$(date '+%Y%m%d-%H%M%S')
  BAK="${BAKROOT}-${TS}"
  mkdir -p "$BAK"
  echo "[1/6] backup -> $BAK"
  [ -f "$KC" ] && cp -p "$KC" "$BAK/AuxiliaryKernelExtensions.kc"
  for b in NVMTLDriver.bundle nvmtl nvmtl-allow.txt; do
    [ -e "$GB/$b" ] && cp -R "$GB/$b" "$BAK/$b"
  done
  for k in $NAMES NVRM; do
    [ -d "$EXT/$k.kext" ] && cp -R "$EXT/$k.kext" "$BAK/L-E-$k.kext"
  done
  echo "$TS" > "$BAKROOT-latest"

  echo "[2/6] install source-built 3.1 aux kexts -> $STAGE_REPO + $EXT"
  rm -rf "$STAGE_REPO"; mkdir -p "$STAGE_REPO"
  for k in $NAMES; do
    ditto "$REPO/$k.kext" "$STAGE_REPO/$k.kext"
    chown -R root:wheel "$STAGE_REPO/$k.kext"; chmod -R go-w "$STAGE_REPO/$k.kext"
    rm -rf "$EXT/$k.kext"
    ditto "$REPO/$k.kext" "$EXT/$k.kext"
    chown -R root:wheel "$EXT/$k.kext"; chmod -R go-w,a+rX "$EXT/$k.kext"
  done
  # The old NullMoth 2.6.5 NVRM in /L/E would enter AuxKC and fight the OC-injected
  # com.cmp40hx.nvrm7 for the PCI device; move it aside into this run's backup.
  if [ -f "$EXT/NVRM.kext/Contents/Info.plist" ] && \
     [ "$(plutil -extract CFBundleIdentifier raw "$EXT/NVRM.kext/Contents/Info.plist" 2>/dev/null)" = "com.nullmoth.NVRM" ]; then
    mv "$EXT/NVRM.kext" "$BAK/L-E-NVRM-moved.kext"
  fi

  echo "[3/6] install 3.1 userland -> $GB"
  [ -d "$USERLAND" ] || die "missing $USERLAND"
  for b in NVMTLDriver.bundle nvmtl; do
    if [ -e "$GB/$b" ]; then mv "$GB/$b" "$BAK/GB-old-$b"; fi
    ditto "$USERLAND/$b" "$GB/$b"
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
  kmutil inspect -a x86_64 -A "$TMPKC" 2>/dev/null | grep -q "com.cmp40hx.NVAccel" || die "NVAccel missing from AuxKC"
  kmutil inspect -a x86_64 -A "$TMPKC" 2>/dev/null | grep -q "com.cmp40hx.NVRMFB" || die "NVRMFB missing from AuxKC"
  kmutil inspect -a x86_64 -A "$TMPKC" 2>/dev/null | grep -q "com.cmp40hx.NVRMAGDC" || die "NVRMAGDC missing from AuxKC"
  if kmutil inspect -a x86_64 -A "$TMPKC" 2>/dev/null | grep -q "com.nullmoth"; then
    die "old com.nullmoth.* leaked into AuxKC (conflicts with com.cmp40hx.nvrm7)"
  fi

  echo "[5/6] publish AuxKC -> $KC"
  mv -f "$TMPKC" "$KC"
  chown root:wheel "$KC"; chmod 644 "$KC"

  echo "[6/6] verify"
  status
  echo
  echo "安装完成。重启后验证："
  echo "  kmutil showloaded | grep -i cmp40hx"
  echo "  bash \"/Volumes/系统/CMP40HX-7layer-audit.command\""
}

rollback_l6() {
  LATEST=$(cat "$BAKROOT-latest" 2>/dev/null || true)
  [ -n "$LATEST" ] && BAK="${BAKROOT}-${LATEST}" || BAK=$(ls -dt "${BAKROOT}-"* 2>/dev/null | head -1)
  [ -d "$BAK" ] || die "no backup found under ${BAKROOT}-*"
  echo "rollback from $BAK"
  if [ -f "$BAK/AuxiliaryKernelExtensions.kc" ]; then cp -p "$BAK/AuxiliaryKernelExtensions.kc" "$KC"; else rm -f "$KC"; fi
  for b in NVMTLDriver.bundle nvmtl nvmtl-allow.txt; do
    rm -rf "$GB/$b"
    [ -e "$BAK/$b" ] && { cp -R "$BAK/$b" "$GB/$b"; chown -R root:wheel "$GB/$b"; }
  done
  for k in $NAMES NVRM; do
    [ -d "$BAK/L-E-$k.kext" ] && { rm -rf "$EXT/$k.kext"; cp -R "$BAK/L-E-$k.kext" "$EXT/$k.kext"; chown -R root:wheel "$EXT/$k.kext"; }
  done
  [ -d "$BAK/L-E-NVRM-moved.kext" ] && { rm -rf "$EXT/NVRM.kext"; mv "$BAK/L-E-NVRM-moved.kext" "$EXT/NVRM.kext"; chown -R root:wheel "$EXT/NVRM.kext"; }
  rm -rf "$STAGE_REPO"
  status
  echo "回滚完成，重启后回到 v2.0（L4/L5 PASS，无 L6）。"
}

case "${1:-install}" in
  install) install_l6 ;;
  rollback) rollback_l6 ;;
  status) status ;;
  *) die "usage: $0 [install|rollback|status]" ;;
esac
