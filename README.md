# Typeitdown

[![Sponsor on GitHub](https://img.shields.io/badge/Sponsor%20on%20GitHub-Artlands-EA4AAA?logo=githubsponsors&logoColor=white)](https://github.com/sponsors/Artlands)
[![Donate via PayPal](https://img.shields.io/badge/PayPal-paypal.me%2Flijie0416-00457C?logo=paypal&logoColor=white)](https://paypal.me/lijie0416)
[![macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple&logoColor=white)](https://github.com/Artlands/Typeitdown/releases)

A native macOS Markdown editor inspired by [Typora](https://typora.io/), combining a lightweight **SwiftUI / AppKit** macOS shell with an offline **Visual & Source Code** Markdown editor and an authentic mechanical **Typewriter Mode**.

<p align="center">
  <img src="docs/images/typewriter-demo.gif" alt="Typeitdown Mechanical Typewriter Mode Demo — live keystrokes, per-key steel typebars, red ribbon ink, carriage return, and platen knob scrolling" width="820" />
</p>

## Typewriter Models

Switch instantly between three handcrafted vintage mechanical typewriters (`View → Typewriter Model` or the chassis swatch selector), each with its own hardware finish, keycap geometry, desk & archival paper stock, and synthesized mechanical acoustics:

| Classic Enamel (1950s) | Valentine Red (1969) | Royal Brass (1920s) |
| :---: | :---: | :---: |
| ![Classic Enamel (1950s)](docs/images/typewriter-classic.png) | ![Valentine Red (1969)](docs/images/typewriter-valentine.png) | ![Royal Brass (1920s)](docs/images/typewriter-brass.png) |
| *Hammered sage-charcoal enamel, chrome bezels, cream glass-topped round keys & archival warm cotton stock* | *Glossy vermilion ABS shell, pop-orange ribbon spools, concave matte-black squircle keys & crisp studio paper* | *Piano-black japanned cast iron, gold pinstripes, antique brass hardware, gilded black glass keys & aged parchment* |

## Features

- **Seamless Visual Editing + Source Code Mode (`⌘/`)**
  - Type Markdown naturally (`# `, `**bold**`, `- [ ] `, ```` ```swift ````, `$$`, `$E=mc^2$`) and see instant rich formatting.
  - Switch seamlessly to a syntax-highlighted **CodeMirror 6** Source Code editor with `⌘/`, preserving exact caret position in both directions.
- **Mechanical Typewriter Mode (`F9`)**
  - Three vintage mechanical typewriters—**Classic Enamel (1950s)**, **Valentine Red (1969)**, and **Royal Brass (1920s)**—each with distinct offline synthesized mechanical audio.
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

### Homebrew (macOS 14+ Apple Silicon)

```bash
brew tap artlands/typeitdown https://github.com/Artlands/Typeitdown
brew install --cask typeitdown
```

To upgrade later:

```bash
brew upgrade --cask typeitdown
```

### Update notifications for GitHub and Homebrew builds

Use **Typeitdown → Check for Updates…** to check GitHub Releases. Automatic checks run at launch at most once per day after a successful check. You can turn them off in the update window. Install releases manually from GitHub or use Homebrew. The app does not replace its own bundle.

### Direct Download

Download the latest macOS app bundle from [GitHub Releases](https://github.com/Artlands/Typeitdown/releases).

Starting with v1.0.2, the ZIP contains a Developer ID–signed app notarized by Apple. Unzip it and drag Typeitdown to Applications.

[Help and support](SUPPORT.md) · [Privacy policy](PRIVACY.md)

> Typeitdown is completely free and open source. Enjoying it? [**Sponsor on GitHub ♡**](https://github.com/sponsors/Artlands) or [**Donate via PayPal**](https://paypal.me/lijie0416).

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

### Regression tests

From the repository root, rebuild the editor before running the macOS tests. The integration test loads the bundled editor in a real WKWebView and needs a macOS graphical session.

```bash
npm ci --prefix WebEditor
npm run build --prefix WebEditor
swift test
```

## Project Structure

- `WebEditor/` — TypeScript + Vite editor bundle (TipTap/ProseMirror Visual editor, CodeMirror 6 Source Mode, mechanical Typewriter stage & Web Audio synthesizer, KaTeX, Mermaid, Lowlight, themes).
- `Sources/Typeitdown/` — Native SwiftUI/AppKit macOS application, menus, sidebar, Find & Replace bar, custom `WKURLSchemeHandler`s, and PDF/HTML export.
- `scripts/` — Icon generator (`AppIcon.icns`) and `.app` bundler.
- `Casks/` — Homebrew Cask formula (`typeitdown.rb`).
- `docs/images/` — README showcase figures and animated typewriter demo.

## Support

Typeitdown is free and open source. If it makes your writing more enjoyable, consider sponsoring development:

[![Sponsor on GitHub](https://img.shields.io/badge/Sponsor%20on%20GitHub-Artlands-EA4AAA?style=for-the-badge&logo=githubsponsors&logoColor=white)](https://github.com/sponsors/Artlands)
[![Donate via PayPal](https://img.shields.io/badge/Donate%20via%20PayPal-paypal.me%2Flijie0416-00457C?style=for-the-badge&logo=paypal&logoColor=white)](https://paypal.me/lijie0416)

You can also click the **♡ Sponsor** button at the top of this repository, or open **Help → Support Typeitdown…** (or the ♡ icon in the status bar) in the GitHub and Homebrew builds.
