import AppKit
import SwiftUI

private struct CheatsheetItem: Identifiable, Sendable {
    let id = UUID()
    let label: String
    let syntax: String
    let copyText: String
    let shortcut: String?

    init(_ label: String, syntax: String, copyText: String? = nil, shortcut: String? = nil) {
        self.label = label
        self.syntax = syntax
        self.copyText = copyText ?? syntax
        self.shortcut = shortcut
    }
}

private struct CheatsheetSection: Identifiable, Sendable {
    let id: String
    let title: String
    let items: [CheatsheetItem]
}

private let markdownCheatsheetSections: [CheatsheetSection] = [
    CheatsheetSection(
        id: "headings",
        title: "Headings",
        items: [
            CheatsheetItem("Heading 1", syntax: "# Heading", shortcut: "⌘1"),
            CheatsheetItem("Heading 2", syntax: "## Heading", shortcut: "⌘2"),
            CheatsheetItem("Heading 3–6", syntax: "### Heading", shortcut: "⌘3–6"),
        ]
    ),
    CheatsheetSection(
        id: "inline",
        title: "Inline Formatting",
        items: [
            CheatsheetItem("Bold", syntax: "**bold**", shortcut: "⌘B"),
            CheatsheetItem("Italic", syntax: "*italic*", shortcut: "⌘I"),
            CheatsheetItem("Strikethrough", syntax: "~~strike~~", shortcut: "⌃⇧X"),
            CheatsheetItem("Highlight", syntax: "==highlight==", shortcut: "⇧⌘H"),
            CheatsheetItem("Inline Code", syntax: "`code`", shortcut: "⌃`"),
            CheatsheetItem("Underline", syntax: "<u>text</u>", shortcut: "⌘U"),
        ]
    ),
    CheatsheetSection(
        id: "lists",
        title: "Lists & Structure",
        items: [
            CheatsheetItem("Bullet List", syntax: "- item", shortcut: "⌥⌘U"),
            CheatsheetItem("Numbered List", syntax: "1. item", shortcut: "⌥⌘O"),
            CheatsheetItem("Task List", syntax: "- [ ] todo", shortcut: "⌥⌘X"),
            CheatsheetItem("Blockquote", syntax: "> quote", shortcut: "⌥⌘Q"),
            CheatsheetItem("Divider", syntax: "---"),
        ]
    ),
    CheatsheetSection(
        id: "links",
        title: "Links & Media",
        items: [
            CheatsheetItem("Link", syntax: "[text](https://…)", copyText: "[text](https://example.com)", shortcut: "⌘K"),
            CheatsheetItem("Image", syntax: "![alt](path)", shortcut: "⇧⌘I"),
        ]
    ),
    CheatsheetSection(
        id: "blocks",
        title: "Rich Blocks",
        items: [
            CheatsheetItem(
                "Code Block",
                syntax: "```lang",
                copyText: "```swift\n\n```",
                shortcut: "⌥⌘C"
            ),
            CheatsheetItem(
                "Table",
                syntax: "| A | B |",
                copyText: "| Col 1 | Col 2 |\n| --- | --- |\n| Cell | Cell |",
                shortcut: "⌥⌘T"
            ),
            CheatsheetItem("Inline Math", syntax: "$E = mc^2$"),
            CheatsheetItem(
                "Math Block",
                syntax: "$$ … $$",
                copyText: "$$\nE = mc^2\n$$",
                shortcut: "⌥⌘M"
            ),
            CheatsheetItem(
                "Mermaid",
                syntax: "```mermaid",
                copyText: "```mermaid\nflowchart LR\n    A --> B\n```",
                shortcut: "⌥⌘D"
            ),
        ]
    ),
]

struct MarkdownCheatsheetView: View {
    @Bindable var appState: AppState
    @State private var copiedItemID: UUID?
    @State private var copyResetTask: Task<Void, Never>?

    var body: some View {
        if appState.isTypewriterMode {
            typewriterPaperNoteBody
        } else {
            standardDrawerBody
        }
    }

