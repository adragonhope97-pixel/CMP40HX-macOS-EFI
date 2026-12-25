#!/usr/bin/env python3
"""Add a __DATA,__kmod_info section_64 to a NullMoth prebuilt kext binary.

Apple clang 21's KMOD_EXPLICIT_DECL emits an external _kmod_info symbol in
__DATA,__data but no __DATA,__kmod_info section. OpenCore's PrelinkedInjectKext
requires that section (KextFindKmodAddress), otherwise injection fails with
"module start pointer is outside of kext range" / invalid parameter.

The _kmod_info (196 B) payload and its local start/stop offsets are already
valid in these prebuilt binaries, so we only need to append one section_64
descriptor pointing at the existing _kmod_info address/file offset. We insert
it into the __TEXT load-command slack (between sizeofcmds and the first
section's file offset), so no section data or file offsets move.

Usage: python3 inject-kmod-info.py <Mach-O binary> [expected bundle id]
"""
import struct
import sys

LC_SEGMENT_64 = 0x19
LC_SYMTAB = 0x2
LC_DYSYMTAB = 0xb
SECTION_64_SIZE = 80
KMOD_INFO_SIZE = 196  # sizeof(kmod_info_t)


def main():
    path = sys.argv[1]
    expected_id = sys.argv[2] if len(sys.argv) > 2 else None
    with open(path, "rb") as f:
        data = bytearray(f.read())
    assert data[:4] == b"\xcf\xfa\xed\xfe", "not a little-endian Mach-O 64 binary"

    (magic, cputype, cpusubtype, filetype, ncmds, sizeofcmds, flags, reserved) = \
        struct.unpack_from("<IIIIIIII", data, 0)
    off = 32
    end = 32 + sizeofcmds
    seg_data = None
    seg_text = None
    symtab = None
    cmds = []
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, off)
        assert cmdsize >= 8 and off + cmdsize <= end, "bad load command size"
        cmds.append((off, cmd, cmdsize))
        if cmd == LC_SEGMENT_64:
            segname = bytes(data[off + 8:off + 24]).split(b"\0", 1)[0].decode()
            nsects = struct.unpack_from("<I", data, off + 64)[0]
            if segname == "__DATA":
                seg_data = (off, cmdsize, nsects, struct.unpack_from("<QQQQ", data, off + 24))
            elif segname == "__TEXT":
                seg_text = (off, cmdsize, nsects, struct.unpack_from("<QQQQ", data, off + 24))
                # first section offset of __TEXT
                text_sec_off = struct.unpack_from("<I", data, off + 72 + 48)[0]  # section_64.offset
        elif cmd == LC_SYMTAB:
            symtab = struct.unpack_from("<IIII", data, off + 8)
        off += cmdsize
    assert off == end, "sizeofcmds mismatch"
    assert seg_data and symtab, "missing __DATA or LC_SYMTAB"

    symoff, nsyms, stroff, strsize = symtab
    strtab = data[stroff:stroff + strsize]
    kmod_addr = None
    for i in range(nsyms):
        noff = symoff + i * 16
        n_strx, n_type, n_sect, n_desc, n_value = struct.unpack_from("<IBBHQ", data, noff)
        name = strtab[n_strx:strtab.find(b"\0", n_strx)].decode("ascii", "replace")
        if name == "_kmod_info":
            kmod_addr = n_value
            break
    assert kmod_addr is not None, "_kmod_info symbol not found"

    data_off, data_cmdsize, data_nsects, (vmaddr, vmsize, fileoff, filesize) = seg_data
    assert vmaddr <= kmod_addr and kmod_addr + KMOD_INFO_SIZE <= vmaddr + filesize, \
        "_kmod_info outside __DATA file range"
    kmod_fileoff = fileoff + (kmod_addr - vmaddr)
    payload = data[kmod_fileoff:kmod_fileoff + KMOD_INFO_SIZE]
    name_field = payload[16:80].split(b"\0", 1)[0].decode("ascii", "replace")
    start, stop = struct.unpack_from("<QQ", payload, 180)  # kmod_info_t (pack 4): start@180, stop@188
    print(f"  _kmod_info: addr=0x{kmod_addr:x} fileoff=0x{kmod_fileoff:x} name={name_field} start=0x{start:x} stop=0x{stop:x}")
    assert start != 0 and stop != 0, "invalid start/stop in _kmod_info"
    if expected_id:
        assert name_field == expected_id, f"kmod_info name {name_field} != {expected_id}"

    # Optional: rename the kmod_info.name field in place (64 B, packed with NULs)
    if "--rename-id" in sys.argv:
        new_id = sys.argv[sys.argv.index("--rename-id") + 1].encode("ascii")
        assert len(new_id) <= 64, "kmod_info.name too long"
        data[kmod_fileoff + 16:kmod_fileoff + 80] = new_id.ljust(64, b"\0")
        print(f"  renamed kmod_info.name -> {new_id.decode()}")

    # --rename-only: prebuilt v3.1 kexts already have a valid _kmod_info symbol
    # (OpenCore's KextFindKmodAddress only needs that symbol, not a dedicated
    # __DATA,__kmod_info section). Growing the Mach-O header to append a section
    # shifts section file offsets without updating relocation r_address values,
    # which breaks OC injection. Keep the original Mach-O layout untouched.
    if "--rename-only" in sys.argv:
        with open(path, "wb") as f:
            f.write(data)
        print(f"  rename-only: Mach-O layout unchanged -> {path}")
        return

    # Find the __DATA section containing _kmod_info (typically __data) and split
    # it into: [prefix] [__kmod_info 196B] [tail]. This keeps the _kmod_info
    # address, its local start/stop relocations, and every symbol address unchanged.
    host_off = None
    for i in range(data_nsects):
        so = data_off + 72 + i * SECTION_64_SIZE
        s_addr, s_size, s_offset = struct.unpack_from("<QQI", data, so + 32)
        if s_addr <= kmod_addr and kmod_addr + KMOD_INFO_SIZE <= s_addr + s_size:
            host_off, h_addr, h_size, h_offset = so, s_addr, s_size, s_offset
            break
    assert host_off is not None, "no __DATA section contains _kmod_info"
    prefix = kmod_addr - h_addr
    tail = h_size - prefix - KMOD_INFO_SIZE
    struct.pack_into("<Q", data, host_off + 40, prefix)  # host section size -> prefix

    def make_sec(name, addr, size, offset):
        s = bytearray(SECTION_64_SIZE)
        s[0:16] = name.encode("ascii").ljust(16, b"\0")
        s[16:32] = b"__DATA".ljust(16, b"\0")
        struct.pack_into("<QQIIIIIIII", s, 32, addr, size, offset, 3, 0, 0, 0, 0, 0, 0)
        return s

    new_secs = [make_sec("__kmod_info", kmod_addr, KMOD_INFO_SIZE, kmod_fileoff)]
    if tail > 0:
        host_name = bytes(data[host_off:host_off + 16]).split(b"\0", 1)[0].decode()
        new_secs.append(make_sec((host_name + "_tail")[:16], kmod_addr + KMOD_INFO_SIZE,
                                 tail, kmod_fileoff + KMOD_INFO_SIZE))
    added = len(new_secs) * SECTION_64_SIZE
    pad = (-added) % 8
    shift = added + pad
    new_bytes = b"".join(new_secs)
    insert_at = data_off + 72 + data_nsects * SECTION_64_SIZE

    # If load-command slack is insufficient, grow the header by `shift` bytes and
    # shift every file offset >= end by `shift` (sections, symtab, dysymtab, etc.).
    if end + added > text_sec_off:
        for s in new_secs:
            soff = struct.unpack_from("<I", s, 48)[0]
            struct.pack_into("<I", s, 48, soff + shift)
        new_bytes = b"".join(new_secs)
        for off, cmd, cmdsize in cmds:
            if cmd == LC_SEGMENT_64:
                fo = struct.unpack_from("<Q", data, off + 40)[0]  # segment_64.fileoff
                if fo >= end:
                    struct.pack_into("<Q", data, off + 40, fo + shift)
                ns = struct.unpack_from("<I", data, off + 64)[0]
                for i in range(ns):
                    so = off + 72 + i * SECTION_64_SIZE
                    soff = struct.unpack_from("<I", data, so + 48)[0]
                    if soff >= end:
                        struct.pack_into("<I", data, so + 48, soff + shift)
            elif cmd == LC_SYMTAB:
                for f in (8, 16):
                    v = struct.unpack_from("<I", data, off + f)[0]
                    if v >= end:
                        struct.pack_into("<I", data, off + f, v + shift)
            elif cmd == LC_DYSYMTAB:
                for f in (32, 40, 48, 56, 64, 72):
                    v = struct.unpack_from("<I", data, off + f)[0]
                    if v and v >= end:
                        struct.pack_into("<I", data, off + f, v + shift)
            elif cmd in (0x1d, 0x22, 0x80000022, 0x26, 0x29, 0x80000033, 0x80000034):
                v = struct.unpack_from("<I", data, off + 8)[0]
                if v and v >= end:
                    struct.pack_into("<I", data, off + 8, v + shift)
        print(f"  header grew by {shift} B (slack was 0x{text_sec_off-end:x}, needed {added})")
        data = bytearray(data[:insert_at]) + new_bytes + data[insert_at:end] + bytes(pad) + data[end:]
    else:
        data[insert_at + added: end + added] = data[insert_at:end]
        data[insert_at:insert_at + added] = new_bytes

    struct.pack_into("<I", data, data_off + 64, data_nsects + len(new_secs))  # nsects
    struct.pack_into("<I", data, data_off + 4, data_cmdsize + added)          # cmdsize
    struct.pack_into("<I", data, 20, sizeofcmds + shift)                      # sizeofcmds (header@20)

    with open(path, "wb") as f:
        f.write(data)
    print(f"  injected __DATA,__kmod_info (+{added} B load commands) -> {path}")


if __name__ == "__main__":
    main()
