#!/usr/bin/env python3
"""Give every 3D picture phone (ETC2/ASTC) compression before an Android export.

Godot's editor switches a picture to video compression only after it has drawn
it on a model. A fresh checkout imported from the command line never does, so
all model pictures reached the phone uncompressed: about 1 GB of video memory,
enough for a 4 GB phone to stop at a blank screen after the opening film.

  godot --headless --import            # writes the .import files
  python3 tools/phone_textures.py      # this file; prints what it changed
  godot --headless --import            # imports again with compression

`--check` changes nothing and fails if a picture still needs the treatment.
Pictures for the interface, the sky and the film stay as they are.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FOLDERS = ("models", "3d models", "textures/salvage", "textures/construction", "textures/underwater",
           "textures/wildlife", "textures/island", "textures/foliage", "textures/boat")
LARGEST = 1024          # model pictures wider than this are halved for phones
KEEP_SIZE = ("models/armoury", "textures/construction", "textures/foliage")
SKIP = ("_mask", "colormap", "sea_turtle_", "wild_boar_", "kelp.svg", "swim_droplet.svg")  # flat colour charts and drawings


def main() -> int:
    check = "--check" in sys.argv
    changed = []
    for folder in FOLDERS:
        for where, _, names in os.walk(os.path.join(ROOT, folder)):
            for name in names:
                if not name.endswith(".import") or any(part in name for part in SKIP):
                    continue
                path = os.path.join(where, name)
                rel = os.path.relpath(path, ROOT).replace(os.sep, "/")
                with open(path, encoding="utf-8") as handle:
                    text = handle.read()
                if 'importer="texture"' not in text:
                    continue
                new = re.sub(r"compress/mode=\d", "compress/mode=2", text)
                new = re.sub(r"mipmaps/generate=\w+", "mipmaps/generate=true", new)
                if "compress/mode=2" not in text:
                    # Several game shaders read all three channels of a normal
                    # picture, so it is never packed into two.
                    new = re.sub(r"compress/normal_map=\d", "compress/normal_map=2", new)
                if not rel.startswith(KEEP_SIZE):
                    new = re.sub(r"process/size_limit=0\b", "process/size_limit=%d" % LARGEST, new)
                if new != text:
                    changed.append(rel)
                    if not check:
                        with open(path, "w", encoding="utf-8") as handle:
                            handle.write(new)
    print("%s %d picture(s)" % ("still to compress:" if check else "set phone compression on", len(changed)))
    if check:
        print("\n".join(changed[:20]))
    return 1 if check and changed else 0


if __name__ == "__main__":
    sys.exit(main())
