import SwiftUI
import AppKit

// Pieces every pane shares, so Review, Cleanup, Tidy, Duplicates and the Inbox are one design
// rather than five that resemble each other. DESIGN.md 3 (Layout) and 4.0 (Pane anatomy).

extension Theme {
    enum Layout {
        /// Reading column for panes that are a single list or a conversation (History, Duplicates, Rules, Ask, Tidy).
        static let column: CGFloat = 760
        /// Widest a list of file rows gets (Review, Cleanup, Inbox), so a name and its folder stay in one glance on a wide window.
        static let list: CGFloat = 960
        /// Window content margin.
        static let margin: CGFloat = Space.xl
        /// Bottom action bar and top shelf.
        static let bar: CGFloat = 64
        /// Width of result cards and sheets' inner cards.
        static let card: CGFloat = 420
    }
}

extension View {
    /// Centres content in the reading column.
    /// Centres a list of rows, its shelf or its action bar in the list column.
    func listColumn() -> some View { frame(maxWidth: Theme.Layout.list, alignment: .leading).frame(maxWidth: .infinity) }

    func readingColumn(alignment: Alignment = .leading) -> some View {
        frame(maxWidth: Theme.Layout.column, alignment: alignment).frame(maxWidth: .infinity)
    }

    /// The material behind bars that content scrolls under. Solid with Reduce Transparency.
    func barBackground(edge: VerticalEdge) -> some View {
        modifier(SurfaceModifier(kind: .bar, shape: Rectangle(), stroke: false))
            .overlay(alignment: edge == .top ? .top : .bottom) { Theme.hairline.frame(height: 0.5) }
    }
}

// MARK: - Action bar

/// The bar at the bottom of every pane that moves files: what will happen on the left, the one primary action on the right.
struct ActionBar<Leading: View, Trailing: View>: View {
    /// The bar spans the pane; its contents line up with the pane's column.
    var column: CGFloat = Theme.Layout.list
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            leading
            Spacer(minLength: Theme.Space.m)
            trailing
        }
        .padding(.horizontal, Theme.Layout.margin)
        .frame(minHeight: Theme.Layout.bar)
        .frame(maxWidth: column, alignment: .leading)
        .frame(maxWidth: .infinity)
        .barBackground(edge: .top)
        // Drawn over the list, read after it: VoiceOver meets the files before the button that moves them.
        .accessibilityElement(children: .contain)
        .accessibilitySortPriority(-1)
    }
}

/// Left side of an action bar: what is selected, and the promise underneath it.
struct BarStatus: View {
    let title: String
    var detail: String = L("Nothing has moved yet.")

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).typo(.name).monospacedDigit().contentTransition(.numericText()).lineLimit(1)
            Text(detail).typo(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Left side of an action bar right after something moved while there is still work in the pane:
/// the outcome and its Undo, in place, so the list never gives way to a card that has to be dismissed.
struct BarOutcome: View {
    let text: String
    var detail: String? = nil
    var undo: (() -> Void)? = nil
    var reveal: URL? = nil
    var dismiss: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent).typo(.heading).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(text).typo(.name).monospacedDigit().lineLimit(1)
                if let detail, !detail.isEmpty { Text(detail).typo(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            .accessibilityElement(children: .combine)
            if let undo { Button(L("Undo"), action: undo).buttonStyle(QuietButtonStyle()).padding(.leading, Theme.Space.xs) }
            if let reveal { Button(L("Show in Finder")) { NSWorkspace.shared.open(reveal) }.buttonStyle(QuietButtonStyle()) }
            if let dismiss { IconButton(symbol: "xmark", help: L("Dismiss"), action: dismiss) }
        }
        .transition(.opacity.combined(with: .offset(y: 6)))
    }
}

// MARK: - Outcome card

