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
        var list = Namer.tokens(for: a, original: source, settings: settings) ?? []
        // A name the user typed, or one already on disk: link its words back to fields.
        if list.map(\.text).joined(separator: settings.separator) != stem { list = Namer.tokens(forName: name, analysis: a, settings: settings) }
        let toks = list.enumerated().map { Tok(id: $0.offset, text: $0.element.text, field: $0.element.field) }
        return (toks.isEmpty ? [Tok(id: 0, text: stem, field: nil)] : toks, ext)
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

    private static let pages = NSCache<NSString, NSNumber>()

    /// Called from view bodies: opening a PDF on every render cost milliseconds on the main thread, so the
    /// count is remembered per file version.
    static func pageCount(_ url: URL) -> Int {
        guard url.pathExtension.lowercased() == "pdf" else { return 1 }
        let mtime = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate?.timeIntervalSince1970) ?? 0
        let key = "\(url.path)#\(mtime)" as NSString
        if let n = pages.object(forKey: key) { return n.intValue }
        let n = max(1, PDFDocument(url: url)?.pageCount ?? 1)
        pages.setObject(NSNumber(value: n), forKey: key)
        return n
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
            if let image = image ?? PageRenderer.cached(url, page: 0, maxPixel: max(width, height) * 4) {
                if page {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                        .frame(width: width, height: height, alignment: .top).clipped()
                        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.thumb, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.thumb, style: .continuous).strokeBorder(Color.black.opacity(0.12), lineWidth: 0.5))
                        // The paper casts the shadow. A shadow on the picture itself had each page redrawn on the
                        // CPU, colour-matched, every time a row appeared.
                        .background(RoundedRectangle(cornerRadius: Theme.Radius.thumb, style: .continuous).fill(Theme.paper).shadow(color: .black.opacity(0.08), radius: 1.5, y: 1))
                } else {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).frame(width: width, height: height)
                }
            } else {
                RoundedRectangle(cornerRadius: Theme.Radius.thumb, style: .continuous).fill(Color.primary.opacity(0.06))
                    .overlay(Image(systemName: Theme.symbol(kind)).font(.system(size: width * 0.38)).foregroundStyle(.tertiary))
            }
        }
        .frame(width: width, height: height)
        // A page already rendered is drawn in the first pass above; only a miss costs a task and a second pass.
        .task(id: url) { if PageRenderer.cached(url, page: 0, maxPixel: max(width, height) * 4) == nil { image = await PageRenderer.image(url, maxPixel: max(width, height) * 4) } }
        .accessibilityHidden(true)
    }
}

// MARK: - Token name

/// A proposed name drawn as linked tokens. Each token is tinted on hover and opens a menu of other things Sift read.
/// The words sit exactly where plain text would put them; when the name does not fit, the whole name is
/// shown as one line truncated in the middle.
struct TokenName: View {
    let url: URL
    let name: String
    let analysis: Analysis
    var source: URL? = nil
    var fresh = false
    var interactive = true
    var wraps = false
    var token: Theme.TypoToken = .name
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let parts = Tokenizer.tokens(name: name, source: source ?? url, analysis: analysis, settings: model.settings)
        let ext = parts.ext.isEmpty ? "" : "." + parts.ext
        let sep = model.settings.separator
        Group {
            if wraps {
                FlowLayout(spacing: 0) { tokens(parts.tokens, ext: ext, sep: sep) }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) { tokens(parts.tokens, ext: ext, sep: sep) }
                    Text(name).lineLimit(1).truncationMode(.middle)
                }
            }
        }
        .typo(token)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
    }

    @ViewBuilder private func tokens(_ list: [Tok], ext: String, sep: String) -> some View {
        ForEach(list) { t in
            if t.id > 0 { Text(sep).fixedSize().foregroundStyle(sep == " " ? .primary : .secondary) }
            TokenView(url: url, token: t, suffix: t.id == list.count - 1 ? ext : "", analysis: analysis, fresh: fresh, interactive: interactive && t.field != nil)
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
    @EnvironmentObject private var model: AppModel
    @State private var hover = false
    @State private var shown = false
    @State private var underline = false

    var body: some View {
        let field = token.field ?? .what
        let color = Theme.color(field)
        let lit = token.field != nil && (hover || (model.selection == url && model.hoverField == field))
        // The highlight and underline are drawn outside the text's own bounds, so they never change the spacing.
        let label = (Text(token.text) + Text(suffix).foregroundColor(.secondary))
            .lineLimit(1)
            .fixedSize()
            .background { RoundedRectangle(cornerRadius: Theme.Radius.thumb, style: .continuous).fill(color.opacity(lit ? 0.16 : 0)).padding(.horizontal, -2).padding(.vertical, -1.5) }
            .overlay(alignment: .bottom) { Capsule().fill(color).frame(height: 2).offset(y: 2.5).opacity(underline ? 1 : 0) }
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
                .fixedSize()
            } else { label }
        }
        .contentTransition(.interpolate)
        .onHover { h in
            withAnimation(Theme.Motion.snap) { hover = h }
            if model.selection == url, token.field != nil { model.hoverField = h ? field : nil }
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
        .help(token.field == nil ? token.text : "\(Theme.label(field)): \(token.text)")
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
            Text(text).typo(.caption).foregroundStyle(.secondary)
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

    @MainActor func show(_ list: [URL]) {
        guard let panel = QLPreviewPanel.shared(), !list.isEmpty else { return }
        urls = list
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
    for root in AppModel.shared.folders.map(\.standardizedFileURL) {
        if parent == root { return root.lastPathComponent }
        if parent.path.hasPrefix(root.path + "/") { return root.lastPathComponent + "/" + parent.path.dropFirst(root.path.count + 1) }
    }
    return parent.pathComponents.suffix(2).joined(separator: "/")
}
