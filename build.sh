#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app=".build/Quick Translate.app"
mkdir -p "$app/Contents/MacOS" .build/cache
cp Info.plist "$app/Contents/"
flags=(-module-cache-path "$PWD/.build/cache" -target "$(uname -m)-apple-macosx15.0" -parse-as-library)
swiftc "${flags[@]}" -O Sources/*.swift -o "$app/Contents/MacOS/QuickTranslate"
mkdir -p .build/AppIcon.iconset "$app/Contents/Resources"
swift -module-cache-path "$PWD/.build/cache" Tools/Icon.swift
iconutil -c icns .build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
cp Resources/* "$app/Contents/Resources/"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [[ "${1:-}" == test ]]; then
    swiftc "${flags[@]}" Sources/Engine.swift Sources/Clipboard.swift Sources/OCRFilter.swift Sources/ThaiWords.swift Sources/Pronunciation.swift Sources/Deck.swift Tests/*.swift -o .build/check
    cp Resources/ipa.json .build/
    .build/check
fi
if [[ "${1:-}" == test-ui ]]; then
    sources=()
    for file in Sources/*.swift; do
        if [[ "$file" != Sources/App.swift ]]; then sources+=("$file"); fi
    done
    swiftc "${flags[@]}" "${sources[@]}" Tests/UI/Popover.swift -o .build/check-popover
    .build/check-popover
fi
