import SwiftUI
import AppKit
import AVFoundation
import SiftCore

// MARK: - Page with evidence boxes

/// The real page, on white paper, with one highlight box per thing Sift read from it.
struct EvidencePage: View {
    /// Room a field's tag needs beside its box, so a long label ("How much") goes above rather than off the page.
    static func tagWidth(_ f: Field, small: Bool) -> CGFloat { CGFloat(Theme.label(f).count) * (small ? 5.4 : 6.6) + (small ? 14 : 18) }
    let url: URL
    let evidence: [Evidence]
    var page = 0
    var highlight: Field?
    var zoom: Field?
    var reveal = false
    var maxPixel: CGFloat = 1400
    /// Extra zoom from the View menu (⌘+ and ⌘−).
    var extraZoom: CGFloat = 1
    var pickLines: [Evidence] = []
    var onHover: (Field?) -> Void = { _ in }
    var onPick: ((String) -> Void)?
    /// A passage an answer cites: drawn in the accent and zoomed to.
    var cite: CGRect?
    var citeZoom = true

    @State private var image: NSImage?
    @State private var sweep: CGFloat = -0.3
    @State private var revealed = false
    @State private var pinchBase: CGFloat = 1
    @State private var pinchLive: CGFloat = 1
    @State private var pinchAnchor: UnitPoint = .center
    @Environment(\.colorSchemeContrast) private var contrast

    private var boxes: [(offset: Int, element: Evidence)] {
        Array(evidence.filter { $0.page == page && $0.box != nil && $0.field != .kind || ($0.page == page && $0.box != nil) }
            .sorted { ($0.box?.minY ?? 0) < ($1.box?.minY ?? 0) }.enumerated())
    }

