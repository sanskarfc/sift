import SwiftUI
import AppKit
import SiftCore

@MainActor final class OnboardingFlow: ObservableObject {
    static let shared = OnboardingFlow()
    @Published var step = 0
    @Published var useSamples = false
}

struct OnboardingView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var flow = OnboardingFlow.shared
    @State private var forward = true
    @State private var choices: [FolderChoice] = FolderChoice.defaults
    private var step: Int { flow.step }
    private var useSamples: Bool { get { flow.useSamples } nonmutating set { flow.useSamples = newValue } }
    @State private var startAtLogin = true

    struct FolderChoice: Identifiable, Hashable {
        var id: URL { url }
        let url: URL
        var on: Bool
        var count: Int?
        var denied = false

        static var defaults: [FolderChoice] {
            let fm = FileManager.default
            let real = !Debug.safe
            return [(FileManager.SearchPathDirectory.downloadsDirectory, real), (.desktopDirectory, real), (.documentDirectory, false)].compactMap { dir, on in
                fm.urls(for: dir, in: .userDomainMask).first.map { FolderChoice(url: $0, on: on) }
            }
        }
    }

    private var chosen: [URL] { useSamples ? [AppModel.samplesFolder] : choices.filter { $0.on && !$0.denied }.map(\.url) }
    private var total: Int { useSamples ? 8 : choices.filter(\.on).compactMap(\.count).reduce(0, +) }

    var body: some View {
        ZStack {
            WindowBackdrop()
            LinearGradient(colors: [Theme.accent.opacity(0.10), .clear], startPoint: .top, endPoint: .center)
            Group {
                switch step {
                case 0: stepFolders
                // Sample files go straight from seeing to sorting: the Auto-sort step is about the user's own folders.
                case 1: LivePreview(folders: chosen, forceSamples: useSamples, primary: useSamples ? "Review \(countText(total, "File"))" : "Continue",
                                    onBack: { go(0) }, onDone: { if useSamples { finish(read: true, login: false) } else { go(2) } })
                default: stepAuto
                }
            }
            .transition(.asymmetric(insertion: .offset(x: forward ? 40 : -40).combined(with: .opacity), removal: .offset(x: forward ? -40 : 40).combined(with: .opacity)))
            .id(step)
            VStack {
                Spacer()
                HStack(spacing: 6) {
                    ForEach(0..<(useSamples ? 2 : 3), id: \.self) { i in
                        Circle().fill(i == step ? Theme.accent : Color.primary.opacity(0.18)).frame(width: 6, height: 6)
                    }
                }
                .padding(.bottom, 18)
                .accessibilityElement(children: .ignore).accessibilityLabel("Step \(step + 1) of \(useSamples ? 2 : 3)")
            }
        }
        .frame(width: 720, height: 540)
        .ignoresSafeArea()
        .tint(Theme.accent)
    }

    private func go(_ s: Int) {
        forward = s > step
        withAnimation(Theme.Motion.glide) { flow.step = s }
    }

    // MARK: Step 1

    private var stepFolders: some View {
        VStack(spacing: 0) {
            AppIconView(size: 96).padding(.top, 44)
            Text("Every file, named for what it is.").typo(.display).padding(.top, Theme.Space.m)
            Text("Sift reads your files on this Mac, names them clearly, and files them away.\nNothing leaves your computer.")
                .typo(.body).foregroundStyle(.secondary).multilineTextAlignment(.center).lineSpacing(2).padding(.top, Theme.Space.s)
            VStack(spacing: 0) {
                ForEach($choices) { $c in
                    HStack(spacing: Theme.Space.s) {
                        Checkbox(on: c.on) { c.on.toggle(); useSamples = false; if c.on { count(c.url) } }
                        Image(systemName: "folder").foregroundStyle(.secondary).frame(width: 20)
                        Text(c.url.lastPathComponent).typo(.body)
                        Spacer()
                        if c.denied {
                            Text("No access").typo(.caption).foregroundStyle(Theme.warn)
                            Button("Open Privacy Settings") { model.openPrivacySettings() }.buttonStyle(QuietButtonStyle())
                        } else if let n = c.count, c.on {
                            Text(countText(n, "file")).typo(.caption).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                    .padding(.horizontal, Theme.Space.s).frame(height: 38)
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(c.url.lastPathComponent)
                    .accessibilityValue(c.denied ? "No access" : c.on ? (c.count.map { "Chosen, \(countText($0, "file"))" } ?? "Chosen") : "Not chosen")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { c.on.toggle(); useSamples = false; if c.on { count(c.url) } }
                    Theme.hairline.frame(height: 0.5).padding(.leading, 44)
                }
                Button {
                    let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false
                    if p.runModal() == .OK, let u = p.url, !choices.contains(where: { $0.url == u }) { choices.append(FolderChoice(url: u, on: true)); count(u) }
                } label: {
                    HStack(spacing: Theme.Space.s) {
                        Image(systemName: "plus").frame(width: 28)
                        Text("Add another folder…").typo(.body)
                        Spacer()
                    }
                    .foregroundStyle(.secondary).padding(.horizontal, Theme.Space.s).frame(height: 38).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .frame(width: 420)
            .surface(.card, radius: Theme.Radius.card).cardShadow()
            .padding(.top, Theme.Space.xl)
            Spacer(minLength: 0)
            // Two equal ways in. With no folder chosen, Return takes the sample files, so the first thing Sift does is show itself working.
            let none = choices.allSatisfy { !$0.on || $0.denied }
            HStack(spacing: Theme.Space.s) {
                if none {
                    Button("Try It on Sample Files") { useSamples = true; go(1) }.buttonStyle(PrimaryButtonStyle(large: true)).keyboardShortcut(.defaultAction)
                } else {
                    Button("Try It on Sample Files") { useSamples = true; go(1) }.buttonStyle(QuietButtonStyle(large: true))
                    Button("Take a Look") { useSamples = false; go(1) }.buttonStyle(PrimaryButtonStyle(large: true)).keyboardShortcut(.defaultAction)
                }
            }
            Text("Nothing will be renamed or moved yet.").typo(.caption).foregroundStyle(.secondary).padding(.top, Theme.Space.s).padding(.bottom, 44)
        }
        .onAppear { for c in choices where c.on { count(c.url) } }
    }

    private func count(_ url: URL) {
        let settings = model.settings
        Task.detached {
            let readable = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) != nil
            let n = readable ? Scanner.candidates(in: url, settings: settings).count : 0
            await MainActor.run {
                if let i = choices.firstIndex(where: { $0.url == url }) { choices[i].count = n; choices[i].denied = !readable }
            }
        }
    }

    // MARK: Step 3

    private var stepAuto: some View {
        VStack(spacing: 0) {
            Text("Keep it tidy from here.").typo(.display).padding(.top, 56)
            VStack(spacing: 0) {
                option("bolt.fill", "Sort new files as they arrive",
                       "When Sift is sure, it files the file and tells you. When it is not, it waits in your Inbox. One click undoes anything.") {
                    Toggle("Auto-sort", isOn: Binding(get: { model.settings.autoSort }, set: { on in
                        model.settings.autoSort = on
                        if on { Toasts.shared.show(.init(line1: "This is how Sift will tell you.", line2: "Filed in Finance", button: "Undo") {}) }
                    })).toggleStyle(.switch).labelsHidden()
                }
                Theme.hairline.frame(height: 0.5).padding(.leading, 52)
                option("power", "Start Sift at login", nil) { Toggle("Start at login", isOn: $startAtLogin).toggleStyle(.switch).labelsHidden() }
                Theme.hairline.frame(height: 0.5).padding(.leading, 52)
                option("cursorarrow.click.2", "Right-click in Finder", "Services › Rename with Sift, or Sort with Sift. Not seeing it? Turn on Sift in System Settings › Keyboard › Keyboard Shortcuts › Services.") {
                    Button("Open Keyboard Settings") { model.openKeyboardSettings() }.buttonStyle(QuietButtonStyle())
                }
            }
            .frame(width: 520)
            .surface(.card, radius: Theme.Radius.card).cardShadow()
            .padding(.top, Theme.Space.xl)
            Spacer(minLength: 0)
            Button(total > 0 ? "Review \(countText(total, "File"))" : "Open Sift") { finish(read: true) }
                .buttonStyle(PrimaryButtonStyle(large: true)).keyboardShortcut(.defaultAction)
            Button("Open Sift Without Sorting") { finish(read: false) }.buttonStyle(.plain).typo(.caption).foregroundStyle(.secondary)
                .padding(.top, Theme.Space.s).padding(.bottom, 44)
        }
    }

    private func option<T: View>(_ symbol: String, _ title: String, _ detail: String?, @ViewBuilder trailing: () -> T) -> some View {
        HStack(alignment: detail == nil ? .center : .top, spacing: Theme.Space.m) {
            Image(systemName: symbol).glyph(.control).foregroundStyle(Theme.accent).frame(width: 24, height: 22)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).typo(.name)
                if let detail { Text(detail).typo(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).lineSpacing(1.5) }
            }
            Spacer(minLength: Theme.Space.m)
            trailing()
        }
        .padding(Theme.Space.l)
    }

    private func finish(read: Bool, login: Bool = true) {
        // Start at login is only set by someone who saw the switch.
        if login { model.prefs.startAtLogin = startAtLogin; LoginItem.set(startAtLogin) }
        if useSamples { if !FileManager.default.fileExists(atPath: AppModel.samplesFolder.path) { _ = try? Samples.make(in: AppModel.samplesFolder) } }
        for u in chosen { model.addFolder(u, select: false) }
        if let first = chosen.first { model.pane = .folder(first) }
        AppDelegate.shared.finishOnboarding()
        if read, let first = chosen.first, let scan = model.scan(for: first) { model.read(scan) }
    }
}

