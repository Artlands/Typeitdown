# Welcome to Typeitdown

A clean, distraction-free **macOS Markdown editor** inspired by [Typora](https://typora.io/). Type Markdown naturally and watch it transform seamlessly into live, publication-ready formatting—or press `⌘/` anytime to switch to **Source Code Mode**.

---

## Core Editing Features

- **Live Visual Formatting**: Supports **bold**, *italic*, ~~strikethrough~~, `inline code`, and ==highlighted text==.
- **Writing Modes**: Toggle **Focus Mode** (`F8`) to dim surrounding paragraphs, or **Typewriter Mode** (`F9`) for a realistic mechanical typewriter experience.
- **Themes**: Switch effortlessly between **GitHub**, **Light**, **Dark**, and **Newsprint** from the **Themes** menu or toolbar.
- **Navigation**: Press `⇧⌘L` to toggle the **Files & Document Outline** sidebar.

### Interactive Task Lists

- [x] Seamless live-preview Markdown editing
- [x] CodeMirror Source Code Mode (`⌘/`)
- [x] Syntax-highlighted code blocks & Mermaid diagrams
- [x] KaTeX inline and block LaTeX math
- [ ] Open your own folder (`⇧⌘O`) and start writing!

---

## Interactive Tables

Click any cell below to edit, press `Tab` to move across cells, or use the floating toolbar to add/remove rows, columns, and column alignment:

| Feature | Shortcut | Description |
| :--- | :---: | ---: |
| Source Code Mode | `⌘/` | Switch between Visual and raw Markdown |
| Toggle Sidebar | `⇧⌘L` | Show or hide Files & Outline |
| Find & Replace | `⌘F` / `⌥⌘F` | Search with case & regex options |
| Focus Mode | `F8` | Highlight only the current paragraph |
| Export PDF / HTML | `⌥⌘E` | Generate clean standalone documents |

---

## Syntax-Highlighted Code Blocks

```swift
import SwiftUI

struct DocumentSummary: Sendable {
    let title: String
    let words: Int

    var readingTime: String {
        let minutes = max(1, Int(ceil(Double(words) / 220.0)))
        return "\(minutes) min read"
    }
}
```

---

## LaTeX Mathematics

Inline math renders seamlessly in flow, such as Euler's identity $e^{i\pi} + 1 = 0$ or the quadratic formula $x = \frac{-b \pm \sqrt{b^2 - 4ac}}{2a}$. Click any formula to edit its LaTeX source live:

$$
\int_{-\infty}^{\infty} e^{-x^2}\,dx = \sqrt{\pi}
$$

---

## Mermaid Diagrams

Double-click the diagram (or click **Edit Source**) to modify the Mermaid definition live:

```mermaid
flowchart LR
    A[Write Markdown] --> B{Choose View}
    B -->|Visual| C[Live Rich Preview]
    B -->|Source ⌘/| D[CodeMirror Editor]
    C --> E[Export PDF & HTML]
    D --> E
```

> "Simplicity is about subtracting the obvious and adding the meaningful." — John Maeda