    var body: some View {
        let aspect: CGFloat = image.map { $0.size.width / max($0.size.height, 1) } ?? 0.77
        let zoomBox = zoom.flatMap { z in evidence.first { $0.field == z && $0.page == page && $0.box != nil }?.box } ?? (citeZoom ? cite : nil)
        ZStack {
            Theme.paper
            if let image {
                Image(nsImage: image).resizable().interpolation(.high)
                    .transition(.opacity)
            }
            GeometryReader { g in
                ZStack(alignment: .topLeading) {
                    if onPick != nil {
                        ForEach(Array(pickLines.filter { $0.page == page && $0.box != nil }.enumerated()), id: \.offset) { _, line in
                            let r = rect(line.box ?? .zero, in: g.size)
                            RoundedRectangle(cornerRadius: Theme.Radius.tag).fill(Theme.accent.opacity(0.10))
                                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.tag).strokeBorder(Theme.accent.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
                                .frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
                                .onTapGesture { onPick?(line.text) }
                                .help(line.text)
                        }
                    }
                    ForEach(boxes, id: \.offset) { i, e in
                        let r = rect(e.box ?? .zero, in: g.size)
                        EvidenceBox(field: e.field, state: cite != nil ? .dim : highlight == nil ? .normal : (highlight == e.field || (highlight == .what && e.field == .kind) ? .lit : .dim),
                                    animate: reveal && !revealed, delay: 0.25 + 0.9 * Double(max(0, min(1, e.box?.minY ?? 0))) + Double(i) * 0.02,
                                    strokeWidth: contrast == .increased ? 2.5 : 1.5,
                                    tag: r.maxX + Self.tagWidth(e.field, small: g.size.width < 300) < g.size.width ? .side : r.minY < 14 ? .below : .above, small: g.size.width < 300)
                            .frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
                            .onHover { onHover($0 ? e.field : nil) }
                            .accessibilityElement()
                            .accessibilityLabel("\(Theme.label(e.field)): \(e.text)")
                    }
                    if let cite {
                        let r = rect(cite, in: g.size)
                        RoundedRectangle(cornerRadius: Theme.Radius.tag).fill(Theme.accent.opacity(0.18))
                            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.tag).strokeBorder(Theme.accent, lineWidth: contrast == .increased ? 2.5 : 2))
                            .overlay(alignment: .topLeading) {
                                Text(L("Cited")).font(Theme.tag(small: true)).tracking(0.4).textCase(.uppercase).foregroundStyle(Theme.onAccent)
                                    .padding(.horizontal, 3).frame(height: 10).background(Theme.accent, in: RoundedRectangle(cornerRadius: Theme.Radius.tag)).fixedSize()
                                    .offset(y: r.minY < 14 ? r.height + 2 : -12)
                            }
                            .frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
                            .transition(.opacity)
                            .accessibilityElement().accessibilityLabel(L("Cited passage"))
                    }
                    if reveal, !revealed, !Theme.Motion.reduced, image != nil {
                        // The reading band. Tinted so it shows on white paper.
                        LinearGradient(stops: [.init(color: Theme.accent.opacity(0), location: 0), .init(color: Theme.accent.opacity(0.16), location: 0.85),
                                               .init(color: Theme.accent.opacity(0.55), location: 0.985), .init(color: Theme.accent.opacity(0), location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                            .frame(height: g.size.height * 0.22)
                            .offset(y: sweep * g.size.height)
                            .allowsHitTesting(false)
                    }
                }
            }
        }
        .aspectRatio(aspect, contentMode: .fit)
        // A cited line can be wide: zoom only as far as keeps the whole of it in view.
        .scaleEffect(zoomBox == nil ? min(6, max(1, pinchBase * pinchLive * extraZoom)) : zoom == nil && cite != nil ? citeScale(zoomBox ?? .zero) : 1.9, anchor: zoomBox.map { UnitPoint(x: $0.midX, y: $0.midY) } ?? pinchAnchor)
        .gesture(MagnifyGesture()
            .onChanged { v in if pinchBase == 1 { pinchAnchor = v.startAnchor }; pinchLive = v.magnification }
            .onEnded { _ in withAnimation(Theme.Motion.snap) { pinchBase = min(4, max(1, pinchBase * pinchLive)); pinchLive = 1 } })
        .onTapGesture(count: 2) { withAnimation(Theme.Motion.glide) { pinchBase = pinchBase > 1 ? 1 : 2 } }
        .onChange(of: page) { _, _ in pinchBase = 1 }
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous).strokeBorder(Color.black.opacity(0.10), lineWidth: 0.5))
        .pageShadow()
        .animation(Theme.Motion.glide, value: zoom)
        .animation(Theme.Motion.glide, value: cite)
        .animation(Theme.Motion.glide, value: citeZoom)
        .task(id: "\(url.path)#\(page)") {
            if let hit = PageRenderer.cached(url, page: page, maxPixel: maxPixel) { image = hit } else {
                image = nil
                let img = await PageRenderer.image(url, page: page, maxPixel: maxPixel)
                withAnimation(Theme.Motion.glide) { image = img }
            }
            guard reveal, !revealed else { return }
            sweep = -0.3
            withAnimation(.linear(duration: 0.9).delay(0.2)) { sweep = 1.05 }
            try? await Task.sleep(for: .milliseconds(1700))
            revealed = true
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Page \(page + 1)")
    }

    /// Scaling about the box's centre keeps that point still, so the box stays whole only while it is narrower than its nearer margin allows.
    private func citeScale(_ b: CGRect) -> CGFloat {
        let room = min(b.midX, 1 - b.midX) / max(b.width / 2, 0.01)
        return max(1, min(1.9, room * 0.92))
    }

    private func rect(_ box: CGRect, in size: CGSize) -> CGRect {
        CGRect(x: box.minX * size.width, y: box.minY * size.height, width: box.width * size.width, height: box.height * size.height).insetBy(dx: -2, dy: -2)
    }
}

private struct EvidenceBox: View {
    enum Mode { case normal, lit, dim }
    let field: Field
    let state: Mode
    let animate: Bool
    let delay: Double
    let strokeWidth: CGFloat
    let tag: Tag
    let small: Bool
    enum Tag { case side, above, below }
    @State private var trim: CGFloat = 0
    @State private var fill = false
    @State private var tagShown = false

