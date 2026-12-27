import SwiftUI

struct MainWindowView: View {
    @Bindable var appState: AppState
    @State private var showStatsPopover: Bool = false
    @State private var hoverTopEdge: Bool = false
    @State private var hoverTopBar: Bool = false
    @State private var hoverBottomEdge: Bool = false
    @State private var hoverBottomBar: Bool = false
    @State private var topBarRevealed: Bool = false
    @State private var bottomBarRevealed: Bool = false
    @State private var topHideTask: Task<Void, Never>?
    @State private var bottomHideTask: Task<Void, Never>?

    private var isTopBarRevealedInFullScreen: Bool {
        topBarRevealed
    }

    private var isBottomBarRevealedInFullScreen: Bool {
        bottomBarRevealed || showStatsPopover
    }

    private func updateTopReveal() {
        let shouldShow = hoverTopEdge || hoverTopBar
        topHideTask?.cancel()
        if shouldShow {
            withAnimation(.easeInOut(duration: 0.18)) {
                topBarRevealed = true
            }
        } else {
            topHideTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(240))
                if !Task.isCancelled && !hoverTopEdge && !hoverTopBar {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        topBarRevealed = false
                    }
                }
            }
        }
    }

    private func updateBottomReveal() {
        let shouldShow = hoverBottomEdge || hoverBottomBar || showStatsPopover
        bottomHideTask?.cancel()
        if shouldShow {
            withAnimation(.easeInOut(duration: 0.18)) {
                bottomBarRevealed = true
            }
        } else {
            bottomHideTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(240))
                if !Task.isCancelled && !hoverBottomEdge && !hoverBottomBar && !showStatsPopover {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        bottomBarRevealed = false
                    }
                }
            }
        }
    }

    var body: some View {
        HSplitView {
            if appState.isSidebarVisible && !appState.isFullScreen {
                SidebarView(appState: appState)
                    .transition(.move(edge: .leading))
            }

            // Main Editor Column
            VStack(spacing: 0) {
                // Docked Top Header Bar (windowed mode only; auto-hides in Full Screen)
                if !appState.isFullScreen {
                    TopTitleBar(appState: appState, isFloating: false)
                }

                // Editor Canvas + Optional Markdown Cheatsheet Drawer
                HStack(spacing: 0) {
                    // Editor Canvas + Floating Overlays
                    ZStack {
                        EditorWebView(controller: appState.bridge)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(
                                appState.isTypewriterMode
                                    ? Color(red: 0.09, green: 0.082, blue: 0.071)
                                    : appState.theme.pageBackground
                            )

                        // Typewriter Stuck Paper Note (sibling in ZStack — never overlays NSViewRepresentable directly)
                        if appState.isCheatsheetVisible && appState.isTypewriterMode {
                            MarkdownCheatsheetView(appState: appState)
                                .zIndex(10)
                        }

                        // Floating Find & Replace Bar
                        if appState.isFindBarVisible {
                            VStack {
                                HStack {
                                    Spacer()
                                    FindReplaceBar(appState: appState)
                                        .padding(.top, appState.isFullScreen && isTopBarRevealedInFullScreen ? 56 : 14)
                                        .padding(.trailing, (appState.isTypewriterMode && appState.isCheatsheetVisible && appState.cheatsheetSide == .right) ? 292 : 18)
                                }
                                Spacer()
                            }
                            .zIndex(20)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }

                        // Toast Notification
                        if let toast = appState.toastMessage {
                            VStack {
                                Spacer()
                                HStack {
                                    Spacer()
                                    Text(toast)
                                        .font(.system(size: 12, weight: .medium))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(.ultraThinMaterial, in: Capsule())
                                        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
                                        .shadow(color: .black.opacity(0.14), radius: 6, y: 2)
                                        .padding(.bottom, appState.isFullScreen ? 20 : 14)
                                        .padding(.trailing, (appState.isTypewriterMode && appState.isCheatsheetVisible && appState.cheatsheetSide == .right) ? 292 : 16)
                                }
                            }
                            .zIndex(30)
                            .allowsHitTesting(false)
                            .transition(.opacity)
                        }

                        // Full Screen Edge-Hover Auto-Revealing Chrome
                        if appState.isFullScreen {
                            VStack(spacing: 0) {
                                // Top Edge Hot-Zone & Floating Titlebar
                                ZStack(alignment: .top) {
                                    Color.clear
                                        .frame(height: 18)
                                        .frame(maxWidth: .infinity)
                                        .contentShape(Rectangle())
                                        .onHover { inside in
                                            hoverTopEdge = inside
                                            updateTopReveal()
                                        }

                                    if isTopBarRevealedInFullScreen {
                                        TopTitleBar(appState: appState, isFloating: true)
                                            .padding(.top, 8)
                                            .padding(.horizontal, 16)
                                            .onHover { inside in
                                                hoverTopBar = inside
                                                updateTopReveal()
                                            }
                                            .transition(.move(edge: .top).combined(with: .opacity))
                                    }
                                }

                                Spacer(minLength: 0)

                                // Bottom Edge Hot-Zone & Floating Status Bar
                                ZStack(alignment: .bottom) {
                                    Color.clear
                                        .frame(height: 10)
                                        .frame(maxWidth: .infinity)
                                        .contentShape(Rectangle())
                                        .onHover { inside in
                                            hoverBottomEdge = inside
                                            updateBottomReveal()
                                        }

                                    if isBottomBarRevealedInFullScreen {
                                        BottomStatusBar(
                                            appState: appState,
                                            showStatsPopover: $showStatsPopover,
                                            isFloating: true
                                        )
                                        .padding(.bottom, 10)
                                        .padding(.horizontal, 16)
                                        .onHover { inside in
                                            hoverBottomBar = inside
                                            updateBottomReveal()
                                        }
                                        .transition(.move(edge: .bottom).combined(with: .opacity))
                                    }
                                }
                            }
                            .zIndex(40)
                        }
                    }

                    if appState.isCheatsheetVisible && !appState.isTypewriterMode {
                        Divider().opacity(0.45)
                        MarkdownCheatsheetView(appState: appState)
                    }
                }

                if !appState.isFullScreen {
                    Divider().opacity(0.45)

                    // Docked Bottom Status Bar (windowed mode only; auto-hides in Full Screen)
                    BottomStatusBar(
                        appState: appState,
                        showStatsPopover: $showStatsPopover,
                        isFloating: false
                    )
                }
            }
            .frame(minWidth: 480)
            .background(appState.theme.pageBackground)
        }
        .ignoresSafeArea(.all, edges: appState.isFullScreen ? .all : [])
        .onChange(of: appState.isFullScreen) { _, full in
            topHideTask?.cancel()
            bottomHideTask?.cancel()
            hoverTopEdge = false
            hoverTopBar = false
            hoverBottomEdge = false
            hoverBottomBar = false
            topBarRevealed = false
            bottomBarRevealed = false
            if full {
                appState.showToast("Full Screen · Hover top or bottom edge for controls · ⌃⌘F to exit")
            }
        }
        .onChange(of: showStatsPopover) { _, _ in
            if appState.isFullScreen {
                updateBottomReveal()
            }
        }
        .preferredColorScheme(appState.theme.preferredColorScheme)
        .background(
            WindowAppearanceConfigurator(
                theme: appState.theme,
                isTypewriterMode: appState.isTypewriterMode,
                title: appState.documentTitle,
                isDirty: appState.isDirty,
                onFullScreenChange: { full in
                    appState.handleFullScreenChanged(full)
                },
                onDisplayScaleChange: {
                    appState.bridge.handleDisplayScaleChange()
                }
            )
        )
        .frame(minWidth: 740, minHeight: 500)
        #if !APP_STORE
        .sheet(isPresented: $appState.isSupportSheetPresented) {
            SupportView()
        }
        .sheet(isPresented: $appState.isUpdateSheetPresented) {
            UpdateView(appState: appState)
        }
        #endif
    }
}

