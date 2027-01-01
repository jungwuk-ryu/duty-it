#!/bin/bash
set -euo pipefail

repo_root=$(git rev-parse --show-toplevel)
cd "$repo_root"

# Restore generated configuration before analyzing the app or running tests.
printf '%s' "${GOOGLESERVICE_INFO_PLIST_B64:?}" | base64 -D > ios/Runner/GoogleService-Info.plist
printf '%s' "${FIREBASE_OPTIONS_B64:?}" | base64 -D > lib/firebase_options.dart
printf '%s' "${FIREBASE_JSON_B64:?}" | base64 -D > firebase.json
printf 'server=%s\n' "${SERVER_ADDRESS:?}" > .env

timed() {
  local name=$1 start=$SECONDS
  shift
  echo "[CI] Starting $name"
  "$@"
  echo "[CI] Finished $name in $((SECONDS - start))s"
}

flutter_version=$(cat .flutter-version)
export FLUTTER_ROOT="${FLUTTER_ROOT:-$HOME/flutter-$flutter_version}"
export PATH="$FLUTTER_ROOT/bin:$PATH"

prepare_flutter() {
  if [[ ! -d "$FLUTTER_ROOT/.git" ]]; then
    git clone --depth 1 --branch "$flutter_version" https://github.com/flutter/flutter.git "$FLUTTER_ROOT"
  fi
  if [[ "$(git -C "$FLUTTER_ROOT" describe --tags --exact-match HEAD)" != "$flutter_version" ]]; then
    echo "Expected Flutter $flutter_version at $FLUTTER_ROOT" >&2
    exit 1
  fi
  flutter pub get --enforce-lockfile
}

prepare_cocoapods() {
  local pods_version ruby_bin
  pods_version=$(awk '$1 == "COCOAPODS:" { print $2 }' ios/Podfile.lock)
  if [[ -z "$pods_version" ]]; then
    echo "Missing CocoaPods version in ios/Podfile.lock" >&2
    exit 1
  fi
  if [[ "$(pod --version 2>/dev/null || true)" != "$pods_version" ]]; then
    # Some Cloud images have only system Ruby. Avoid updating unrelated tools.
    HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1 brew install ruby@3.3
    export GEM_HOME="$HOME/.ci-cocoapods"
    ruby_bin=$(brew --prefix ruby@3.3)/bin
    export PATH="$GEM_HOME/bin:$ruby_bin:$PATH"
    gem install --no-document cocoapods --version "$pods_version"
    [[ "$(pod --version)" == "$pods_version" ]]
  fi
}

# Reap outstanding jobs on failure. Explicit waits below propagate each status.
trap 'wait' EXIT
timed "Flutter SDK and packages" prepare_flutter &
flutter_pid=$!
timed "CocoaPods setup" prepare_cocoapods
wait "$flutter_pid"

# Flutter deduplicates overlapping directories. Start the timer-heavy widget
# tests early so they run alongside the rest of the full suite.
timed "Flutter tests" flutter test --no-pub --reporter failures-only test/app/services/home_widget test &
tests_pid=$!
timed "Flutter analysis" flutter analyze --no-pub &
analysis_pid=$!

timed "FlutterFire CLI" dart pub global activate flutterfire_cli 1.3.1

# Flutter fetches its iOS artifacts and runs pod install during --config-only.
# Scope the deployment-mode wrapper to this command.
export CI_POD_BIN
CI_POD_BIN=$(command -v pod)
PATH="$repo_root/ios/ci_scripts/bin:$PATH" timed "iOS configuration and Pods" \
  flutter build ios --release --no-pub --config-only --no-codesign

wait "$analysis_pid"
wait "$tests_pid"
cmp ios/Podfile.lock ios/Pods/Manifest.lock
git diff --exit-code -- ios/Podfile ios/Podfile.lock pubspec.lock
echo "[CI] Post-clone completed in ${SECONDS}s"
