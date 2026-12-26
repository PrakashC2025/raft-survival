#!/usr/bin/env python3
"""Puts NOVA's Voice class into Godot's Android template, so no Gradle build is needed.
   template.py <android_release.apk of Godot> <new template.apk>
Name the new file in custom_template/release of the export preset. It adds
classes2.dex, and <queries> for the speech recogniser to the manifest."""
import struct, sys, zipfile, pathlib
def strings(b, at):
    kind, head, size, n, styles, flags, first, _ = struct.unpack_from("<HHIIIIII", b, at)
    assert kind == 1 and styles == 0
    out = []
    for i in range(n):
        p = at + first + struct.unpack_from("<I", b, at + head + 4 * i)[0]
        if flags & 256:
            def one(p):
                v = b[p]; return (((v & 127) << 8) | b[p + 1], p + 2) if v & 128 else (v, p + 1)
            _, p = one(p); m, p = one(p); out.append(b[p:p + m].decode("utf-8"))
        else:
            m = struct.unpack_from("<H", b, p)[0]; assert m < 32768; out.append(b[p + 2:p + 2 + 2 * m].decode("utf-16le"))
    return out, size
def pool(all_):
    offs, data = [], b""
    for s in all_:
        offs.append(len(data)); e = s.encode("utf-16le"); data += struct.pack("<H", len(e) // 2) + e + b"\0\0"
    data += b"\0" * (-len(data) % 4); first = 28 + 4 * len(offs)
    return struct.pack("<HHIIIIII", 1, 28, first + len(data), len(offs), 0, 0, first, 0) + struct.pack("<%dI" % len(offs), *offs) + data
def patch(b):
    all_, size = strings(b, 8); rest = b[8 + size:]
    if "queries" in all_: return b
    def at(s):
        if s not in all_: all_.append(s)
        return all_.index(s)
    none = 0xffffffff; uri = all_.index("http://schemas.android.com/apk/res/android"); name = all_.index("name")
    def start(tag, value=None):
        a = b"" if value is None else struct.pack("<IIIHBBI", uri, name, at(value), 8, 0, 3, at(value))
        return struct.pack("<HHIIIIIHHHHHH", 0x102, 16, 36 + len(a), 1, none, none, at(tag), 20, 20, 1 if a else 0, 0, 0, 0) + a
    def end(tag): return struct.pack("<HHIIIII", 0x103, 16, 24, 1, none, none, at(tag))
    extra = start("queries") + start("intent") + start("action", "android.speech.RecognitionService") + end("action") + end("intent") + end("queries")
    p, spot = 0, None
    while p < len(rest):
        kind, _, n = struct.unpack_from("<HHI", rest, p)
        if kind == 0x102 and all_[struct.unpack_from("<I", rest, p + 20)[0]] == "application": spot = p; break
        p += n
    body = pool(all_) + rest[:spot] + extra + rest[spot:]
    return struct.pack("<HHI", 3, 8, 8 + len(body)) + body
def show(b):
    all_, size = strings(b, 8); p = 8 + size; deep = 0
    while p < len(b):
        kind, _, n = struct.unpack_from("<HHI", b, p)
        if kind == 0x102:
            c = struct.unpack_from("<H", b, p + 28)[0]; v = []
            for i in range(c):
                _, k, raw, _, _, t, d = struct.unpack_from("<IIIHBBI", b, p + 36 + 20 * i); v.append(all_[k] + "=" + (all_[d] if t == 3 else hex(d)))
            print("  " * deep + all_[struct.unpack_from("<I", b, p + 20)[0]], *v); deep += 1
        elif kind == 0x103: deep -= 1
        p += n
if __name__ == "__main__":
    if sys.argv[1] == "show": show(zipfile.ZipFile(sys.argv[2]).read("AndroidManifest.xml")); sys.exit()
    with zipfile.ZipFile(sys.argv[1]) as a, zipfile.ZipFile(sys.argv[2], "w") as o:
        for i in a.infolist():
            d = a.read(i); o.writestr(i, patch(d) if i.filename == "AndroidManifest.xml" else d, i.compress_type)
        o.writestr("classes2.dex", (pathlib.Path(__file__).parent / "classes2.dex").read_bytes(), zipfile.ZIP_DEFLATED)
