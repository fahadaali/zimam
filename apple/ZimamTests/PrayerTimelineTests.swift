import Foundation
import Testing
import WidgetKit
import ZimamKit
@testable import Zimam

/// The prayer widget's timeline: every minute near each adhan only for the line above the Lock
/// Screen clock, which shows whole minutes; the other sizes count down with the system's timer
/// and need the changes alone.
@MainActor
struct PrayerTimelineTests {
    let now = Date(timeIntervalSince1970: 1_791_882_000)
    let mecca = PrayerPlace(latitude: 21.4225, longitude: 39.8262, method: .ummAlQura, madhab: .shafi, name: "مكة المكرمة")

    @Test func withoutMinutesKeepsEveryChangeAndFarFewerEntries() {
        let full = PrayerEntry.timeline(place: mecca, now: now)
        let changes = PrayerEntry.timeline(place: mecca, now: now, everyMinute: false)
        #expect(changes.entries.count < 20)
        #expect(full.entries.count > changes.entries.count * 10)
        // The same moments of change, each with a prayer to show.
        let fullDates = Set(full.entries.map(\.date))
        #expect(changes.entries.allSatisfy { fullDates.contains($0.date) && $0.state != nil })
    }
}