    var body: some View {
        let color = Theme.color(field)
        let on = !animate
        RoundedRectangle(cornerRadius: Theme.Radius.tag, style: .continuous)
            .fill(color.opacity((fill || on) ? (state == .lit ? 0.30 : 0.16) : 0))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Radius.tag, style: .continuous)
                    .trim(from: 0, to: on ? 1 : trim)
                    .stroke(color, lineWidth: state == .lit ? max(2, strokeWidth) : strokeWidth)
            }
            .overlay(alignment: tag == .side ? .trailing : tag == .above ? .topTrailing : .bottomTrailing) {
                Text(Theme.label(field)).font(Theme.tag(small: small)).tracking(0.4).textCase(.uppercase)
                    .foregroundStyle(.white)
                    .padding(.horizontal, small ? 3 : 4).padding(.vertical, 1.5)
                    .background(color, in: RoundedRectangle(cornerRadius: Theme.Radius.tag, style: .continuous))
                    .fixedSize()
                    .scaleEffect((tagShown || on) ? 1 : 0.4, anchor: tag == .side ? .leading : .trailing)
                    .opacity((tagShown || on) && state != .dim ? 1 : 0)
                    .alignmentGuide(.trailing) { d in tag == .side ? d[.leading] - 3 : d[.trailing] }
                    .alignmentGuide(.top) { d in d[.bottom] + 2 }
                    .alignmentGuide(.bottom) { d in d[.top] - 2 }
            }
            .opacity(state == .dim ? 0.35 : 1)
            .animation(Theme.Motion.snap, value: state)
            .contentShape(Rectangle())
            .onAppear {
                guard animate else { return }
                withAnimation(.easeOut(duration: 0.25).delay(delay)) { trim = 1 }
                withAnimation(.easeOut(duration: 0.15).delay(delay + 0.25)) { fill = true }
                withAnimation(Theme.Motion.snap.delay(delay + 0.32)) { tagShown = true }
            }
    }
}

// MARK: - Why this name

struct InspectorView: View {
    let url: URL
    var wide = false
    @EnvironmentObject private var model: AppModel
    @State private var page = 0
    @State private var editingField: Field?
    @State private var draft = ""
    @State private var showText = false
    @State private var showOthers = false
    @State private var revealKey: URL?
    @State private var citeZoom = true
    @FocusState private var fieldFocus: Bool

    /// The passage an Ask answer cites in this file, if that is why the inspector is open.
    private var cited: AskCitation? { model.citation?.url.standardizedFileURL == url.standardizedFileURL ? model.citation : nil }

    var body: some View {
        Group {
            if let item = model.item(url), let p = item.proposal {
                layout(name: p.newName, original: p.originalName, a: p.analysis, category: p.category, editable: true, doubt: item.doubt)
            } else if let found = model.analysis(for: url) {
                layout(name: url.lastPathComponent, original: found.original, a: found.analysis, category: found.analysis.category, editable: false, doubt: nil)
            } else {
                EmptyState(symbol: "eye.slash", title: "Sift could not read this file.", message: "It may have moved since Sift last saw it.") {
                    Button("Open in Preview") { model.open(url) }.buttonStyle(QuietButtonStyle())
                }
            }
        }
        .onChange(of: url) { _, new in page = cited?.page ?? 0; editingField = nil; model.zoomField = nil; model.pageZoom = 1 }
        .onChange(of: model.citation) { _, c in if let c = cited { page = c.page; citeZoom = true; showText = c.box == nil } }
        .onAppear { if let c = cited { page = c.page; showText = c.box == nil } }
    }

