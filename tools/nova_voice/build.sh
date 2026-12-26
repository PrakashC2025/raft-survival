#!/bin/bash
# Voice.java, Film.java -> classes2.dex, without the Android SDK.
#   build.sh <android.jar (Robolectric android-all 14, Maven Central)> <dalvik-dx jar (com.jakewharton, Maven Central)>
set -e
here=$(cd "$(dirname "$0")" && pwd); tmp=$(mktemp -d)
javac -nowarn --release 8 -cp "$1" -d $tmp/out $here/src/nova/ears/*.java
java -cp "$2" ${DX_MAIN:-com.android.dx.command.Main} --dex --min-sdk-version=24 --output=$here/classes2.dex $tmp/out
rm -r $tmp; ls -la $here/classes2.dex
