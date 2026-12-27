import SwiftUI

struct SidebarView: View {
    @Bindable var appState: AppState

    var body: some View {
        VStack(spacing: 0) {
            // Segmented Tab Switcher (Files | Outline)
            HStack(spacing: 4) {
                ForEach(SidebarTab.allCases) { tab in
                    Button {
                        withAnimation(.easeInOut(duration: 0.14)) {
                            appState.sidebarTab = tab
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tab == .files ? "folder" : "list.bullet.indent")
                                .font(.system(size: 11, weight: .medium))
                            Text(tab.title)
                                .font(.system(size: 12, weight: .medium))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(appState.sidebarTab == tab ? Color.primary.opacity(0.10) : Color.clear)
                        )
                        .foregroundStyle(appState.sidebarTab == tab ? .primary : .secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, appState.isFullScreen ? 10 : 32)
            .padding(.bottom, 8)

            Divider().opacity(0.6)

            if appState.sidebarTab == .files {
                FilesSidebarContent(appState: appState)
            } else {
                OutlineSidebarContent(appState: appState)
            }

            #if !APP_STORE
            Divider().opacity(0.45)

            Button {
                appState.isSupportSheetPresented = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.pink.opacity(0.85))
                    Text("Sponsor on GitHub")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Support Typeitdown development on GitHub Sponsors")
            #endif
        }
        .frame(minWidth: 210, idealWidth: 245, maxWidth: 340)
        .background(appState.theme.chromeBackground)
    }
}

private struct FilesSidebarContent: View {
    @Bindable var appState: AppState

    var body: some View {
        VStack(spacing: 0) {
            if let folder = appState.workspaceFolderURL {
                // Workspace Header
                HStack(spacing: 6) {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Text(folder.lastPathComponent)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()

                    Button {
                        appState.createNewFileInWorkspace()
                    } label: {
                        Image(systemName: "doc.badge.plus")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.plain)
                    .help("New Markdown File")

                    Button {
                        appState.createNewFolderInWorkspace()
                    } label: {
                        Image(systemName: "folder.badge.plus")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.plain)
                    .help("New Folder")

                    Button {
                        appState.refreshWorkspace()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11))
                    }
                    .buttonStyle(.plain)
                    .help("Refresh Folder")
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)

                // Quick File Filter
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                    TextField("Filter files…", text: $appState.fileSearchFilter)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                    if !appState.fileSearchFilter.isEmpty {
                        Button {
                            appState.fileSearchFilter = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.primary.opacity(0.05))
                )
                .padding(.horizontal, 10)
                .padding(.bottom, 8)

                // File Tree List
                if appState.filteredFileTree.isEmpty {
                    VStack(spacing: 8) {
                        Spacer()
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(.system(size: 24))
                            .foregroundStyle(.tertiary)
                        Text(appState.fileSearchFilter.isEmpty ? "No Markdown files found" : "No matching files")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 1) {
                            ForEach(appState.filteredFileTree) { item in
                                FileTreeNodeRow(item: item, depth: 0, appState: appState)
                            }
                        }
                        .padding(.horizontal, 6)
                        .padding(.bottom, 16)
                    }
                }

                Divider().opacity(0.5)

                HStack {
                    Button {
                        appState.openFolderPanel()
                    } label: {
                        Label("Switch Folder…", systemImage: "folder")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
            } else {
                // Empty Workspace State
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "folder.badge.questionmark")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(.tertiary)
                    Text("No Folder Open")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                    Text("Open a folder to browse and organize your Markdown notes.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 18)
                    Button("Open Folder…") {
                        appState.openFolderPanel()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

private struct FileTreeNodeRow: View {
    let item: FileTreeItem
    let depth: Int
    @Bindable var appState: AppState
    @State private var isExpanded: Bool = true

    private var isSelected: Bool {
        !item.isDirectory && appState.currentFileURL?.standardizedFileURL == item.url.standardizedFileURL
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 5) {
                if item.isDirectory {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .frame(width: 12)
                    Image(systemName: isExpanded ? "folder.fill" : "folder")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                } else {
                    Spacer().frame(width: 12)
                    Image(systemName: "doc.text")
                        .font(.system(size: 12))
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                }

                Text(item.name)
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.85))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer()
            }
            .padding(.leading, CGFloat(depth * 14) + 6)
            .padding(.trailing, 8)
            .padding(.vertical, 4.5)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(isSelected ? Color.accentColor.opacity(0.16) : Color.clear)
            )
            .contentShape(Rectangle())
            .onTapGesture {
                if item.isDirectory {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        isExpanded.toggle()
                    }
                } else {
                    appState.openFile(url: item.url)
                }
            }
            .contextMenu {
                if item.isDirectory {
                    Button("New Markdown File…") {
                        appState.createNewFileInWorkspace(parentFolder: item.url)
                    }
                    Button("New Subfolder…") {
                        appState.createNewFolderInWorkspace(parentFolder: item.url)
                    }
                    Divider()
                }
                Button("Rename…") {
                    appState.renameWorkspaceItem(item)
                }
                Button("Reveal in Finder") {
                    FileService.revealInFinder(item.url)
                }
                Divider()
                Button("Move to Trash", role: .destructive) {
                    appState.deleteWorkspaceItem(item)
                }
            }

            if item.isDirectory && isExpanded, let children = item.children {
                ForEach(children) { child in
                    FileTreeNodeRow(item: child, depth: depth + 1, appState: appState)
                }
            }
        }
    }
}

private struct OutlineSidebarContent: View {
    @Bindable var appState: AppState

    var body: some View {
        if appState.outline.isEmpty {
            VStack(spacing: 10) {
                Spacer()
                Image(systemName: "list.bullet.indent")
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(.tertiary)
                Text("No Headings")
                    .font(.system(size: 13, weight: .medium))
                Text("Add # headings to see a live clickable document outline.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18)
                Spacer()
            }
            .frame(maxWidth: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(appState.outline) { heading in
                        let isActive = heading.index == appState.activeHeadingIndex
                        Button {
                            appState.scrollToHeading(heading)
                        } label: {
                            HStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 1.5)
                                    .fill(isActive ? Color.accentColor : Color.clear)
                                    .frame(width: 2.5, height: 14)

                                Text(heading.text)
                                    .font(.system(
                                        size: heading.level == 1 ? 13 : (heading.level == 2 ? 12.5 : 12),
                                        weight: heading.level <= 2 || isActive ? .semibold : .regular
                                    ))
                                    .foregroundStyle(isActive ? .primary : .secondary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)

                                Spacer()
                            }
                            .padding(.leading, CGFloat(max(0, heading.level - 1) * 12) + 6)
                            .padding(.trailing, 10)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 5)
                                    .fill(isActive ? Color.primary.opacity(0.08) : Color.clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 8)
            }
        }
    }
}