    // MARK: - Standard Theme Drawer

    private var standardDrawerBody: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 6) {
                Image(systemName: "text.book.closed")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                Text("Markdown Cheatsheet")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer()
                Button {
                    appState.isCheatsheetVisible = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Hide Markdown Cheatsheet (⇧⌘M)")
            }
            .padding(.horizontal, 12)
            .padding(.top, appState.isFullScreen ? 14 : 9)
            .padding(.bottom, 8)

            Divider().opacity(0.55)

            // Concise Grouped Reference
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(markdownCheatsheetSections) { section in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(section.title.uppercased())
                                .font(.system(size: 10, weight: .semibold))
                                .tracking(0.5)
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 6)

                            VStack(spacing: 1) {
                                ForEach(section.items) { item in
                                    CheatsheetRow(
                                        item: item,
                                        isCopied: copiedItemID == item.id
                                    ) {
                                        copySyntax(item)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 10)
            }

            Divider().opacity(0.5)

            // Footer hint
            HStack(spacing: 4) {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 9.5))
                Text("Click any item to copy syntax")
                    .font(.system(size: 10.5))
                Spacer()
                Text("⌘/ Source")
                    .font(.system(size: 10, design: .monospaced))
            }
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
        }
        .frame(width: 262)
        .background(appState.theme.chromeBackground)
    }

    // MARK: - Typewriter Desk Stuck Paper Note (Floats Directly on Desk)

    private var typewriterPaperNoteBody: some View {
        TypewriterPaperNoteLayer(
            appState: appState,
            copiedItemID: copiedItemID,
            onCopy: copySyntax
        )
    }

    private func copySyntax(_ item: CheatsheetItem) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(item.copyText, forType: .string)

        copiedItemID = item.id
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled && copiedItemID == item.id {
                copiedItemID = nil
            }
        }
        appState.showToast("Copied \(item.label) syntax")
    }
}

// MARK: - Typewriter Paper Note Subviews

private struct NoteContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct TypewriterPaperNoteLayer: View {
    @Bindable var appState: AppState
    let copiedItemID: UUID?
    let onCopy: (CheatsheetItem) -> Void

    @State private var liveDrag: CGSize = .zero
    @State private var isDragging: Bool = false

    private let noteWidth: CGFloat = 248
    private let edgeMargin: CGFloat = 20

