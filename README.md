# Typeitdown

[![Support on Ko-fi](https://img.shields.io/badge/Buy%20Me%20a%20Coffee-ko--fi.com%2Fartlands-FF5E5B?logo=ko-fi&logoColor=white)](https://ko-fi.com/artlands)
[![macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple&logoColor=white)](https://github.com/Artlands/Typeitdown/releases)

A native macOS Markdown editor inspired by [Typora](https://typora.io/), combining a lightweight **SwiftUI / AppKit** macOS shell with an offline **Visual & Source Code** Markdown editor and an authentic mechanical **Typewriter Mode**.

## Features

- **Seamless Visual Editing + Source Code Mode (`⌘/`)**
  - Type Markdown naturally (`# `, `**bold**`, `- [ ] `, ```` ```swift ````, `$$`, `$E=mc^2$`) and see instant rich formatting.
  - Switch seamlessly to a syntax-highlighted **CodeMirror 6** Source Code editor with `⌘/`, preserving exact caret position in both directions.
- **Mechanical Typewriter Mode (`F9`)**
  - Choose between three vintage mechanical typewriters—**Classic Enamel (1950s)**, **Valentine Red (1969)**, and **Royal Brass (1920s)**—each with its own chassis finish, sculpted keycap style, desk & archival paper aesthetic, and distinct offline synthesized mechanical audio.
  - Features an interactive sculpted carriage return lever, **scroll-animated knurled platen knobs** (drag or scroll either knob to feed paper), counter-rotating paper-bail pinch rollers, a **33-bar forged steel typebar basket** where each key swings its own individual bar out of the fan, rotating perforated ribbon spools, tracking ribbon vibrator, and per-character **Black / Red / Sepia** ribbon ink.
- **Workspace File Tree & Live Document Outline (`⇧⌘L`)**
  - Open any folder (`⇧⌘O`), filter files, create/rename/trash Markdown files & subfolders, or jump across headings in a live-tracked outline.
- **Themes, Focus Mode & Immersive Full Screen**
  - **Themes**: GitHub, Light, Dark, and Newsprint.
  - **Focus Mode (`F8`)**: Dims surrounding paragraphs.
  - **Immersive Full Screen (`⌃⌘F`)**: Edge-to-edge canvas with auto-hiding sidebar and hover-reveal floating bars.
  - **Proportional Paper Zoom (`⌘+` / `⌘-` / `⌃⌘0`)**: Scales the paper and typewriter from `70%` to `200%` without reflowing text.
- **Markdown Cheatsheet (`⇧⌘M`)**
  - Toggleable side reference panel (styled as a taped, draggable paper note in Typewriter Mode) covering headings, inline formatting, lists, links, tables, math, and Mermaid diagrams with click-to-copy syntax.
- **Rich Blocks & 1:1 Export**
  - Syntax-highlighted code blocks, interactive aligned tables, offline KaTeX math (`$...$` and `$$...$$`), live Mermaid diagrams, clickable task lists, and drag-and-drop for `.md` files & local images.
  - **Export to Paginated PDF (`⌥⌘E`)** (matching the active Typewriter archival paper & margin rule 1:1 when in Typewriter Mode) and **Standalone HTML (`⇧⌥⌘E`)**, Find & Replace (`⌘F` / `⌥⌘F`), and live Word/Character/Reading Time statistics.

## Download

Download the latest macOS app bundle from [GitHub Releases](https://github.com/Artlands/Typeitdown/releases).

> **Note on Gatekeeper**: Since builds are ad-hoc signed, on first launch right-click `Typeitdown.app` → **Open** (or run `xattr -cr /Applications/Typeitdown.app`).

## Building & Running from Source

Requires **macOS 14+**, **Xcode / Swift 6.0+**, and **Node.js 18+**.

### Build the standalone macOS app bundle (`build/Typeitdown.app`)

```bash
./scripts/build-app.sh
open build/Typeitdown.app
```

### Development

1. Install and build the WebEditor assets:
   ```bash
   cd WebEditor
   npm install
   npm run build
   ```
2. Build or run the macOS app via SwiftPM:
   ```bash
   swift run
   ```

## Project Structure

- `WebEditor/` — TypeScript + Vite editor bundle (TipTap/ProseMirror Visual editor, CodeMirror 6 Source Mode, mechanical Typewriter stage & Web Audio synthesizer, KaTeX, Mermaid, Lowlight, themes).
- `Sources/Typeitdown/` — Native SwiftUI/AppKit macOS application, menus, sidebar, Find & Replace bar, custom `WKURLSchemeHandler`s, and PDF/HTML export.
- `scripts/` — Icon generator (`AppIcon.icns`) and `.app` bundler.

## Support

If you enjoy writing with Typeitdown, consider supporting development:

[![Buy Me a Coffee](https://img.shields.io/badge/Buy%20Me%20a%20Coffee-ko--fi.com%2Fartlands-FF5E5B?style=for-the-badge&logo=ko-fi&logoColor=white)](https://ko-fi.com/artlands)
