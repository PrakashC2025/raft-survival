#!/bin/bash
# Builds addons/nova_ears without the Android NDK: the C file needs nothing from
# libc but dlopen/dlsym. $1 = unpacked sherpa-onnx linux release (for its header).
#   godot --headless --dump-gdextension-interface   (next to this file first)
set -e
here=$(cd "$(dirname "$0")" && pwd); out=$here/../../addons/nova_ears; tmp=$(mktemp -d)
flags="-O2 -fPIC -shared -fvisibility=hidden -fno-stack-protector -Wall -I$here -I$1/include"
clang $flags -o $out/libnova_ears.linux.so $here/ears.c -ldl
# A stand-in for Android's own libdl.so, only to link against.
echo 'void dlopen(void){} void dlsym(void){}' > $tmp/dl.c
clang --target=aarch64-linux-android24 -nostdlib -shared -fPIC -fuse-ld=lld -Wl,-soname,libdl.so -o $tmp/libdl.so $tmp/dl.c 
clang --target=aarch64-linux-android24 -ffreestanding -nostdlib $flags -fuse-ld=lld -Wl,-z,max-page-size=16384 -Wl,-soname,libnova_ears.android.so \
	-Wl,-z,defs -L$tmp -o $out/libnova_ears.android.so $here/ears.c -ldl
rm -r $tmp; ls -la $out
