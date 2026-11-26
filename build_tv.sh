#!/bin/bash
# Build the Glass Launcher APK for 32-bit ARM TVs (most Fire TVs).
#
# Personal settings (location, mosque, wallpaper) come from glass.local.env,
# which is gitignored. Copy glass.local.env.example to get started.
set -e
cd "$(dirname "$0")"
export JAVA_HOME="${JAVA_HOME:-/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home}"
export ANDROID_HOME="${ANDROID_HOME:-/opt/homebrew/share/android-commandlinetools}"
export PATH="${FLUTTER_HOME:-$HOME/.local/flutter-3.24.5}/bin:$JAVA_HOME/bin:$PATH"
export UNIVERSAL_ONLY=true

DEFINES=()
if [ -f glass.local.env ]; then
  while IFS='=' read -r key value; do
    [[ -z "$key" || "$key" == \#* ]] && continue
    value="${value%\"}"; value="${value#\"}"
    DEFINES+=("--dart-define=$key=$value")
  done < glass.local.env
fi

flutter pub get >/dev/null
flutter build apk --release --target-platform android-arm "${DEFINES[@]}" "$@"
ls -la build/app/outputs/flutter-apk/*.apk
