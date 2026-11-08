#!/bin/zsh
# Regenerates the Xcode project and builds the macOS app. Usage: ./build.sh [test]
set -e
set -o pipefail
cd "$(dirname "$0")"
xcodegen generate -q
# Consume all output: head could terminate the build with SIGPIPE. Keep a full
# log outside iCloud and propagate xcodebuild's status through the pipeline.
BUILD_LOG=$(mktemp /tmp/finanzas-build.XXXXXX)
echo "Build log: $BUILD_LOG"
if [[ "$1" == "test" ]]; then
  xcodebuild -project Finanzas.xcodeproj -scheme Finanzas -destination 'platform=macOS' -derivedDataPath /tmp/finanzas-dd CODE_SIGNING_ALLOWED=NO COMPILATION_CACHE_ENABLE_CACHING=NO test 2>&1
else
  xcodebuild -project Finanzas.xcodeproj -scheme Finanzas -destination 'platform=macOS' -derivedDataPath /tmp/finanzas-dd CODE_SIGNING_ALLOWED=NO COMPILATION_CACHE_ENABLE_CACHING=NO build 2>&1
fi | tee "$BUILD_LOG" | awk -v limit="${LINES_MAX:-60}" '
  /error:|warning: .*swift|BUILD|Test Suite|Executed|✘|passed|failed/ {
    if (++shown <= limit) print
  }
'
