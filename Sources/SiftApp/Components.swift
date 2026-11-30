import SwiftUI
import AppKit
import PDFKit
import QuickLookThumbnailing
import Quartz
import UniformTypeIdentifiers
import SiftCore

// MARK: - Name tokens

struct Tok: Identifiable, Hashable {
    let id: Int
    let text: String
    let field: Field?
}

enum Tokenizer {
    /// Splits a proposed name into the parts Sift read, so each word can be linked to its evidence.
    static func tokens(name: String, source: URL, analysis a: Analysis, settings: Settings) -> (tokens: [Tok], ext: String) {
        let ext = (name as NSString).pathExtension
        let stem = (name as NSString).deletingPathExtension
        // The engine knows exactly which word came from which field. Fall back to matching for names the user typed.
        if let exact = Namer.tokens(for: a, original: source, settings: settings), exact.map(\.text).joined(separator: " ") == stem {
            return (exact.map { Tok(id: $0.id, text: $0.text, field: $0.field) }, ext)
        }
        let chars = Array(stem)
        var marks = [Field?](repeating: nil, count: chars.count)

        func mark(_ field: Field, _ candidates: [String]) {
            for c in candidates where c.count >= 2 {
                var from = stem.startIndex
                while let r = stem.range(of: c, options: [.caseInsensitive, .diacriticInsensitive], range: from..<stem.endIndex) {
                    let lo = stem.distance(from: stem.startIndex, to: r.lowerBound), hi = stem.distance(from: stem.startIndex, to: r.upperBound)
                    if hi <= marks.count, marks[lo..<hi].allSatisfy({ $0 == nil }) {
                        for i in lo..<hi { marks[i] = field }
                        return
                    }
                    from = r.upperBound
                }
            }
        }

        if let amount = a.amount { mark(.amount, [amount, amount.replacingOccurrences(of: ",", with: "")]) }
        if let d = a.date {
            mark(.date, [Format.date(d, format: settings.dateFormat) + " " + Format.date(d, format: "HH.mm"), Format.date(d, format: settings.dateFormat),
                         Format.date(d, format: "yyyy-MM-dd"), Format.date(d, format: "yyyy-MM"), Format.date(d, format: "d MMM yyyy"), Format.date(d, format: "yyyy")])
        }
        if let who = a.who {
            let words = who.split(separator: " ").map(String.init)
            var c = [who]
            for n in stride(from: words.count - 1, through: 1, by: -1) { c.append(words.prefix(n).joined(separator: " ").trimmingCharacters(in: .punctuationCharacters)) }
            mark(.who, c.filter { $0.count >= 3 })
        }
        if let place = a.place { mark(.place, [place]) }

        var out: [Tok] = []
        var i = 0
        while i < chars.count {
            var j = i
            while j < chars.count, marks[j] == marks[i] { j += 1 }
            let text = String(chars[i..<j]).trimmingCharacters(in: CharacterSet(charactersIn: " -_,"))
            if !text.isEmpty { out.append(Tok(id: out.count, text: text, field: marks[i] ?? .what)) }
            i = j
        }
        return (out, ext)
    }
}

// MARK: - What else Sift read (for token menus and "also seen")

func candidates(_ field: Field, in a: Analysis) -> [Evidence] {
    let f: Field = field == .kind ? .what : field
    var seen = Set<String>()
    return a.alternatives.filter { $0.field == f && seen.insert($0.text).inserted }
}

// MARK: - Page rendering

enum PageRenderer {
    private static let cache = NSCache<NSString, NSImage>()

    static func pageCount(_ url: URL) -> Int {
        guard url.pathExtension.lowercased() == "pdf", let d = PDFDocument(url: url) else { return 1 }
        return max(1, d.pageCount)
    }

    /// Whether the file shows as a sheet of paper (documents, images) or as its Finder icon.
    static func isPage(_ url: URL) -> Bool {
        guard let t = UTType(filenameExtension: url.pathExtension.lowercased()) else { return false }
        return t.conforms(to: .pdf) || t.conforms(to: .image) || t.conforms(to: .text) || ["doc", "docx", "rtf", "pages"].contains(url.pathExtension.lowercased())
    }

