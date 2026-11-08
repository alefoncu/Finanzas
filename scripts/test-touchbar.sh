#!/bin/zsh
# Standalone native-control checks; no app launch, database or Touch Bar hardware needed.
set -euo pipefail
cd "$(dirname "$0")/.."
swiftc -module-cache-path /tmp/finanzas-touchbar-modules -D TOUCH_BAR_SMOKE_TEST \
  Finanzas/Components/NativeTouchBar.swift FinanzasTests/NativeTouchBarSmokeTests.swift \
  -o /tmp/finanzas-touchbar-smoke
/tmp/finanzas-touchbar-smoke
