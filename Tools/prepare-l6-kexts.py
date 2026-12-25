#!/usr/bin/env python3
"""Prepare NullMoth v3.1 auxiliary kexts for OpenCore Kernel->Add injection.

For each NVAccel / NVRMFB / NVRMAGDC:
  1. copy the prebuilt kext from the extracted v3.1 pkgroot
  2. rename CFBundleIdentifier + IOKitPersonalities.*.CFBundleIdentifier
     from com.nullmoth.<Name> to com.cmp40hx.<Name> (avoid /L/E ID collisions)
  3. patch the name[] field inside the existing _kmod_info payload in place
     (--rename-only: keep prebuilt Mach-O layout untouched; OpenCore only needs
     the _kmod_info symbol, which v3.1 already exports)
  4. ad-hoc codesign
"""
import os
import plistlib
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
INJECT = os.path.join(HERE, "inject-kmod-info.py")
NAMES = ["NVAccel", "NVRMFB", "NVRMAGDC"]


def main():
    src_root, out_root = sys.argv[1], sys.argv[2]
    for name in NAMES:
        old_id = f"com.nullmoth.{name}"
        new_id = f"com.cmp40hx.{name}"
        src = os.path.join(src_root, f"{name}.kext")
        dst = os.path.join(out_root, f"{name}.kext")
        shutil.copytree(src, dst, dirs_exist_ok=True)
        plist = os.path.join(dst, "Contents", "Info.plist")
        binp = os.path.join(dst, "Contents", "MacOS", name)
        # 2) Info.plist IDs
        subprocess.run(["/usr/libexec/PlistBuddy", "-c",
                        f"Set :CFBundleIdentifier {new_id}", plist], check=True)
        with open(plist, "rb") as f:
            personalities = list(plistlib.load(f).get("IOKitPersonalities", {}).keys())
        for key in personalities:
            subprocess.run(["/usr/libexec/PlistBuddy", "-c",
                            f"Set :IOKitPersonalities:{key}:CFBundleIdentifier {new_id}", plist], check=True)
        if name == "NVAccel":
            # /Library/GPUBundles is SIP-restricted (root cannot replace); v3.1 userland
            # is installed to the writable /Library/NullMoth/GPUBundles instead.
            subprocess.run(["/usr/libexec/PlistBuddy", "-c",
                            "Set :IOKitPersonalities:NVAccel:MetalPluginName "
                            "/Library/NullMoth/GPUBundles/NVMTLDriver", plist], check=True)
        # 3) rename kmod_info.name in place, keep Mach-O layout untouched
        subprocess.run([sys.executable, INJECT, binp, old_id, "--rename-id", new_id,
                        "--rename-only"], check=True)
        # 4) ad-hoc sign
        subprocess.run(["codesign", "-s", "-", "--force", "--deep", dst], check=True)
        print(f"OK {name}: {new_id} sha={subprocess.check_output(['shasum','-a','256',binp], text=True).split()[0]}")


if __name__ == "__main__":
    main()
