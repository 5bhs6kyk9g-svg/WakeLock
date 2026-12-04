// Local storage for Evening reviews (D1 P5 / GUIDANCE §5.15). Same pattern as the existing
// settings (wind-down, sleep target): JSON in UserDefaults.standard of the app. Not the App Group
// (no extension reads it), not iCloud, never sent anywhere. Rules and codec are pure:
// Shared/Core/D2/ProgressEveningReview.swift.
import SwiftUI

@MainActor
final class EveningReviewStore: ObservableObject {
    static let shared = EveningReviewStore()
    static let key = "d2.eveningReviews.v1"

    @Published private(set) var book: EveningReviewBook
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        book = EveningReviewBook.decode(defaults.data(forKey: Self.key))
    }

    func review(for day: DayStamp) -> EveningReview? { book.review(for: day) }

    @discardableResult
    func save(_ review: EveningReview) -> EveningReview? {
        let stored = book.save(review)
        persist()
        return stored
    }

    func delete(day: DayStamp) {
        book.delete(day: day)
        persist()
    }

    func deleteAll() {
        book.deleteAll()
        defaults.removeObject(forKey: Self.key)
    }

    /// Yesterday evening's "one line for tomorrow" (for Today, if it chooses to show it).
    func lineForMorning(of day: DayStamp, calendar: Calendar = .autoupdatingCurrent) -> String? {
        book.lineForMorning(of: day, calendar: calendar)
    }

    private func persist() {
        if book.entries.isEmpty {
            defaults.removeObject(forKey: Self.key)
        } else if let data = book.encoded() {
            defaults.set(data, forKey: Self.key)
        }
    }
}