    static func cached(_ url: URL, page: Int, maxPixel: CGFloat) -> NSImage? {
        cache.object(forKey: "\(url.path)#\(page)#\(Int(maxPixel))" as NSString)
    }

    static func image(_ url: URL, page: Int = 0, maxPixel: CGFloat) async -> NSImage? {
        let key = "\(url.path)#\(page)#\(Int(maxPixel))" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let img: NSImage? = await Task.detached(priority: .userInitiated) { () -> NSImage? in
            let ext = url.pathExtension.lowercased()
            if ext == "pdf", let doc = PDFDocument(url: url), let p = doc.page(at: min(page, doc.pageCount - 1)) {
                let b = p.bounds(for: .cropBox)
                let scale = maxPixel / max(b.width, b.height)
                return p.thumbnail(of: CGSize(width: b.width * scale, height: b.height * scale), for: .cropBox)
            }
            if let t = UTType(filenameExtension: ext), t.conforms(to: .image), let src = CGImageSourceCreateWithURL(url as CFURL, nil) {
                let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: maxPixel]
                if let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) { return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)) }
            }
            let req = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: maxPixel / 2, height: maxPixel / 2), scale: 2, representationTypes: isPage(url) ? .thumbnail : .icon)
            if let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { return rep.nsImage }
            return NSWorkspace.shared.icon(forFile: url.path)
        }.value
        if let img { cache.setObject(img, forKey: key) }
        return img
    }
}

/// 34 × 44 page thumbnail used in every list.
struct Thumb: View {
    let url: URL
    var kind: DocKind = .document
    var width: CGFloat = 34
    var height: CGFloat = 44
    @State private var image: NSImage?

    var body: some View {
        let page = PageRenderer.isPage(url)
        ZStack {
            if let image {
                if page {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                        .frame(width: width, height: height, alignment: .top).clipped()
                        .background(Theme.paper)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.thumb, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.thumb, style: .continuous).strokeBorder(Color.black.opacity(0.12), lineWidth: 0.5))
                        .shadow(color: .black.opacity(0.08), radius: 1.5, y: 1)
                } else {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).frame(width: width, height: height)
                }
            } else {
                RoundedRectangle(cornerRadius: Theme.Radius.thumb, style: .continuous).fill(Color.primary.opacity(0.06))
                    .overlay(Image(systemName: Theme.symbol(kind)).font(.system(size: width * 0.38)).foregroundStyle(.tertiary))
            }
        }
        .frame(width: width, height: height)
        .task(id: url) { image = await PageRenderer.image(url, maxPixel: max(width, height) * 4) }
        .accessibilityHidden(true)
    }
}

// MARK: - Token name

/// A proposed name drawn as linked tokens. Each token is tinted on hover and opens a menu of other things Sift read.
struct TokenName: View {
    let url: URL
    let name: String
    let analysis: Analysis
    var source: URL? = nil
    var fresh = false
    var interactive = true
    var wraps = false
    var font: Font = Theme.Typo.name
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let parts = Tokenizer.tokens(name: name, source: source ?? url, analysis: analysis, settings: model.settings)
        let ext = parts.ext.isEmpty ? "" : "." + parts.ext
        Group {
            if wraps {
                FlowLayout(spacing: 0) { tokens(parts.tokens, ext: ext) }
            } else {
                // Linked tokens when they fit; otherwise the plain name, truncated in the middle.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) { tokens(parts.tokens, ext: ext) }
                    Text(name).lineLimit(1).truncationMode(.middle).padding(.horizontal, 2).padding(.vertical, 1.5)
                }
            }
        }
        .font(font)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
    }

    @ViewBuilder private func tokens(_ list: [Tok], ext: String) -> some View {
        ForEach(list) { t in
            TokenView(url: url, token: t, suffix: t.id == list.count - 1 ? ext : "", analysis: analysis, fresh: fresh, interactive: interactive, truncates: false)
        }
    }
}

private struct TokenView: View {
    let url: URL
    let token: Tok
    let suffix: String
    let analysis: Analysis
    let fresh: Bool
    let interactive: Bool
    let truncates: Bool
    @EnvironmentObject private var model: AppModel
    @State private var hover = false
    @State private var shown = false
    @State private var underline = false