/// Step 2: Sift reads a handful of the user's own files, one at a time, and shows what it sees.
private struct LivePreview: View {
    let folders: [URL]
    let forceSamples: Bool
    var primary = "Continue"
    var onBack: (() -> Void)? = nil
    let onDone: () -> Void
    @EnvironmentObject private var model: AppModel
    @State private var files: [URL] = []
    @State private var index = 0
    @State private var proposal: Proposal?
    @State private var fields: Int = 0
    @State private var named = false
    @State private var samples = false
    /// Files already read, newest first: the list that builds under the preview.
    @State private var read: [Proposal] = []

    var body: some View {
        VStack(spacing: 0) {
            Text("Here is what Sift sees.").typo(.display).padding(.top, 36)
            HStack(alignment: .top, spacing: Theme.Space.xl) {
                ZStack {
                    if let p = proposal {
                        if PageRenderer.isPage(p.source) {
                            EvidencePage(url: p.source, evidence: p.analysis.evidence, reveal: true, maxPixel: 900).id(p.source)
                        } else {
                            Thumb(url: p.source, kind: p.analysis.kind, width: 120, height: 120)
                        }
                    } else {
                        RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous).fill(Color.primary.opacity(0.05)).modifier(Shimmer())
                    }
                }
                .frame(width: 200, height: 232)
                .transition(.scale(scale: 0.97).combined(with: .opacity))
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    if let a = proposal?.analysis {
                        let rows: [(Field, String?)] = [(.who, a.who), (.what, a.what ?? a.kind.label), (.date, a.date.map { Format.date($0, format: "d MMM yyyy") }), (.amount, a.amount), (.place, a.place)]
                        ForEach(Array(rows.filter { $0.1 != nil }.enumerated()), id: \.offset) { i, row in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 5) {
                                    RoundedRectangle(cornerRadius: Theme.Radius.line).fill(Theme.color(row.0)).frame(width: 3, height: 9)
                                    Text(Theme.label(row.0)).labelStyle()
                                }
                                Text(row.1 ?? "").typo(.heading).lineLimit(2)
                            }
                            .opacity(fields > i ? 1 : 0).offset(y: fields > i ? 0 : 6)
                        }
                    }
                }
                .frame(width: 250, height: 232, alignment: .topLeading)
            }
            .padding(.top, Theme.Space.l)
            VStack(spacing: 4) {
                if let p = proposal, named {
                    if p.renames {
                        TokenName(url: p.source, name: p.newName, analysis: p.analysis, fresh: true, interactive: false, token: .heading).id(p.source)
                        Text("was \(p.originalName)").typo(.was).foregroundStyle(.secondary).transition(.offset(y: -14).combined(with: .opacity))
                    } else {
                        Text(p.originalName).typo(.heading)
                        Text("already has a clear name, so Sift leaves it alone").typo(.caption).foregroundStyle(.secondary)
                    }
                } else if let p = proposal {
                    Text(p.originalName).typo(.heading).foregroundStyle(.secondary).transition(.opacity)
                    Text(" ").typo(.was)
                }
            }
            .frame(height: 44).padding(.top, Theme.Space.m).padding(.horizontal, Theme.Space.xl)
            // What Sift has read so far, building up while the next file is on the page.
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(read.prefix(3).enumerated()), id: \.element.source) { i, p in
                    HStack(spacing: Theme.Space.s) {
                        Image(systemName: "checkmark").typo(.label).foregroundStyle(Theme.accent).frame(width: 14)
                        Text(p.renames ? p.newName : p.originalName).typo(.caption).lineLimit(1).truncationMode(.middle)
                        if !p.folderLabel.isEmpty { Text("→ \(p.folderLabel)").typo(.caption).foregroundStyle(.secondary).fixedSize() }
                        Spacer(minLength: 0)
                    }
                    .opacity(1 - Double(i) * 0.3)
                    .transition(.offset(y: -10).combined(with: .opacity))
                }
            }
            .frame(width: 474, height: 66, alignment: .top).padding(.top, Theme.Space.s)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(read.isEmpty ? "" : "\(countText(read.count, "file")) read so far")
            Spacer(minLength: 0)
            HStack {
                Text(samples ? "Sample files. Yours will look like this." : files.isEmpty ? "" : "\(min(index + 1, files.count)) of \(files.count)")
                    .typo(.caption).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                if let onBack { Button("Back") { onBack() }.buttonStyle(QuietButtonStyle()) }
                Button(primary) { onDone() }.buttonStyle(PrimaryButtonStyle()).keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, Theme.Space.xxl).padding(.bottom, 40)
        }
        .task { await run() }
    }

    private func run() async {
        let settings = model.settings
        var found: [URL] = []
        if !forceSamples {
            let all = folders.flatMap { Scanner.candidates(in: $0, settings: settings) }
            let dated = all.map { ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast) }
            found = dated.sorted { $0.1 > $1.1 }.map(\.0).filter { PageRenderer.isPage($0) }.prefix(12).map { $0 }
        }
        if found.count < 3 {
            samples = true
            let dir = AppModel.samplesFolder
            if Scanner.candidates(in: dir, settings: settings).isEmpty { _ = try? Samples.make(in: dir) }
            found = Scanner.candidates(in: dir, settings: settings).filter { PageRenderer.isPage($0) && $0.pathExtension.lowercased() != "txt" }.prefix(5).map { $0 }
        }
        files = found
        let quick = Theme.Motion.reduced
        for (i, f) in found.enumerated() {
            if Task.isCancelled { return }
            index = i
            let p = await Scanner.propose(f, settings: settings)
            if Task.isCancelled { return }
            if let last = proposal, named { withAnimation(Theme.Motion.glide) { read.insert(last, at: 0) } }
            fields = 0; named = false
            withAnimation(Theme.Motion.glide) { proposal = p }
            let boxes = p.analysis.evidence.count
            // The first file is the first impression: its name lands inside about a second and a half.
            try? await Task.sleep(for: .milliseconds(quick ? 100 : i == 0 ? 350 : 600))
            for n in 1...5 {
                withAnimation(Theme.Motion.glide) { fields = n }
                try? await Task.sleep(for: .milliseconds(quick ? 0 : 110))
            }
            try? await Task.sleep(for: .milliseconds(quick ? 0 : (boxes > 0 ? 250 : 0)))
            withAnimation(Theme.Motion.glide) { named = true }
            try? await Task.sleep(for: .milliseconds(1900))
        }
    }
}
