#!/bin/bash
# Builds InsertBridge.apk with the same gradle-free pipeline as Sleep Guard.
set -euo pipefail
cd "$(dirname "$0")"
SDK=${ANDROID_SDK:-$HOME/tools/android-sdk}
BT=$SDK/build-tools/35.0.0
JAR=$SDK/platforms/android-37.2/android.jar
[ -f "$JAR" ] || JAR=$SDK/platforms/android-36/android.jar
[ -f "$JAR" ] || JAR=$SDK/platforms/android-35/android.jar
CONF=$(cd "$(dirname "$0")" && pwd)/.conf
KS=$CONF/app-signing.jks
VERSION_CODE=${VERSION_CODE:-$(( $(date +%s) / 60 ))}
VERSION_NAME=${VERSION_NAME:-0.$VERSION_CODE}

mkdir -p "$CONF" 2>/dev/null; chmod 700 "$CONF" 2>/dev/null || true
if [ -z "${KS_PASS:-}" ]; then
    if [ ! -f "$CONF/app-signing.pass" ]; then
        (umask 077; head -c 24 /dev/urandom | base64 | tr -d '/+=' > "$CONF/app-signing.pass")
    fi
    KS_PASS=$(cat "$CONF/app-signing.pass")
fi
if [ ! -f "$KS" ]; then
    keytool -genkeypair -keystore "$KS" -storepass "$KS_PASS" -keypass "$KS_PASS" -alias insertbridge \
        -keyalg RSA -keysize 3072 -validity 10000 -dname "CN=Insert Bridge (local build)" >/dev/null 2>&1
    chmod 600 "$KS"
fi

B=build/$(date +%Y%m%d-%H%M%S)
mkdir -p "$B/classes" "$B/gen"
"$BT/aapt2" compile --dir res -o "$B/res.zip"
"$BT/aapt2" link -o "$B/unsigned.apk" -I "$JAR" --manifest AndroidManifest.xml \
    --min-sdk-version 33 --target-sdk-version 35 --version-code "$VERSION_CODE" --version-name "$VERSION_NAME" \
    --java "$B/gen" "$B/res.zip"
javac -Xlint:-options -source 11 -target 11 -cp "$JAR" -d "$B/classes" \
    "$B/gen/local/insertbridge/R.java" src/local/insertbridge/*.java
"$BT/d8" --min-api 33 --lib "$JAR" --output "$B" $(find "$B/classes" -name '*.class')
python3 -I -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1], "a").write(sys.argv[2], "classes.dex")' \
    "$B/unsigned.apk" "$B/classes.dex"
"$BT/zipalign" -p -f 4 "$B/unsigned.apk" "$B/aligned.apk"
"$BT/apksigner" sign --ks "$KS" --ks-pass "pass:$KS_PASS" --out InsertBridge.apk "$B/aligned.apk"
"$BT/apksigner" verify InsertBridge.apk >/dev/null
echo "Built $(pwd)/InsertBridge.apk"
