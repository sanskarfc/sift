import SwiftUI
import AppKit
import SiftCore

// Settings added in 0.2.0: background sorting, Focus and sounds, text size (General); iCloud Downloads,
// financial year, duplicates and cleanup defaults (Folders); and the Privacy tab.

// MARK: General

struct GeneralExtras: View {
    @EnvironmentObject private var model: AppModel
    @State private var status: BackgroundStatus = .notInstalled

    var body: some View {
        let system = EngineHub.system
        if system.isAvailable {
            SettingsCard {
                SettingRow(title: L("Sort new files when Sift is closed"),
                           caption: model.settings.autoSort ? L("A small helper wakes when a file arrives, sorts it and quits. It appears as Sift in Login Items.") : L("Turn on Auto-sort first.")) {
                    Toggle("", isOn: Binding(get: { model.settings.system.backgroundSorting }, set: { on in
                        Task { status = await system.setBackgroundSorting(on) }
                    })).toggleStyle(.switch).labelsHidden().disabled(!model.settings.autoSort)
                }
                rowLine
                HStack(spacing: 6) {
                    switch status {
                    case .notInstalled: Circle().fill(Color.secondary.opacity(0.5)).frame(width: 6, height: 6); Text(L("Not installed"))
                    case .on(let last):
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                        Text(last.map { L("On. Last ran %@.", $0.relative) } ?? L("On. It has not needed to run yet."))
                    case .failed(let why):
                        Text(L("Sift could not install the helper.") + " " + why).foregroundStyle(Theme.danger)
                        Button(L("Try Again")) { Task { status = await system.setBackgroundSorting(true) } }.buttonStyle(QuietButtonStyle())
                    }
                    Spacer()
                }
                .typo(.caption).foregroundStyle(.secondary).padding(.horizontal, Theme.Space.l).frame(minHeight: 32)
            }
            .task { status = await system.backgroundStatus() }
        }
        SettingsCard {
            SettingRow(title: "Show notifications at the top of the screen") { Toggle("", isOn: $model.settings.showNotchToast).toggleStyle(.switch).labelsHidden() }
            rowLine
            if system.isAvailable {
                SettingRow(title: L("Stay quiet during a Focus"), caption: L("No banner and no sound. One notification waits in Notification Centre.")) {
                    Toggle("", isOn: Binding(get: { model.settings.system.quietUnderFocus }, set: { on in
                        model.settings.system.quietUnderFocus = on
                        // Quiet mode needs to see the Focus: ask once, when it is turned on.
                        if on { Task { _ = await system.requestFocusAccess() } }
                    })).toggleStyle(.switch).labelsHidden()
                }
                rowLine
                SettingRow(title: L("Sounds"), caption: L("When files are filed, held for review or put back.")) {
                    Toggle("", isOn: Binding(get: { model.settings.system.sounds }, set: { on in
                        model.settings.system.sounds = on
                        if on, model.settings.system.quietUnderFocus { Task { _ = await system.requestFocusAccess() } }
                    })).toggleStyle(.switch).labelsHidden()
                }
                HStack(spacing: Theme.Space.s) {
                    Text(L("Listen")).typo(.caption).foregroundStyle(.secondary)
                    ForEach(SiftSound.allCases, id: \.self) { s in
                        Button { system.play(s) } label: { Label(s == .filed ? L("Filed") : s == .held ? L("Held") : L("Undone"), systemImage: "play.fill").labelStyle(.titleAndIcon) }
                            .buttonStyle(QuietButtonStyle()).controlSize(.small)
                    }
                    Spacer()
                }
                .padding(.horizontal, Theme.Space.l).padding(.bottom, 10)
            }
        }
        SettingsCard {
            SettingRow(title: L("Text size")) {
                HStack(spacing: Theme.Space.s) {
                    Image(systemName: "textformat.size.smaller").foregroundStyle(.secondary)
                    Slider(value: $model.settings.appearance.textSize, in: 0.85...1.30, step: 0.05).frame(width: 150)
                        .accessibilityLabel(L("Text size")).accessibilityValue("\(Int((model.settings.appearance.textSize * 100).rounded())) percent")
                    Image(systemName: "textformat.size.larger").foregroundStyle(.secondary)
                    Text("\(Int((model.settings.appearance.textSize * 100).rounded()))%").typo(.count).foregroundStyle(.secondary).frame(width: 44, alignment: .trailing)
                }
            }
            rowLine
            VStack(alignment: .leading, spacing: 3) {
                Text("Nimbus Cloud Services Invoice 2026-10-02 $138.80.pdf").typo(.name).lineLimit(1).truncationMode(.middle)
                Text("was invoice (3).pdf").typo(.was).foregroundStyle(.secondary)
            }
            .padding(.horizontal, Theme.Space.l).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true)
        }
    }
}

