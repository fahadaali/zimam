#if os(iOS)
import Foundation
import SwiftData
import SwiftUI
import WidgetKit
import ZimamKit

/// The Lock Screen widgets: the next task with its time or prayer (rectangular), today's open
/// count in a ring of what is done (circular), and the next task's title above the clock (inline).
/// The views are shared with the watch complications (Glance/GlanceViews.swift).
struct LockScreenWidget: Widget {
    static let kind = ZimamShared.WidgetKind.next

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: LockScreenProvider()) { entry in
            GlanceView(entry: entry)
        }
        .configurationDisplayName("التالي")
        .description("المهمة التالية ووقتها، وعدد مهام اليوم.")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

/// Reads the shared store like the Today widget: an entry now, one at each time the next task
/// changes today, and a new timeline at midnight. The app reloads it after every change.
struct LockScreenProvider: TimelineProvider {
    func placeholder(in context: Context) -> GlanceEntry {
        .placeholder
    }

    func getSnapshot(in context: Context, completion: @escaping (GlanceEntry) -> Void) {
        if context.isPreview {
            completion(.placeholder)
            return
        }
        let now = Date()
        completion(GlanceEntry(date: now, snapshot: Self.loadOrCached(now: now).snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GlanceEntry>) -> Void) {
        let now = Date()
        let loaded = Self.loadOrCached(now: now)
        let snapshot = loaded.snapshot
        let calendar = Calendar.current
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now.addingTimeInterval(3600)
        let timeline = snapshot.timeline(from: now, until: midnight)
        let entries = timeline.dates.map { GlanceEntry(date: $0, snapshot: snapshot) }
        // From the last saved snapshot (the store could not be opened): ask again soon.
        let reload = loaded.isFresh ? timeline.reload : min(timeline.reload, now.addingTimeInterval(Self.retry))
        completion(Timeline(entries: entries, policy: .after(reload)))
    }

    /// How soon a timeline drawn from the last saved snapshot asks for a new one.
    static let retry: TimeInterval = 15 * 60

    private static let cacheKey = "widget.glance.snapshot"

    /// The snapshot read from the store, saved for the times it cannot be read (`isFresh`); or the
    /// last one saved, as it reads today (`GlanceSnapshot.reading(on:)`).
    static func loadOrCached(now: Date) -> (snapshot: GlanceSnapshot, isFresh: Bool) {
        if let snapshot = load(now: now) {
            if let data = try? JSONEncoder().encode(snapshot) {
                ZimamShared.defaults.set(data, forKey: cacheKey)
            }
            return (snapshot, true)
        }
        let today = TodayTasks.todayString(now)
        guard let user = SharedSettings.user() else { return (.signedOut(day: today), false) }
        let cached = ZimamShared.defaults.data(forKey: cacheKey)
            .flatMap { try? JSONDecoder().decode(GlanceSnapshot.self, from: $0) }
        return (cached?.reading(on: today) ?? .empty(day: today, calendar: user.settings.calendar.rawValue), false)
    }

    /// Today's open tasks as the Today screen lists them, with each one's time today: its own
    /// time, or its prayer's time when the place is known. Nil when the store cannot be opened.
    static func load(now: Date) -> GlanceSnapshot? {
        let today = TodayTasks.todayString(now)
        guard let user = SharedSettings.user() else { return .signedOut(day: today) }

        guard let container = ZimamStore.openForWidget() else { return nil }
        let context = ModelContext(container)
        let all = TodayTasks.fetchAll(in: context)
        let open = TodayTasks.open(in: all, today: today)
        let schedule = SharedSettings.prayerSchedule()
        let locale = ZimamLocale.current
        let noon = Calendar.current.startOfDay(for: now).addingTimeInterval(12 * 3600)

        let items = open.map { task in
            let isOverdue = (task.dueDate ?? today) < today
            var time: Date?
            var prayerText: String?
            if let prayer = task.duePrayer {
                prayerText = PrayerPhrase.text(prayer, offsetMinutes: task.duePrayerOffset, locale: locale)
                if !isOverdue {
                    time = schedule?.time(of: prayer, on: noon, offsetMinutes: task.duePrayerOffset ?? 0)
                }
            } else if !isOverdue {
                time = GlanceSnapshot.time(task.dueTime, onDay: today)
            }
            return GlanceSnapshot.Item(id: task.id, title: task.title, prayerText: prayerText, time: time, isOverdue: isOverdue)
        }

        let doneCount = all.filter { $0.parentId == nil && $0.isDone && $0.dueDate == today }.count

        // The tasks above were read through it: kept until they are no longer needed.
        withExtendedLifetime(context) {}
        return GlanceSnapshot(isSignedIn: true, calendar: user.settings.calendar.rawValue, day: today,
                              openCount: open.count, doneCount: doneCount, items: GlanceSnapshot.kept(items))
    }
}
#endif
