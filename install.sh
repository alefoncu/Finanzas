#!/bin/zsh
# Builds a Release version (ad-hoc signed, sandboxed) and installs it in /Applications.
set -e
set -o pipefail
cd "$(dirname "$0")"
xcodegen generate -q
xcodebuild -project Finanzas.xcodeproj -scheme Finanzas -configuration Release -destination 'platform=macOS' \
  -derivedDataPath /tmp/finanzas-release CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=YES CODE_SIGNING_ALLOWED=YES \
  COMPILATION_CACHE_ENABLE_CACHING=NO build 2>&1 | grep -E "error:|BUILD"
APP=/tmp/finanzas-release/Build/Products/Release/Finanzas.app
[[ -d "$APP" ]] || { echo "Build failed"; exit 1 }
pkill -x Saldo 2>/dev/null || true
pkill -x Finanzas 2>/dev/null || true
# An older copy goes to the Trash instead of being deleted.
[[ -d /Applications/Saldo.app ]] && mv /Applications/Saldo.app "$HOME/.Trash/Saldo-$(date +%s).app"
[[ -d /Applications/Finanzas.app ]] && mv /Applications/Finanzas.app "$HOME/.Trash/Finanzas-$(date +%s).app"
true
ditto "$APP" /Applications/Finanzas.app && echo "Installed in /Applications/Finanzas.app"