    var body: some View {
        GeometryReader { geo in
            if geo.size.width > 1 && geo.size.height > 1 {
                let topMargin: CGFloat = appState.isFullScreen ? 28 : 16
                let baseX: CGFloat = appState.cheatsheetSide == .right
                    ? max(edgeMargin, geo.size.width - edgeMargin - noteWidth)
                    : edgeMargin
                let maxX = max(12, geo.size.width - noteWidth - 12)
                let maxY = max(8, geo.size.height - 140)
                let clampedX = min(max(12, baseX + appState.cheatsheetNoteOffset.width + liveDrag.width), maxX)
                let clampedY = min(max(8, topMargin + appState.cheatsheetNoteOffset.height + liveDrag.height), maxY)
                let maxNoteHeight = max(180, geo.size.height - clampedY - 18)
                let tiltAngle: Double = appState.cheatsheetSide == .left ? -0.85 : 0.85

                ZStack(alignment: .topLeading) {
                    Color.clear
                        .allowsHitTesting(false)

                    ZStack(alignment: .top) {
                        TypewriterPaperCard(
                            side: appState.cheatsheetSide,
                            isDragging: isDragging,
                            maxCardHeight: maxNoteHeight - 10,
                            copiedItemID: copiedItemID,
                            onCopy: onCopy,
                            onSwapSide: {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                                    appState.toggleCheatsheetSide()
                                }
                            },
                            onClose: {
                                appState.isCheatsheetVisible = false
                            }
                        )
                        .padding(.top, 10)

                        // Translucent masking tape strip — double-click to snap back to default position
                        MaskingTapeStrip()
                            .rotationEffect(.degrees(appState.cheatsheetSide == .left ? 2.2 : -2.2))
                            .onTapGesture(count: 2) {
                                withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                                    appState.resetCheatsheetNoteOffset()
                                }
                            }
                    }
                    .frame(width: noteWidth)
                    .scaleEffect(isDragging ? 1.02 : 1.0)
                    .rotationEffect(.degrees(isDragging ? tiltAngle * 1.4 : tiltAngle))
                    .offset(x: clampedX, y: clampedY)
                    .gesture(
                        DragGesture(minimumDistance: 5, coordinateSpace: .named("tw-desk"))
                            .onChanged { value in
                                if !isDragging {
                                    withAnimation(.easeOut(duration: 0.12)) {
                                        isDragging = true
                                    }
                                }
                                liveDrag = value.translation
                            }
                            .onEnded { value in
                                let finalX = min(max(12, baseX + appState.cheatsheetNoteOffset.width + value.translation.width), maxX)
                                let finalY = min(max(8, topMargin + appState.cheatsheetNoteOffset.height + value.translation.height), maxY)
                                let newSide: CheatsheetSide = (finalX + noteWidth * 0.5 < geo.size.width * 0.5) ? .left : .right
                                let newBaseX: CGFloat = newSide == .right
                                    ? max(edgeMargin, geo.size.width - edgeMargin - noteWidth)
                                    : edgeMargin

                                appState.cheatsheetSide = newSide
                                appState.cheatsheetNoteOffset = CGSize(
                                    width: finalX - newBaseX,
                                    height: finalY - topMargin
                                )
                                liveDrag = .zero
                                withAnimation(.spring(response: 0.22, dampingFraction: 0.84)) {
                                    isDragging = false
                                }
                            }
                    )
                }
            }
        }
        .coordinateSpace(name: "tw-desk")
    }
}

private struct TypewriterPaperCard: View {
    let side: CheatsheetSide
    let isDragging: Bool
    let maxCardHeight: CGFloat
    let copiedItemID: UUID?
    let onCopy: (CheatsheetItem) -> Void
    let onSwapSide: () -> Void
    let onClose: () -> Void

    @State private var swapHovered: Bool = false
    @State private var closeHovered: Bool = false
    @State private var contentHeight: CGFloat = 540

    private let inkColor = Color(red: 0.135, green: 0.118, blue: 0.098)
    private let sepiaMuted = Color(red: 0.43, green: 0.38, blue: 0.31)
    private let ribbonRed = Color(red: 0.64, green: 0.16, blue: 0.13)