// MARK: Folders

struct FoldersExtras: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        if let cloud = EngineHub.extras.iCloudDownloads, model.scan(for: cloud) == nil {
            SettingsCard {
                SettingRow(title: L("iCloud Drive Downloads"), caption: L("Files still in iCloud are left alone until they are downloaded.")) {
                    Button(L("Add iCloud Drive Downloads")) { withAnimation(Theme.Motion.glide) { model.addFolder(cloud, select: false) } }.buttonStyle(QuietButtonStyle())
                }
            }
        }
        if EngineHub.cleanup.isAvailable {
            let months = Calendar.current.monthSymbols
            let regional = EngineHub.extras.regionalFinancialYearStart
            let start = model.settings.sorting.financialYearStart
            let year = Calendar.current.component(.year, from: Date())
            SettingsCard {
                SettingRow(title: L("Financial year starts"), caption: start == regional ? L("Following this Mac's region.") : nil) {
                    Picker("", selection: $model.settings.sorting.financialYearStart) {
                        ForEach(1...12, id: \.self) { Text($0 == regional ? L("%@ (region)", months[$0 - 1]) : months[$0 - 1]).tag($0) }
                    }
                    .labelsHidden().fixedSize()
                }
                rowLine
                SettingRow(title: L("File tax documents by financial year"),
                           caption: L("Like %@.", start == 1 ? "Finance/FY \(year)" : "Finance/FY \(year)-\(String(format: "%02d", (year + 1) % 100))")) {
                    Toggle("", isOn: $model.settings.sorting.financialYearFolders).toggleStyle(.switch).labelsHidden()
                }
                rowLine
                SettingRow(title: L("Do the same for everything in Finance")) {
                    Toggle("", isOn: $model.settings.sorting.financialYearAllFinance).toggleStyle(.switch).labelsHidden().disabled(!model.settings.sorting.financialYearFolders)
                }
            }
        }
        SettingsCard {
            SettingRow(title: L("Extra copies go to"), caption: L("What Duplicates offers first. Nothing is ever deleted.")) {
                Picker("", selection: Binding(get: { model.settings.sorting.duplicatesAction == "trash" }, set: { model.settings.sorting.duplicatesAction = $0 ? "trash" : "folder" })) {
                    Text(L("A Duplicates folder beside them")).tag(false); Text(L("Trash")).tag(true)
                }
                .labelsHidden().fixedSize()
            }
            if EngineHub.cleanup.isAvailable {
                rowLine
                SettingRow(title: L("Suggest files not opened in"), caption: L("Used by Cleanup.")) {
                    Picker("", selection: $model.settings.sorting.unopenedMonths) { ForEach([3, 6, 12], id: \.self) { Text(L("%d months", $0)).tag($0) } }.labelsHidden().fixedSize()
                }
            }
        }
    }
}

// MARK: Privacy