    @ViewBuilder
    private func layout(name: String, original: String, a: Analysis, category: String, editable: Bool, doubt: String?) -> some View {
        if wide {
            HStack(alignment: .top, spacing: 0) {
                pageSection(a, editable: editable).padding(Theme.Space.xl).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.primary.opacity(0.04))
                ScrollView { details(name: name, original: original, a: a, category: category, editable: editable, doubt: doubt).padding(Theme.Space.xl) }
                    .frame(width: 320)
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    pageSection(a, editable: editable)
                    details(name: name, original: original, a: a, category: category, editable: editable, doubt: doubt)
                }
                .padding(Theme.Space.l)
            }
        }
    }

    private func pageSection(_ a: Analysis, editable: Bool) -> some View {
        let pages = max(a.pageCount, PageRenderer.pageCount(url))
        return VStack(spacing: Theme.Space.s) {
            if PageRenderer.isPage(url) {
                EvidencePage(url: url, evidence: a.evidence, page: page, highlight: model.hoverField, zoom: model.zoomField, reveal: true, extraZoom: model.pageZoom,
                             pickLines: editingField == nil ? [] : a.regions,
                             onHover: { f in withAnimation(Theme.Motion.snap) { model.hoverField = f } },
                             onPick: editingField == nil ? nil : { text in draft = text; commit() },
                             cite: cited?.page == page ? cited?.box : nil, citeZoom: citeZoom)
                    .id(url)
                    .onTapGesture { model.zoomField = nil; citeZoom = false }
            } else if a.kind == .audio || a.kind == .video {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    Waveform(url: url).frame(height: 72)
                    if let said = a.evidence.first(where: { $0.field == .what && $0.box == nil })?.text, !said.isEmpty {
                        Text("What Sift heard").labelStyle()
                        Text("“\(said)”").typo(.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    }
                }
                .padding(Theme.Space.l).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
            } else {
                Thumb(url: url, kind: a.kind, width: 120, height: 120).frame(maxWidth: .infinity).padding(.vertical, Theme.Space.l)
            }
            if pages > 1 {
                HStack(spacing: Theme.Space.m) {
                    IconButton(symbol: "chevron.left", help: "Previous page") { page = max(0, page - 1) }.disabled(page == 0)
                    Text("Page \(page + 1) of \(pages)").typo(.caption).foregroundStyle(.secondary).monospacedDigit()
                    IconButton(symbol: "chevron.right", help: "Next page") { page = min(pages - 1, page + 1) }.disabled(page >= pages - 1)
                }
            }
        }
    }

    private func details(name: String, original: String, a: Analysis, category: String, editable: Bool, doubt: String?) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            if let c = cited {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Text(L("Cited passage")).labelStyle()
                    Text("“\(c.quote)”").typo(.body).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    Text(L("Page %d", c.page + 1)).typo(.caption).foregroundStyle(.secondary)
                }
                .padding(Theme.Space.m).frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
                .accessibilityElement(children: .combine)
            }
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                TokenName(url: url, name: name, analysis: a, source: editable ? url : url.deletingLastPathComponent().appendingPathComponent(original), interactive: editable, wraps: true, token: .heading)
                if original != name {
                    Text("was \(original)").typo(.was).foregroundStyle(.secondary).textSelection(.enabled)
                }
                HStack(spacing: Theme.Space.s) {
                    HStack(spacing: 5) {
                        Image(systemName: Theme.symbol(a.kind)).glyph(.mark)
                        Text(a.kind.label).typo(.caption)
                    }
                    .foregroundStyle(.secondary).padding(.horizontal, 7).frame(height: 20)
                    .background(Color.primary.opacity(0.06), in: Capsule())
                    if !category.isEmpty { CategoryChip(name: category) }
                    if let doubt { DoubtChip(text: doubt) }
                }
                .padding(.top, Theme.Space.xs)
            }

            VStack(alignment: .leading, spacing: Theme.Space.m) {
                if a.who != nil || ![.audio, .video, .photo, .screenshot, .archive, .installer].contains(a.kind) { fieldRow(.who, a.who, a, editable) }
                if let what = a.what { fieldRow(.what, what, a, editable) }
                fieldRow(.date, a.date.map { Format.date($0, format: "d MMM yyyy") }, a, editable)
                if a.amount != nil || [.invoice, .receipt, .bill].contains(a.kind) { fieldRow(.amount, a.amount, a, editable) }
                if a.place != nil { fieldRow(.place, a.place, a, editable) }
            }

            if !a.sceneLabels.isEmpty || a.latitude != nil {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    if !a.sceneLabels.isEmpty {
                        Text("Seen in the picture").labelStyle()
                        FlowLayout(spacing: 4, lineSpacing: 4) {
                            ForEach(a.sceneLabels.prefix(8), id: \.self) { l in
                                Text(l.replacingOccurrences(of: "_", with: " ")).typo(.caption).padding(.horizontal, 8).frame(height: 22).background(Color.primary.opacity(0.06), in: Capsule())
                            }
                        }
                    }
                    if let lat = a.latitude, let lon = a.longitude {
                        // The place comes from an offline table on this Mac. No map tiles are fetched.
                        Label("\(a.place.map { "Near \($0)" } ?? "Taken at") · \(String(format: "%.3f, %.3f", lat, lon))", systemImage: "mappin.and.ellipse")
                            .typo(.caption).foregroundStyle(.secondary).padding(.top, 2)
                    }
                }
            }

            if !a.reasons.isEmpty {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Text("Why").labelStyle()
                    ForEach(a.reasons, id: \.self) { r in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Circle().fill(Color.secondary.opacity(0.6)).frame(width: 4, height: 4).offset(y: -2)
                            Text(r.hasSuffix(".") ? r : r + ".").typo(.body).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Text("Read with the \(a.engine.lowercased() == "built-in" ? "built-in engine" : a.engine). Nothing left this Mac.")
                        .typo(.caption).foregroundStyle(.tertiary).padding(.top, 2)
                }
            }

            VStack(alignment: .leading, spacing: Theme.Space.s) {
                disclosure("All text Sift read", open: $showText) {
                    let text = a.regions.isEmpty ? a.excerpt : a.regions.map(\.text).joined(separator: "\n")
                    VStack(alignment: .trailing, spacing: Theme.Space.s) {
                        Text(text.isEmpty ? "No text on this one." : text).typo(.was).foregroundStyle(.secondary).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading).lineLimit(60)
                        Button("Copy") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string) }
                            .buttonStyle(QuietButtonStyle()).disabled(text.isEmpty)
                    }
                    .padding(Theme.Space.m)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
                }
                if editable {
                    disclosure("Other names", open: $showOthers) {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(alternatives(a, current: name), id: \.self) { alt in
                                Button { withAnimation(Theme.Motion.glide) { model.setName(alt, for: url) } } label: {
                                    Text(alt).typo(.body).lineLimit(2).multilineTextAlignment(.leading)
                                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).padding(.vertical, 6).contentShape(Rectangle())
                                }
                                .buttonStyle(HoverRowStyle())
                            }
                        }
                    }
                }
            }
        }
    }

    private func alternatives(_ a: Analysis, current: String) -> [String] {
        var out: [String] = []
        for t in ["{who} {what} {date} {amount}", "{date} {who} {what} {amount}", "{who} {what} {date}", "{what} {date}"] {
            var s = model.settings; s.template = t
            let n = Namer.name(for: a, original: url, settings: s)
            if n != current, !out.contains(n) { out.append(n) }
        }
        if !out.contains(url.lastPathComponent), url.lastPathComponent != current { out.append(url.lastPathComponent) }
        return Array(out.prefix(3))
    }

    private func disclosure<C: View>(_ title: String, open: Binding<Bool>, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Button { withAnimation(Theme.Motion.glide) { open.wrappedValue.toggle() } } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right").glyph(.chevron).rotationEffect(.degrees(open.wrappedValue ? 90 : 0)).foregroundStyle(.tertiary)
                    Text(title).typo(.body)
                    Spacer()
                }
                .frame(minHeight: 28).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open.wrappedValue { content().transition(.opacity.combined(with: .move(edge: .top))) }
        }
    }

    private func confidence(_ f: Field, _ a: Analysis, has: Bool) -> Int {
        guard has else { return 0 }
        let c = a.confidence(for: f)
        if c == 0 { return a.evidence.contains { $0.field == f } ? 2 : 1 }
        return c >= 0.8 ? 3 : c >= 0.5 ? 2 : 1
    }

    private func commit() {
        guard let f = editingField else { return }
        withAnimation(Theme.Motion.glide) { model.setField(f, to: draft, for: url) }
        editingField = nil
    }

    private func fieldRow(_ f: Field, _ value: String?, _ a: Analysis, _ editable: Bool) -> some View {
        let color = Theme.color(f)
        let bars = confidence(f, a, has: value != nil)
        let ev = a.evidence.first { $0.field == f }
        let lit = model.hoverField == f
        let others = candidates(f, in: a).prefix(2)
        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: Theme.Radius.line).fill(color).frame(width: 3, height: 9)
                    Text(Theme.label(f)).labelStyle()
                }
                Spacer()
                HStack(spacing: 2) {
                    ForEach(0..<3, id: \.self) { i in
                        RoundedRectangle(cornerRadius: Theme.Radius.line).fill(i < bars ? (bars == 1 ? Theme.warn : color) : Color.primary.opacity(0.12)).frame(width: 4, height: 10)
                    }
                }
                .accessibilityLabel(["Not found", "Low confidence", "Medium confidence", "High confidence"][bars])
            }
            if editingField == f {
                TextField(Theme.label(f), text: $draft)
                    .textFieldStyle(.plain).typo(.body)
                    .padding(.horizontal, 8).frame(height: 28)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous).strokeBorder(Theme.accent, lineWidth: 1.5))
                    .focused($fieldFocus)
                    .onSubmit { commit() }
                    .onExitCommand { editingField = nil }
                Text("Type, or click any text on the page.").typo(.caption).foregroundStyle(.tertiary)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(value ?? "Not found").typo(.body).foregroundStyle(value == nil ? .tertiary : .primary)
                        .contentTransition(f == .amount ? .numericText() : .interpolate)
                    if f == .amount, let ev, let ctx = context(ev, value: value) {
                        Text("· “\(ctx)”").typo(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                if value != nil, !others.isEmpty {
                    Text("also seen: " + others.map(\.text).joined(separator: ", "))
                        .typo(.caption).foregroundStyle(.tertiary).lineLimit(2)
                }
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(color.opacity(lit ? 0.10 : 0), in: RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous))
        .padding(.horizontal, -8).padding(.vertical, -6)
        .contentShape(Rectangle())
        .onHover { h in withAnimation(Theme.Motion.snap) { model.hoverField = h ? f : (model.hoverField == f ? nil : model.hoverField) } }
        .onTapGesture(count: 2) {
            guard editable else { return }
            draft = f == .date ? (a.date.map { Format.date($0, format: "yyyy-MM-dd") } ?? "") : (value ?? "")
            editingField = f; fieldFocus = true
        }
        .onTapGesture {
            if let ev, ev.box != nil {
                page = ev.page
                model.zoomField = model.zoomField == f ? nil : f
            }
        }
        .contextMenu {
            if editable {
                Button("Edit \(Theme.label(f))") { draft = value ?? ""; editingField = f; fieldFocus = true }
                Button("Remove from Name") { model.setField(f, to: nil, for: url) }.disabled(value == nil)
            }
        }
        .help(editable ? "Click to find it on the page. Double-click to change it." : "Click to find it on the page.")
        .accessibilityElement(children: .combine)
    }

    /// The printed label beside a value, e.g. "Total" next to an amount. Only whole words are shown.
    private func context(_ e: Evidence, value: String?) -> String? {
        guard let value else { return nil }
        var t = e.text
        for piece in [value, value.replacingOccurrences(of: ",", with: ""), value.filter { $0.isNumber || $0 == "." || $0 == "," }] where !piece.isEmpty {
            t = t.replacingOccurrences(of: piece, with: " ", options: .caseInsensitive)
        }
        let words: [String] = t.split(whereSeparator: { !$0.isLetter }).map { String($0) }.filter { $0.count >= 2 }
        let hasDigit = t.contains(where: { $0.isNumber })
        guard !words.isEmpty, words.count <= 4, t.count < e.text.count, !hasDigit else { return nil }
        return words.joined(separator: " ")
    }
}