    var body: some View {
        VStack(spacing: 0) {
            // Note Header (stamped typewriter style)
            HStack(alignment: .center, spacing: 4) {
                Text("MARKDOWN NOTE")
                    .font(.custom("AmericanTypewriter-Bold", size: 11.5))
                    .tracking(0.7)
                    .foregroundStyle(inkColor)

                Spacer()

                Button(action: onSwapSide) {
                    Image(systemName: side == .right ? "arrow.left.to.line" : "arrow.right.to.line")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(swapHovered ? inkColor : sepiaMuted)
                        .padding(4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { swapHovered = $0 }
                .help(side == .right ? "Move Note to Left Side" : "Move Note to Right Side")

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(closeHovered ? ribbonRed : sepiaMuted)
                        .padding(4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { closeHovered = $0 }
                .help("Remove Note (⇧⌘M)")
            }
            .padding(.leading, 24)
            .padding(.trailing, 8)
            .padding(.top, 16)
            .padding(.bottom, 7)

            // Classic vintage double-rule header underline
            VStack(spacing: 1.5) {
                Rectangle()
                    .fill(Color(red: 0.31, green: 0.26, blue: 0.20).opacity(0.36))
                    .frame(height: 1)
                Rectangle()
                    .fill(Color(red: 0.31, green: 0.26, blue: 0.20).opacity(0.22))
                    .frame(height: 0.5)
            }
            .padding(.leading, 22)
            .padding(.trailing, 10)

            // Note Content — hugs measured intrinsic height without view-swapping, scrolls if window is short
            let maxListHeight = max(100, maxCardHeight - 74)
            ScrollView {
                noteSectionsList
                    .background(
                        GeometryReader { inner in
                            Color.clear
                                .preference(key: NoteContentHeightKey.self, value: inner.size.height)
                        }
                    )
            }
            .scrollIndicators(.hidden)
            .scrollDisabled(contentHeight <= maxListHeight)
            .frame(height: min(contentHeight, maxListHeight))
            .onPreferenceChange(NoteContentHeightKey.self) { measured in
                if measured > 10 && abs(measured - contentHeight) > 0.5 {
                    contentHeight = measured
                }
            }

            // Dashed footer divider
            Rectangle()
                .fill(Color.clear)
                .frame(height: 1)
                .overlay(
                    Rectangle()
                        .stroke(
                            Color(red: 0.38, green: 0.31, blue: 0.23).opacity(0.24),
                            style: StrokeStyle(lineWidth: 0.75, dash: [3, 2.5])
                        )
                )
                .padding(.leading, 22)
                .padding(.trailing, 10)

            // Footer stamp
            HStack(spacing: 4) {
                Text("CLICK TO COPY")
                Spacer()
                Text("DRAG TO MOVE")
            }
            .font(.custom("AmericanTypewriter", size: 8.8))
            .tracking(0.4)
            .foregroundStyle(sepiaMuted.opacity(0.85))
            .padding(.leading, 24)
            .padding(.trailing, 12)
            .padding(.vertical, 8)
        }
        .background(
            ZStack {
                // Warm archival sticky-note cream stock
                LinearGradient(
                    colors: [
                        Color(red: 0.985, green: 0.955, blue: 0.845),
                        Color(red: 0.968, green: 0.925, blue: 0.785),
                        Color(red: 0.945, green: 0.892, blue: 0.725),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                // Ruled notebook lines + red vertical margin rule + subtle paper grain
                Canvas { context, size in
                    // Horizontal faint ruling lines
                    let lineSpacing: CGFloat = 22
                    var y: CGFloat = 44
                    while y < size.height - 26 {
                        var path = Path()
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: size.width, y: y))
                        context.stroke(
                            path,
                            with: .color(Color(red: 0.42, green: 0.34, blue: 0.22).opacity(0.085)),
                            lineWidth: 0.75
                        )
                        y += lineSpacing
                    }

                    // Classic red vertical margin rule
                    var marginPath = Path()
                    marginPath.move(to: CGPoint(x: 16.5, y: 0))
                    marginPath.addLine(to: CGPoint(x: 16.5, y: size.height))
                    context.stroke(
                        marginPath,
                        with: .color(Color(red: 0.74, green: 0.25, blue: 0.22).opacity(0.28)),
                        lineWidth: 0.9
                    )
                }
                .allowsHitTesting(false)

                // Soft warm edge vignette + subtle bottom-right lifted corner sheen
                LinearGradient(
                    colors: [
                        Color.clear,
                        Color(red: 0.48, green: 0.38, blue: 0.22).opacity(0.08),
                    ],
                    startPoint: UnitPoint(x: 0.68, y: 0.78),
                    endPoint: .bottomTrailing
                )
                .allowsHitTesting(false)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 2.5))
        .overlay(
            RoundedRectangle(cornerRadius: 2.5)
                .strokeBorder(Color(red: 0.76, green: 0.69, blue: 0.52).opacity(0.65), lineWidth: 0.8)
        )
        .compositingGroup()
        // Multi-layered realistic desk shadow (lifts further when dragging)
        .shadow(color: .black.opacity(isDragging ? 0.62 : 0.52), radius: isDragging ? 24 : 16, x: isDragging ? 4 : 2, y: isDragging ? 18 : 10)
        .shadow(color: .black.opacity(isDragging ? 0.34 : 0.28), radius: isDragging ? 5 : 2.5, x: 0, y: isDragging ? 3 : 1.5)
        .environment(\.colorScheme, .light)
    }

    private var noteSectionsList: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(markdownCheatsheetSections) { section in
                VStack(alignment: .leading, spacing: 2) {
                    Text(section.title.uppercased())
                        .font(.custom("AmericanTypewriter-Bold", size: 9))
                        .tracking(0.7)
                        .foregroundStyle(ribbonRed)
                        .padding(.leading, 4)

                    VStack(spacing: 0.5) {
                        ForEach(section.items) { item in
                            PaperNoteRow(
                                item: item,
                                isCopied: copiedItemID == item.id,
                                inkColor: inkColor,
                                sepiaMuted: sepiaMuted,
                                ribbonRed: ribbonRed
                            ) {
                                onCopy(item)
                            }
                        }
                    }
                }
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 8)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }
}

private struct MaskingTapeStrip: View {
    var body: some View {
        ZStack {
            // Translucent warm archival masking tape
            RoundedRectangle(cornerRadius: 1)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.93, green: 0.89, blue: 0.74).opacity(0.68),
                            Color(red: 0.86, green: 0.80, blue: 0.63).opacity(0.56),
                            Color(red: 0.91, green: 0.86, blue: 0.70).opacity(0.64),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .overlay(
                    // Subtle matte paper-tape horizontal fiber highlight
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.26),
                            Color.clear,
                            Color(red: 0.42, green: 0.35, blue: 0.22).opacity(0.14),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 1)
                        .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5)
                )
        }
        .frame(width: 74, height: 21)
        .shadow(color: .black.opacity(0.22), radius: 2, x: 0, y: 1.5)
        .contentShape(Rectangle())
        .help("Drag note to reposition · Double-click tape to reset")
    }
}

