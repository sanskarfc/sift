import WidgetKit
import SwiftUI

/// Widgets read `~/Library/Application Support/Sift/shared/widget.json`, written by the app. Sandboxed, read-only.
struct Snapshot: Decodable {
    var filedToday: Int = 0
    var waiting: Int = 0
    var updated: Date = .distantPast

    static var url: URL {
        let home = getpwuid(getuid()).flatMap { String(validatingUTF8: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home).appendingPathComponent("Library/Application Support/Sift/shared/widget.json")
    }

    static func load() -> Snapshot {
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: url), let s = try? d.decode(Snapshot.self, from: data) else { return Snapshot() }
        return s
    }
}

struct TodayEntry: TimelineEntry {
    let date: Date
    let snapshot: Snapshot
}

struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry { TodayEntry(date: .now, snapshot: Snapshot(filedToday: 3, waiting: 1)) }
    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) { completion(TodayEntry(date: .now, snapshot: .load())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        completion(Timeline(entries: [TodayEntry(date: .now, snapshot: .load())], policy: .after(.now.addingTimeInterval(15 * 60))))
    }
}

struct TodayView: View {
    let entry: TodayEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Today").font(.caption).foregroundStyle(.secondary)
            Text("\(entry.snapshot.filedToday) filed").font(.title2.weight(.semibold))
            Text(entry.snapshot.waiting == 0 ? "Inbox empty" : "\(entry.snapshot.waiting) waiting").font(.caption)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(URL(string: "sift://open"))
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "dev.sift.today", provider: TodayProvider()) { TodayView(entry: $0) }
            .configurationDisplayName("Sift Today")
            .description("Files filed today and what's waiting in the Inbox.")
            .supportedFamilies([.systemSmall])
    }
}

@main
struct SiftWidgets: WidgetBundle {
    var body: some Widget { TodayWidget() }
}