    var body: some View {
        let field = token.field ?? .what
        let color = Theme.color(field)
        let lit = hover || (model.selection == url && model.hoverField == field)
        let label = (Text(token.text) + Text(suffix).foregroundColor(.secondary))
            .lineLimit(1)
            .truncationMode(.middle)
            .fixedSize(horizontal: !truncates, vertical: false)
            .padding(.horizontal, 2).padding(.vertical, 1.5)
            .background(color.opacity(lit ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(alignment: .bottom) {
                Capsule().fill(color).frame(height: 2).padding(.horizontal, 2).opacity(underline ? 1 : 0)
            }
            .contentShape(Rectangle())
        Group {
            if interactive {
                Menu {
                    Section(Theme.label(field)) {
                        ForEach(candidates(field, in: analysis), id: \.self) { c in
                            Button(c.text) { model.setField(field, to: c.text, for: url) }
                        }
                    }
                    Divider()
                    Button("Type something else…") { model.editing = url }
                    Button("Remove") { model.setField(field, to: nil, for: url) }
                } label: { label }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
                .fixedSize(horizontal: !truncates, vertical: true)
            } else { label }
        }
        .contentTransition(.interpolate)
        .onHover { h in
            withAnimation(Theme.Motion.snap) { hover = h }
            if model.selection == url { model.hoverField = h ? field : nil }
        }
        .opacity(shown || !fresh ? 1 : 0)
        .offset(y: shown || !fresh ? 0 : 8)
        .blur(radius: shown || !fresh ? 0 : 4)
        .onAppear {
            guard fresh, !shown else { return }
            if Theme.Motion.reduced { shown = true; return }
            withAnimation(Theme.Motion.glide.delay(0.12 + Double(token.id) * 0.045)) { shown = true; underline = true }
            withAnimation(.easeOut(duration: 0.3).delay(0.85 + Double(token.id) * 0.045)) { underline = false }
        }
        .help("\(Theme.label(field)): \(token.text)")
    }
}

/// Wrapping row layout for tokens and chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 4
    var lineSpacing: CGFloat = 2

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let a = arrange(width: bounds.width, subviews: subviews)
        for (i, p) in a.points.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (points: [CGPoint], size: CGSize) {
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        var points: [CGPoint] = []
        for s in subviews {
            let size = s.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width { x = 0; y += row + lineSpacing; row = 0 }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            row = max(row, size.height)
            widest = max(widest, x - spacing)
        }
        return (points, CGSize(width: min(widest, width), height: y + row))
    }
}

/// Small amber chip that states the doubt.
struct DoubtChip: View {
    let text: String
    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(Theme.warn).frame(width: 6, height: 6)
            Text(text).font(Theme.Typo.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 7).frame(height: 20)
        .background(Theme.warn.opacity(0.12), in: Capsule())
        .fixedSize()
        .accessibilityLabel("Needs a look: \(text)")
    }
}

// MARK: - Quick Look

final class QuickLook: NSObject, QLPreviewPanelDataSource {
    static let shared = QuickLook()
    private var urls: [URL] = []

    @MainActor func toggle(_ url: URL) {
        guard let panel = QLPreviewPanel.shared() else { return }
        if panel.isVisible, urls == [url] { panel.orderOut(nil); return }
        urls = [url]
        panel.dataSource = self
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { urls.count }
    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! { urls[index] as NSURL }
}

extension Date {
    var relative: String {
        let f = RelativeDateTimeFormatter(); f.unitsStyle = .abbreviated
        let s = Date().timeIntervalSince(self)
        return s < 60 ? "just now" : f.localizedString(for: self, relativeTo: Date())
    }
}

func tildePath(_ url: URL) -> String { (url.path as NSString).abbreviatingWithTildeInPath }

/// "Downloads/Finance" style location for a file, relative to the folder Sift sorts.
@MainActor func shortLocation(_ url: URL) -> String {
    let parent = url.deletingLastPathComponent().standardizedFileURL
    if AppModel.shared.folders.contains(where: { $0.standardizedFileURL == parent }) { return parent.lastPathComponent }
    return parent.pathComponents.suffix(2).joined(separator: "/")
}