struct PrivacyTab: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var betterSearch = BetterSearchUI.shared
    @State private var status = IndexStatus(location: Settings.directory)
    @State private var find = ""
    @State private var token = 0
    private let index = EngineHub.index

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("Everything Sift reads stays on this Mac.")).typo(.heading)
                Text(L("%@ · %@ at %@", countText(status.files, "file"), byteText(status.bytes), tildePath(status.location.deletingLastPathComponent()))
                     + (betterSearch.isReady || betterSearch.isPreparing ? " · " + L("Better search %@", byteText(betterSearch.status?.diskBytes ?? 0)) : "")).typo(.caption).foregroundStyle(.secondary).monospacedDigit().textSelection(.enabled)
                Text(L("The index holds the text Sift read from each file, its fields and where they were on the page. It holds no thumbnails.")).typo(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Text(L("What Sift has read")).labelStyle()
            SettingsCard {
                if status.folders.isEmpty { Text(L("No folders yet.")).typo(.body).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(Theme.Space.xl) }
                ForEach(status.folders) { f in
                    HStack(spacing: Theme.Space.m) {
                        Image(systemName: "folder").foregroundStyle(.secondary).frame(width: 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(f.folder.lastPathComponent).typo(.name)
                            Text(f.indexed ? (f.files == 0 ? L("Nothing read yet") : "\(countText(f.files, "file")) · \(byteText(f.bytes))") : L("Not indexed")).typo(.caption).foregroundStyle(.secondary).monospacedDigit()
                        }
                        Spacer()
                        Text(L("Index")).typo(.caption).foregroundStyle(.secondary)
                        Toggle(L("Index %@", f.folder.lastPathComponent), isOn: Binding(get: { f.indexed }, set: { on in act { await index.setIndexed(on, folder: f.folder) } }))
                            .toggleStyle(.switch).controlSize(.small).labelsHidden()
                        Button(L("Forget…")) {
                            confirm(L("Forget everything Sift read in %@?", f.folder.lastPathComponent),
                                    L("The files are not touched. Search and Ask will no longer find them until Sift reads them again."), L("Forget")) { act { await index.forget(folder: f.folder) } }
                        }
                        .buttonStyle(QuietButtonStyle()).disabled(f.files == 0)
                    }
                    .padding(.leading, Theme.Space.l).padding(.trailing, Theme.Space.m).frame(minHeight: 52)
                    .accessibilityElement(children: .contain)
                    rowLine
                }
                SettingRow(title: L("Read every file in these folders"), caption: L("Slowly, while the Mac is idle and plugged in.")) {
                    Toggle("", isOn: Binding(get: { status.crawlOn }, set: { on in act { await index.setCrawl(on) } })).toggleStyle(.switch).labelsHidden()
                }
                if status.crawlOn, status.crawlTotal > 0 {
                    HStack(spacing: Theme.Space.s) {
                        ProgressView(value: Double(status.crawlDone), total: Double(status.crawlTotal)).tint(Theme.accent).frame(maxWidth: 180)
                        Text(status.crawlPaused ? L("Paused at %d of %d", status.crawlDone, status.crawlTotal) : L("Reading %d of %d", status.crawlDone, status.crawlTotal)).typo(.caption).foregroundStyle(.secondary).monospacedDigit()
                        Spacer()
                        Button(status.crawlPaused ? L("Resume") : L("Pause")) { let p = !status.crawlPaused; act { await index.setCrawlPaused(p) } }.buttonStyle(QuietButtonStyle())
                    }
                    .padding(.horizontal, Theme.Space.l).padding(.bottom, 10)
                }
            }
            Text(L("Forget a file")).labelStyle()
            SettingsCard {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").glyph(.small).foregroundStyle(.secondary)
                    TextField(L("Find a file Sift has read"), text: $find).textFieldStyle(.plain).typo(.body)
                }
                .padding(.horizontal, Theme.Space.l).frame(height: 40)
                let words = find.lowercased().split(separator: " ")
                let found = words.isEmpty ? [] : model.library.filter { f in words.allSatisfy { f.url.lastPathComponent.lowercased().contains($0) } }.prefix(5)
                ForEach(Array(found)) { f in
                    rowLine
                    HStack(spacing: Theme.Space.m) {
                        Thumb(url: f.url, kind: f.analysis.kind, width: 22, height: 28)
                        Text(f.url.lastPathComponent).typo(.body).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button(L("Forget")) { act { await index.forget(file: f.url) }; find = "" }.buttonStyle(QuietButtonStyle())
                    }
                    .padding(.horizontal, Theme.Space.l).frame(minHeight: 40)
                }
                if !words.isEmpty, found.isEmpty { rowLine; Text(L("Sift has not read a file with that name.")).typo(.caption).foregroundStyle(.secondary).padding(.horizontal, Theme.Space.l).frame(height: 36) }
            }
            Text(L("Agents")).labelStyle()
            SettingsCard {
                SettingRow(title: L("Let agents search and ask"), caption: L("sift_search, sift_ask and sift_read can see the index. Off: agents can still sort.")) {
                    Toggle("", isOn: $model.settings.intelligence.agentIndexAccess).toggleStyle(.switch).labelsHidden()
                }
            }
            HStack {
                Button(L("Erase Index…")) {
                    confirm(L("Erase everything Sift has read?"), L("The files are not touched. Search and Ask will find nothing until Sift reads them again. History and Undo are kept."), L("Erase Index")) { act { await index.erase() } }
                }
                .buttonStyle(QuietButtonStyle(tint: Theme.danger)).disabled(status.files == 0)
                Spacer()
            }
            Text(L("Never in the index: git repositories, packages, hidden files, anything matching an Ignore rule, and files still in iCloud.")).typo(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .task(id: "\(token)\(model.folders.count)\(model.library.count)") { status = await index.status(folders: model.folders) }
    }

    private func act(_ work: @escaping () async -> Void) { Task { await work(); token += 1 } }

    private func confirm(_ title: String, _ message: String, _ button: String, then: @escaping () -> Void) {
        let a = NSAlert()
        a.messageText = title; a.informativeText = message
        a.addButton(withTitle: button); a.addButton(withTitle: L("Cancel"))
        a.buttons.first?.hasDestructiveAction = true
        if Debug.pinPanels || a.runModal() == .alertFirstButtonReturn { then() }
    }
}
