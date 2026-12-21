#!/bin/bash
# Renders the README screenshots from Petal's made-up demo disk (PETAL_DEMO=1), in light and dark,
# so they never show anything from your own Mac. Needs Screen Recording permission for your terminal.
#   ./build.sh && scripts/screenshots.sh
set -euo pipefail
cd "$(dirname "$0")/.."

APP=build/Petal.app
[ -d "$APP" ] || { echo "Missing $APP — run ./build.sh first" >&2; exit 1; }
WINID=$(mktemp -d)/winid
cat > "$WINID.swift" <<'SWIFT'
import CoreGraphics
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
for w in list where (w[kCGWindowOwnerName as String] as? String) == "Petal" && (w[kCGWindowLayer as String] as? Int) == 0 {
    print(w[kCGWindowNumber as String]!); break
}
SWIFT
swiftc -o "$WINID" "$WINID.swift"

shoot() { # name, then extra environment for the demo
  local name=$1; shift
  for look in light dark; do
    pkill -x Petal 2>/dev/null || true
    sleep 0.5
    local env=(--env PETAL_DEMO=1 --env "PETAL_APPEARANCE=$look")
    for kv in "$@"; do env+=(--env "$kv"); done
    open "${env[@]}" "$APP"
    sleep 3
    screencapture -l "$("$WINID")" "docs/screenshot-$name-$look.png"
    sips --resampleWidth 1760 "docs/screenshot-$name-$look.png" >/dev/null
    echo "docs/screenshot-$name-$look.png"
  done
  pkill -x Petal 2>/dev/null || true
}

shoot map
shoot folder "PETAL_DEMO_PATH=Users/alex" \
  "PETAL_DEMO_COLLECT=Users/alex/Downloads/macOS Installer.dmg,Users/alex/Library/Developer/Xcode/iOS DeviceSupport,Users/alex/Documents/Projects/vm-images"