private struct PaperNoteRow: View {
    let item: CheatsheetItem
    let isCopied: Bool
    let inkColor: Color
    let sepiaMuted: Color
    let ribbonRed: Color
    let onCopy: () -> Void

    @State private var isHovering: Bool = false

    var body: some View {
        Button(action: onCopy) {
            HStack(spacing: 5) {
                Text(item.label)
                    .font(.custom("AmericanTypewriter", size: 11))
                    .foregroundStyle(inkColor.opacity(0.92))
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text(item.syntax)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(isCopied ? ribbonRed : inkColor)
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 1.5)
                    .background(
                        RoundedRectangle(cornerRadius: 2.5)
                            .fill(
                                isCopied
                                    ? ribbonRed.opacity(0.13)
                                    : Color(red: 0.34, green: 0.26, blue: 0.15).opacity(0.09)
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 2.5)
                            .strokeBorder(
                                isCopied
                                    ? ribbonRed.opacity(0.35)
                                    : Color(red: 0.34, green: 0.26, blue: 0.15).opacity(0.15),
                                lineWidth: 0.5
                            )
                    )
                    .lineLimit(1)

                if let shortcut = item.shortcut {
                    Text(shortcut)
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(sepiaMuted.opacity(0.88))
                        .frame(minWidth: 26, alignment: .trailing)
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 2.5)
            .background(
                RoundedRectangle(cornerRadius: 3)
                    .fill(isHovering ? Color(red: 0.76, green: 0.54, blue: 0.18).opacity(0.15) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 3))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
        .help("Click to copy \(item.copyText)")
    }
}

// MARK: - Standard Drawer Row

private struct CheatsheetRow: View {
    let item: CheatsheetItem
    let isCopied: Bool
    let onCopy: () -> Void

    @State private var isHovering: Bool = false

    var body: some View {
        Button(action: onCopy) {
            HStack(spacing: 6) {
                Text(item.label)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.primary.opacity(0.86))
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text(item.syntax)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(isCopied ? Color.accentColor : Color.primary.opacity(0.78))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(isCopied ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.06))
                    )
                    .lineLimit(1)

                if let shortcut = item.shortcut {
                    Text(shortcut)
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .frame(minWidth: 28, alignment: .trailing)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(isHovering ? Color.primary.opacity(0.06) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
        .help("Click to copy \(item.copyText)")
    }
}