private struct WindowAppearanceConfigurator: NSViewRepresentable {
    let theme: EditorTheme
    let isTypewriterMode: Bool
    let title: String
    let isDirty: Bool
    let onFullScreenChange: (Bool) -> Void
    let onDisplayScaleChange: () -> Void

    @MainActor
    final class Coordinator: NSObject {
        weak var observedWindow: NSWindow?
        var onFullScreenChange: ((Bool) -> Void)?
        var onDisplayScaleChange: (() -> Void)?

        func observe(window: NSWindow) {
            guard observedWindow !== window else { return }
            clear()
            observedWindow = window
            let nc = NotificationCenter.default
            nc.addObserver(self, selector: #selector(handleEnterFullScreen), name: NSWindow.willEnterFullScreenNotification, object: window)
            nc.addObserver(self, selector: #selector(handleEnterFullScreen), name: NSWindow.didEnterFullScreenNotification, object: window)
            nc.addObserver(self, selector: #selector(handleExitFullScreen), name: NSWindow.willExitFullScreenNotification, object: window)
            nc.addObserver(self, selector: #selector(handleExitFullScreen), name: NSWindow.didExitFullScreenNotification, object: window)
            nc.addObserver(self, selector: #selector(handleDisplayScaleChanged), name: NSWindow.didChangeBackingPropertiesNotification, object: window)
            nc.addObserver(self, selector: #selector(handleDisplayScaleChanged), name: NSWindow.didChangeScreenNotification, object: window)
            onFullScreenChange?(window.styleMask.contains(.fullScreen))
        }

        @objc private func handleEnterFullScreen(_ note: Notification) {
            onFullScreenChange?(true)
        }

        @objc private func handleExitFullScreen(_ note: Notification) {
            onFullScreenChange?(false)
        }

        @objc private func handleDisplayScaleChanged(_ note: Notification) {
            onDisplayScaleChange?()
        }

        func clear() {
            NotificationCenter.default.removeObserver(self)
            observedWindow = nil
        }

        deinit {
            NotificationCenter.default.removeObserver(self)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.onFullScreenChange = onFullScreenChange
        context.coordinator.onDisplayScaleChange = onDisplayScaleChange
        DispatchQueue.main.async {
            if let win = view.window {
                apply(to: win)
                context.coordinator.observe(window: win)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.onFullScreenChange = onFullScreenChange
        context.coordinator.onDisplayScaleChange = onDisplayScaleChange
        DispatchQueue.main.async {
            if let win = nsView.window {
                apply(to: win)
                context.coordinator.observe(window: win)
            }
        }
    }

    private func apply(to window: NSWindow) {
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.backgroundColor = isTypewriterMode
            ? NSColor(red: 0.09, green: 0.082, blue: 0.071, alpha: 1.0)
            : theme.nsBackgroundColor
        window.isDocumentEdited = isDirty
        window.title = title
    }
}

private struct TopTitleBar: View {
    @Bindable var appState: AppState
    var isFloating: Bool = false

    var body: some View {
        HStack(spacing: 10) {
            if !appState.isFullScreen {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        appState.isSidebarVisible.toggle()
                    }
                } label: {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Toggle Sidebar (⇧⌘L)")
            }

            Spacer()

            // Document Title + Unsaved Indicator
            HStack(spacing: 6) {
                Text(appState.documentTitle)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.88))
                    .lineLimit(1)
                if appState.isDirty {
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 6.5, height: 6.5)
                        .help("Unsaved changes")
                }
            }

            Spacer()

            // Quick Actions (Find, Cheatsheet, Theme, Export, Full Screen)
            HStack(spacing: 10) {
                Button {
                    appState.openFind(showReplace: false)
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Find (⌘F)")

                Button {
                    appState.isCheatsheetVisible.toggle()
                } label: {
                    Image(systemName: appState.isCheatsheetVisible ? "text.book.closed.fill" : "text.book.closed")
                        .font(.system(size: 12.5))
                        .foregroundStyle(appState.isCheatsheetVisible ? Color.accentColor : Color.secondary)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 4)
                                .fill(appState.isCheatsheetVisible ? Color.accentColor.opacity(0.15) : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(appState.isCheatsheetVisible ? "Hide Markdown Cheatsheet (⇧⌘M)" : "Show Markdown Cheatsheet (⇧⌘M)")

                Menu {
                    ForEach(EditorTheme.allCases) { theme in
                        Button {
                            appState.theme = theme
                        } label: {
                            if appState.theme == theme {
                                Label(theme.displayName, systemImage: "checkmark")
                            } else {
                                Text(theme.displayName)
                            }
                        }
                    }
                } label: {
                    Image(systemName: "paintpalette")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 22)
                .help("Switch Theme")

                Menu {
                    Button("Export as PDF…") {
                        appState.exportPDF()
                    }
                    Button("Export as HTML…") {
                        appState.exportHTML()
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 22)
                .help("Export Document")

                Button {
                    appState.toggleFullScreen()
                } label: {
                    Image(systemName: appState.isFullScreen
                          ? "arrow.down.right.and.arrow.up.left"
                          : "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 12))
                        .foregroundStyle(appState.isFullScreen ? Color.accentColor : Color.secondary)
                        .padding(3)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(appState.isFullScreen ? "Exit Full Screen (⌃⌘F)" : "Enter Full Screen (⌃⌘F)")
            }
        }
        .padding(.leading, (appState.isSidebarVisible || appState.isFullScreen) ? 14 : 78)
        .padding(.trailing, 14)
        .frame(height: 36)
        .background {
            if isFloating {
                RoundedRectangle(cornerRadius: 10)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.16), radius: 12, y: 4)
            } else {
                appState.theme.pageBackground
            }
        }
    }
}

private struct BottomStatusBar: View {
    @Bindable var appState: AppState
    @Binding var showStatsPopover: Bool
    var isFloating: Bool = false

    var body: some View {
        HStack(spacing: 12) {
            // Outline Quick Toggle (hidden in full-screen distraction-free workspace)
            if !appState.isFullScreen {
                StatusIconButton(
                    icon: "sidebar.squares.left",
                    isActive: appState.isSidebarVisible,
                    help: "Toggle Sidebar (⇧⌘L)"
                ) {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        appState.isSidebarVisible.toggle()
                    }
                }
            }

            // Visual / Source Mode Segmented Switcher (⌘/)
            HStack(spacing: 2) {
                Button {
                    appState.isSourceMode = false
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "doc.richtext")
                            .font(.system(size: 10))
                        Text("Visual")
                            .font(.system(size: 11, weight: !appState.isSourceMode ? .semibold : .regular))
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(!appState.isSourceMode ? Color.accentColor.opacity(0.16) : Color.clear)
                    )
                    .foregroundStyle(!appState.isSourceMode ? Color.accentColor : Color.secondary)
                    .contentShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                .help("Visual Editor (⌘/)")

                Button {
                    appState.isSourceMode = true
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left.forwardslash.chevron.right")
                            .font(.system(size: 10))
                        Text("Source")
                            .font(.system(size: 11, weight: appState.isSourceMode ? .semibold : .regular))
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(appState.isSourceMode ? Color.accentColor.opacity(0.16) : Color.clear)
                    )
                    .foregroundStyle(appState.isSourceMode ? Color.accentColor : Color.secondary)
                    .contentShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                .help("Source Code Mode (⌘/)")
            }
            .padding(2)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color.primary.opacity(0.05))
            )

            // Focus Mode Toggle (F8)
            StatusPillButton(
                icon: "scope",
                label: "Focus",
                isActive: appState.isFocusMode,
                help: "Focus Mode — dim surrounding paragraphs (F8)"
            ) {
                appState.isFocusMode.toggle()
            }

            // Typewriter Mode Toggle (F9)
            StatusPillButton(
                icon: "text.aligncenter",
                label: "Typewriter",
                isActive: appState.isTypewriterMode,
                help: "Typewriter Mode — realistic mechanical typewriter (F9)"
            ) {
                appState.isTypewriterMode.toggle()
            }

            Spacer()

            // Zoom Out / Reset / Zoom In Controls
            HStack(spacing: 2) {
                Button {
                    appState.zoomOut()
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(appState.fontScale <= 0.7 ? Color.secondary.opacity(0.4) : Color.secondary)
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(appState.fontScale <= 0.7)
                .help("Zoom Out (⌘-)")

                Button {
                    appState.resetZoom()
                } label: {
                    Text("\(appState.zoomPercent)%")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(appState.zoomPercent == 100 ? Color.secondary : Color.accentColor)
                        .frame(minWidth: 34)
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Reset Zoom to 100% (⌃⌘0)")

                Button {
                    appState.zoomIn()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(appState.fontScale >= 2.0 ? Color.secondary.opacity(0.4) : Color.secondary)
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(appState.fontScale >= 2.0)
                .help("Zoom In (⌘+)")
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.primary.opacity(0.05))
            )

            // Theme Indicator
            Text(appState.theme.displayName)
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)

            // Word Count Button + Popover
            Button {
                showStatsPopover.toggle()
            } label: {
                Text("\(appState.stats.words) \(appState.stats.words == 1 ? "word" : "words")")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(showStatsPopover ? Color.primary.opacity(0.08) : Color.clear)
                    )
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showStatsPopover, arrowEdge: .top) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Document Statistics")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Divider()
                    StatRow(label: "Words", value: "\(appState.stats.words)")
                    StatRow(label: "Characters", value: "\(appState.stats.characters)")
                    StatRow(label: "Without spaces", value: "\(appState.stats.charactersNoSpaces)")
                    StatRow(label: "Lines", value: "\(appState.stats.lines)")
                    StatRow(label: "Reading time", value: "~\(appState.stats.readingTimeMinutes) min")
                }
                .padding(12)
                .frame(width: 195)
            }

            #if !APP_STORE
            // Discreet Update Available pill (only shown when a newer non-skipped release is found)
            if appState.updater.shouldShowUpdateBadge, let release = appState.updater.state.availableRelease {
                Button {
                    appState.isUpdateSheetPresented = true
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 10))
                        Text("v\(release.version)")
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(Color.accentColor.opacity(0.16))
                    )
                    .foregroundStyle(Color.accentColor)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help("Update available: Typeitdown v\(release.version)")
            }

            // Discreet Support / GitHub Sponsors trigger
            Button {
                appState.isSupportSheetPresented = true
            } label: {
                Image(systemName: "heart")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.pink.opacity(0.85))
                    .padding(3)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Support Typeitdown on GitHub Sponsors")
            #endif
        }
        .padding(.horizontal, 12)
        .frame(height: isFloating ? 32 : 28)
        .background {
            if isFloating {
                RoundedRectangle(cornerRadius: 9)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 9)
                            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
            } else {
                appState.theme.chromeBackground
            }
        }
    }
}

private struct StatusIconButton: View {
    let icon: String
    let isActive: Bool
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11.5))
                .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
                .padding(3)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

private struct StatusPillButton: View {
    let icon: String
    let label: String
    let isActive: Bool
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10.5))
                Text(label)
                    .font(.system(size: 11, weight: isActive ? .semibold : .regular))
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(isActive ? Color.accentColor.opacity(0.16) : Color.clear)
            )
            .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
            .contentShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

private struct StatRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
        }
    }
}