/// A quiet bar waveform of the first minute of a recording.
struct Waveform: View {
    let url: URL
    @State private var bars: [CGFloat] = []

    var body: some View {
        GeometryReader { g in
            HStack(alignment: .center, spacing: 2) {
                ForEach(Array(bars.enumerated()), id: \.offset) { _, b in
                    Capsule().fill(Theme.accent.opacity(0.75)).frame(width: max(1, (g.size.width - CGFloat(bars.count) * 2) / CGFloat(max(bars.count, 1))), height: max(2, b * g.size.height))
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .task(id: url) {
            let loaded = await Task.detached(priority: .userInitiated) { Self.load(url) }.value
            withAnimation(Theme.Motion.glide) { bars = loaded }
        }
        .accessibilityLabel("Waveform")
    }

    nonisolated static func load(_ url: URL, count: Int = 72) -> [CGFloat] {
        guard let file = try? AVAudioFile(forReading: url) else { return [] }
        let format = file.processingFormat
        let frames = AVAudioFrameCount(min(file.length, AVAudioFramePosition(format.sampleRate * 60)))
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames), (try? file.read(into: buffer, frameCount: frames)) != nil,
              let data = buffer.floatChannelData?[0] else { return [] }
        let n = Int(buffer.frameLength), step = max(1, n / count)
        var out: [CGFloat] = []
        for i in stride(from: 0, to: n - step + 1, by: step) {
            var peak: Float = 0
            for j in stride(from: i, to: i + step, by: max(1, step / 64)) { peak = max(peak, abs(data[j])) }
            out.append(CGFloat(peak))
        }
        let top = max(out.max() ?? 1, 0.01)
        return out.prefix(count).map { max(0.04, $0 / top) }
    }
}

struct HoverRowStyle: ButtonStyle {
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Color.primary.opacity(configuration.isPressed ? 0.12 : hover ? 0.06 : 0), in: RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous))
            .onHover { hover = $0 }
    }
}