/// What happened, when nothing is left to do in the pane: one big number, one sentence, Undo and Done.
struct OutcomeCard: View {
    /// A number that counts up, or text that appears whole (a size).
    var count: Int? = nil
    var number: String? = nil
    let headline: String
    var detail: String? = nil
    var note: String? = nil
    var failures: [String] = []
    var failureNoun = "file"
    var retry: (() -> Void)? = nil
    var undo: (() -> Void)? = nil
    var reveal: URL? = nil
    let done: () -> Void
    @State private var shown = 0

    var body: some View {
        VStack(spacing: Theme.Space.l) {
            VStack(spacing: Theme.Space.s) {
                if let count { Text("\(shown)").typo(.bigNumber).contentTransition(.numericText(value: Double(shown))).accessibilityLabel("\(count)") }
                else if let number { Text(number).typo(.bigNumber) }
                Text(headline).typo(.heading).padding(.bottom, Theme.Space.xs)
                if let detail, !detail.isEmpty { Text(detail).typo(.body).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                if let note, !note.isEmpty { Text(note).typo(.caption).foregroundStyle(.tertiary).multilineTextAlignment(.center) }
            }
            if !failures.isEmpty { FailureList(failures: failures, noun: failureNoun, retry: retry) }
            HStack(spacing: Theme.Space.s) {
                if let undo { Button(L("Undo"), action: undo).buttonStyle(QuietButtonStyle()) }
                if let reveal { Button(L("Show in Finder")) { NSWorkspace.shared.open(reveal) }.buttonStyle(QuietButtonStyle()) }
                Button(L("Done"), action: done).buttonStyle(PrimaryButtonStyle()).keyboardShortcut(.defaultAction)
            }
        }
        .padding(Theme.Space.xxl)
        .frame(width: Theme.Layout.card)
        .surface(.card, radius: Theme.Radius.sheet)
        .cardShadow()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            guard let count else { return }
            if Theme.Motion.reduced { shown = count; return }
            shown = 0
            withAnimation(.easeOut(duration: 0.6).delay(0.15)) { shown = count }
        }
    }
}

/// What could not be moved, said the same way everywhere.
struct FailureList: View {
    let failures: [String]
    var noun = "file"
    var retry: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Label(L("%@ could not be moved.", countText(failures.count, noun)), systemImage: "exclamationmark.triangle.fill").typo(.name).foregroundStyle(Theme.warn)
            ForEach(failures.prefix(4), id: \.self) { Text($0).typo(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle) }
            if failures.count > 4 { Text(L("and %d more", failures.count - 4)).typo(.caption).foregroundStyle(.tertiary) }
            if let retry { Button(L("Try Again"), action: retry).buttonStyle(QuietButtonStyle()).padding(.top, Theme.Space.xs) }
        }
        .padding(Theme.Space.m).frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.warn.opacity(0.10), in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
    }
}

// MARK: - Loading

/// Rows standing in for a list Sift is still putting together. It promises rows, not sections or counts it does not know yet.
struct SkeletonRows: View {
    var count = 6
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<count, id: \.self) { i in
                HStack(spacing: Theme.Space.m) {
                    RoundedRectangle(cornerRadius: Theme.Radius.thumb, style: .continuous).fill(Color.primary.opacity(0.07)).frame(width: 34, height: 44)
                    VStack(alignment: .leading, spacing: 7) {
                        Capsule().fill(Color.primary.opacity(0.09)).frame(width: [260, 200, 300, 180, 240, 220][i % 6], height: 9)
                        Capsule().fill(Color.primary.opacity(0.05)).frame(width: [140, 170, 120, 150, 110, 160][i % 6], height: 7)
                    }
                    Spacer()
                }
                .padding(.horizontal, Theme.Space.m).padding(.vertical, Theme.Space.s)
                .opacity(1 - Double(i) * 0.14)
            }
        }
        .modifier(Shimmer())
        .padding(.horizontal, Theme.Space.m).padding(.top, Theme.Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .ignore).accessibilityLabel(label)
    }
}

/// Toolbar note while a pane looks again: text only, because the sidebar row already carries the one spinner.
struct LookingNote: View {
    let text: String
    var body: some View {
        Text(text).typo(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            .transition(.opacity)
    }
}
