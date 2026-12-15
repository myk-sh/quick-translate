# Quick Translate

A macOS menu bar app for translating clipboard text into English.

1. Copy text or an image. To capture part of the screen directly to the clipboard, press **Control + Shift + Command + 4** and drag over the text.
2. Click the translation icon in the menu bar. Quick Translate pastes the text, detects its language and translates it immediately.
3. To replace the clipboard with the result, click **Copy English** or press ⇧⌘C.

Press ⌘V to refresh the open panel. Use the language menu to correct a guess, especially for single words. Click **Quit** in the panel or press ⌘Q.

Right-click or Control-click the menu bar icon to translate the clipboard, show the app in Finder, or quit. Opening this menu leaves the clipboard unread.

## On-device translation

Quick Translate uses [Apple Translation](https://developer.apple.com/documentation/translation) and prefers the high-fidelity strategy on macOS 26.4 and later. macOS may ask to download language packs or clarify the language. Support depends on the Mac and OS. Downloaded languages work offline. Text recognized as English passes through unchanged.

For PNG and TIFF images, Apple Vision recognizes text locally before translation. OCR language support varies by macOS version. Crop tightly around text for better results. The original screenshot stays on the clipboard until you copy the translation.

The app reads clipboard content only on open or paste. It has no clipboard monitor, translation history, analytics, cloud fallback or API keys.

## Build

Use macOS 15 or later with Xcode and the macOS 26.4 SDK or newer. From the repository root run

```sh
./build.sh test
open ".build/Quick Translate.app"
```

The script builds an ad hoc signed app for the current architecture. Drag the app into Applications to keep it. Tests render Thai and English images and verify local OCR using an isolated clipboard. They run translation examples only for installed language packs on macOS 26.4 or later.
