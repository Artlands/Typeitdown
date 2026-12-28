<p align="center">
  <img src="docs/images/typeitdown.png" width="96" alt="Typeitdown icon">
</p>
<h1 align="center">Typeitdown</h1>
<p align="center">Write Markdown offline on your Mac, with an optional mechanical typewriter.</p>
<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-35383d?logo=apple&amp;logoColor=white" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/Swift-6.0%2B-e85535?logo=swift&amp;logoColor=white" alt="Swift 6.0 or later">
  <a href="https://github.com/Artlands/Typeitdown/releases/latest"><img src="https://img.shields.io/github/v/release/Artlands/Typeitdown?color=35383d&amp;logo=github&amp;logoColor=white" alt="Latest release"></a>
  <a href="https://github.com/Artlands/Typeitdown/releases"><img src="https://img.shields.io/github/downloads/Artlands/Typeitdown/total?label=asset%20downloads&amp;color=087C60" alt="Total GitHub release asset downloads" title="Downloads of all release files, including checksums"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-087C60" alt="MIT License"></a>
</p>
<p align="center">
  <a href="https://github.com/sponsors/Artlands"><img src="https://img.shields.io/badge/Sponsor-Artlands-bf3978?logo=githubsponsors&amp;logoColor=white" alt="Sponsor Artlands"></a>
  <a href="https://paypal.me/lijie0416"><img src="https://img.shields.io/badge/PayPal-paypal.me%2Flijie0416-00457C?logo=paypal&amp;logoColor=white" alt="Donate via PayPal"></a>
</p>

<p align="center">
  <img src="docs/images/typewriter-demo.gif" width="820" alt="Typeitdown in Typewriter Mode. Each keystroke swings a typebar against the ribbon, and the carriage returns at the end of the line.">
</p>

Typeitdown is a free, open-source Markdown editor inspired by
[Typora](https://typora.io/). Type `# ` to start a heading or `**bold**` to
format a word. Press **⌘/** to see the Markdown source and press it again
to return to the same spot in the formatted document.

Press **F9** to write on a mechanical typewriter. Change the ink mid-sentence,
turn the platen knobs to scroll the paper, or pull the carriage return lever.

## Get started

Typeitdown runs on Apple silicon Macs with **macOS 14 Sonoma or later**.

1. [Download Typeitdown v1.0.2](https://github.com/Artlands/Typeitdown/releases/download/v1.0.2/Typeitdown-1.0.2-macOS-arm64.zip)
   and unzip it. The app is signed with Developer ID and notarized by Apple.
2. Move **Typeitdown.app** to Applications and open it.
3. Press **⌘N** to start a document or **⇧⌘O** to open a folder of Markdown files.

<details>
<summary>Install with Homebrew</summary>

```sh
brew tap artlands/typeitdown https://github.com/Artlands/Typeitdown
brew install --cask typeitdown
```

To install a newer version, run `brew upgrade --cask typeitdown`.

</details>

## Using Typeitdown

### Editing and export

| Action | Shortcut |
| --- | --- |
| Switch between visual editing and source code | **⌘/** |
| Show or hide the sidebar | **⇧⌘L** |
| Jump to the document outline or file tree | **⌃⌘1** or **⌃⌘2** |
| Open the Markdown cheatsheet and click an example to copy it | **⇧⌘M** |
| Dim the paragraphs around the one you’re editing | **F8** |
| Enter or leave full screen | **⌃⌘F** |
| Zoom in, zoom out, or reset to actual size | **⌘=**, **⌘−**, or **⌃⌘0** |
| Find or replace text | **⌘F** or **⌥⌘F** |
| Export a paginated PDF or standalone HTML file | **⌥⌘E** or **⇧⌥⌘E** |

Use the sidebar to filter, create, rename, or delete files and folders.
Drag Markdown files or local images into the editor. Typeitdown renders
code blocks, tables, task lists, KaTeX math, and Mermaid diagrams offline.
The status bar shows word count, character count, and estimated reading time.

Choose **GitHub**, **Light**, **Dark**, or **Newsprint** from **Themes**.
Zoom scales the page from 70% to 200% without changing line breaks.

### Typewriter models

Press **F9** to toggle Typewriter Mode. Switch models in **View → Typewriter
Model** or use the color swatches on the typewriter. Each model has its own
keys, paper, and locally synthesized sounds.

| Classic Enamel (1950s) | Valentine Red (1969) | Royal Brass (1920s) |
| :---: | :---: | :---: |
| ![Classic Enamel](docs/images/typewriter-classic.png) | ![Valentine Red](docs/images/typewriter-valentine.png) | ![Royal Brass](docs/images/typewriter-brass.png) |
| Sage enamel, cream keys, and cotton paper | Red shell, black keys, and bright white paper | Brass fittings, gold trim, and aged parchment |

Watch the ribbon spools turn as you type. Each keystroke lifts one of 33
typebars, and you can switch between black, red, and sepia ink for individual
characters. Drag or scroll either platen knob to feed the paper. The Markdown
cheatsheet becomes a note you can drag out of the way.

Export a PDF in Typewriter Mode to keep the paper and margin line.

### Updates

GitHub and Homebrew builds check [GitHub Releases](https://github.com/Artlands/Typeitdown/releases/latest)
at launch, at most once a day after a successful check. Choose **Typeitdown →
Check for Updates…** to check manually or turn off automatic checks.
Install updates from GitHub or with Homebrew.

## Support

[Get help](SUPPORT.md) · [Report a bug or suggest a feature](https://github.com/Artlands/Typeitdown/issues/new) · [Privacy policy](PRIVACY.md)

If Typeitdown helps you write, you can support development through
[GitHub Sponsors](https://github.com/sponsors/Artlands) or
[PayPal](https://paypal.me/lijie0416).

In GitHub and Homebrew builds, choose **Help → Support Typeitdown…** or
click the heart in the status bar to find both options.

## Development

<details>
<summary>Build from source with Swift 6.0 or later and Node.js 18 or later</summary>

Install Xcode and Node.js, then run these commands in Terminal.

```sh
git clone https://github.com/Artlands/Typeitdown.git
cd Typeitdown
./scripts/build-app.sh
open build/Typeitdown.app
```

To run with Swift Package Manager, build the editor assets first. From the
repository root, run

```sh
npm ci --prefix WebEditor
npm run build --prefix WebEditor
swift test
swift run
```

Rebuild the editor after changes to `WebEditor/`. The integration test
loads the bundled editor in a WKWebView and requires a macOS graphical session.

</details>

The [SwiftUI and AppKit app](Sources/Typeitdown/) handles windows, menus,
file access, and export. The [web editor](WebEditor/) uses Tiptap and
ProseMirror for visual editing, CodeMirror 6 for source code, and Web Audio
for the typewriter. The [build scripts](scripts/) generate the icon and
app bundle. The [Homebrew cask](Casks/typeitdown.rb) tracks downloadable builds.

## License

[MIT License](LICENSE) · Copyright © 2026 Artlands
