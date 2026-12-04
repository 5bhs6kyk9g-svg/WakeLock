// SAMPLE data for the Today previews: the GLOSSARY canonical day (Tue 8 Dec 2026). Every preview
// is labelled SAMPLE; nothing here is used outside DEBUG previews.
#if DEBUG
import SwiftUI

enum TodaySample: String, CaseIterable, Identifiable {
    case free1a, morning1b, windDown1c, lightsOut1d, lightsOutUnconfirmed1db
    case committed1e, lockedIn1f, creator1g, largeText1h, se1i

    var id: String { rawValue }

    var title: String {
        switch self {
        case .free1a: return "1a · 2:30 PM free"
        case .morning1b: return "1b · 4:03 AM morning"
        case .windDown1c: return "1c · 7:05 PM wind down"
        case .lightsOut1d: return "1d · 7:30 PM lights out · test confirmed"
        case .lightsOutUnconfirmed1db: return "1d-b · 7:30 PM lights out · test not confirmed"
        case .committed1e: return "1e · 4:45 AM Deep Work Committed (flag)"
        case .lockedIn1f: return "1f · 4:45 AM Locked In (flag)"
        case .creator1g: return "1g · 6:05 AM Creator window (flag)"
        case .largeText1h: return "1h · large text / VoiceOver list"
        case .se1i: return "1i · SE 375"
        }
    }

    static var calendar: Calendar { Calendar.autoupdatingCurrent }

    static func at(_ h: Int, _ m: Int, day: Int = 8) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m)) ?? Date()
    }

    private var now: Date {
        switch self {
        case .free1a, .largeText1h, .se1i: return Self.at(14, 30)
        case .morning1b: return Self.at(4, 3)
        case .windDown1c: return Self.at(19, 5)
        case .lightsOut1d, .lightsOutUnconfirmed1db: return Self.at(19, 30)
        case .committed1e, .lockedIn1f: return Self.at(4, 45)
        case .creator1g: return Self.at(6, 5)
        }
    }

    private var flags: TodayFeatureFlags {
        switch self {
        case .committed1e, .lockedIn1f, .creator1g:
            return TodayFeatureFlags(focusCommitments: true, creatorWindows: true, dailyPhilosophy: true)
        default:
            // The quick action is shown in the free samples to match Figma; it needs the flag.
            return TodayFeatureFlags(focusCommitments: self == .free1a || self == .se1i || self == .largeText1h,
                                     creatorWindows: false, dailyPhilosophy: true)
        }
    }

    private var items: [TodayItem] {
        let n = now
        func st(_ start: Date, _ end: Date) -> DialItemStatus { end <= n ? .kept : (start <= n ? .active : .upcoming) }
        let deepStrict: Strictness = self == .lockedIn1f ? .lockedIn : .committed
        return [
            TodayItem(id: "wake", title: "Wake", kind: .wake, start: Self.at(4, 0), end: Self.at(4, 15),
                      status: self == .morning1b ? .kept : st(Self.at(4, 0), Self.at(4, 15))),
            TodayItem(id: "desk", title: "Desk Lock", kind: .desk, start: Self.at(4, 10), end: Self.at(4, 15),
                      status: st(Self.at(4, 10), Self.at(4, 15)), detail: "Studio · confirm on your Mac"),
            TodayItem(id: "deep", title: "Deep Work", kind: .focus, start: Self.at(4, 10), end: Self.at(6, 0),
                      strictness: deepStrict, status: st(Self.at(4, 10), Self.at(6, 0))),
            TodayItem(id: "creator1", title: "Creator window", kind: .creator, start: Self.at(6, 0), end: Self.at(6, 15),
                      status: st(Self.at(6, 0), Self.at(6, 15)), detail: "Instagram · TikTok"),
            TodayItem(id: "gym", title: "Gym", kind: .custom, start: Self.at(6, 30), end: Self.at(7, 30),
                      status: st(Self.at(6, 30), Self.at(7, 30))),
            TodayItem(id: "work", title: "Work", kind: .focus, start: Self.at(9, 0), end: Self.at(13, 0),
                      strictness: .committed, status: st(Self.at(9, 0), Self.at(13, 0))),
            TodayItem(id: "creator2", title: "Creator window", kind: .creator, start: Self.at(11, 0), end: Self.at(11, 15),
                      status: st(Self.at(11, 0), Self.at(11, 15)), parentID: "work"),
            TodayItem(id: "review", title: "Evening review", kind: .review, start: Self.at(18, 45), end: Self.at(18, 55),
                      status: st(Self.at(18, 45), Self.at(18, 55)), detail: TodayResolver.reviewLine),
            TodayItem(id: "deskTomorrow", title: "Desk Lock", kind: .desk, start: Self.at(4, 10, day: 9),
                      end: Self.at(4, 15, day: 9), detail: "Studio · first commitment"),
        ]
    }

    var input: TodayScreenInputs {
        let today = TodayInputs(now: now, calendar: Self.calendar, clockStyle: .twelveHour, items: items,
                                alarm: .armed(next: Self.at(4, 0, day: 9)), blocking: .on, mac: .paired,
                                night: NightWindow(windDownStart: Self.at(19, 0), bedtime: Self.at(19, 30),
                                                   wake: Self.at(4, 0, day: 9)),
                                wristConfirmed: self == .lightsOut1d)
        return TodayScreenInputs(today: today, flags: flags,
                                 morningEndedAt: self == .morning1b ? Self.at(4, 2) : nil,
                                 wristConfirmedAt: self == .lightsOut1d ? Self.at(20, 0, day: 7) : nil,
                                 kept: TodayKeptCount(kept: 5, total: 5),
                                 canAdjustTonight: self == .windDown1c)
    }

    var nav: NavState {
        switch self {
        case .lightsOut1d, .lightsOutUnconfirmed1db: return NavPolicy.resolve(NavInputs(sleepPhase: .lightsOut))
        case .windDown1c: return NavPolicy.resolve(NavInputs(sleepPhase: .windDown))
        case .committed1e: return NavPolicy.resolve(NavInputs(focus: .committed))
        case .lockedIn1f: return NavPolicy.resolve(NavInputs(focus: .lockedIn))
        case .creator1g: return NavPolicy.resolve(NavInputs(creatorWindowOpen: true))
        default: return NavPolicy.resolve(NavInputs())
        }
    }
}

/// A Today sample with a visible SAMPLE label (sample data is never shown unlabelled).
struct TodaySamplePreview: View {
    let sample: TodaySample

    var body: some View {
        let input = sample.input
        TodayScreenView(input: input, model: TodayScreenResolver.resolve(input), nav: sample.nav,
                        forceList: sample == .largeText1h ? true : nil)
            .overlay(alignment: .top) {
                LIStatusChip("SAMPLE", tone: .warning)
                    .padding(.top, LI.Space.s4)
                    .allowsHitTesting(false)
            }
            .environment(\.dynamicTypeSize, sample == .largeText1h ? .accessibility2 : .large)
    }
}

#Preview("1a · free · SAMPLE") { TodaySamplePreview(sample: .free1a) }
#Preview("1b · morning · SAMPLE") { TodaySamplePreview(sample: .morning1b) }
#Preview("1c · wind down · SAMPLE") { TodaySamplePreview(sample: .windDown1c) }
#Preview("1d · lights out · SAMPLE") { TodaySamplePreview(sample: .lightsOut1d) }
#Preview("1d-b · test not confirmed · SAMPLE") { TodaySamplePreview(sample: .lightsOutUnconfirmed1db) }
#Preview("1e · Committed (flag) · SAMPLE") { TodaySamplePreview(sample: .committed1e) }
#Preview("1f · Locked In (flag) · SAMPLE") { TodaySamplePreview(sample: .lockedIn1f) }
#Preview("1g · Creator window (flag) · SAMPLE") { TodaySamplePreview(sample: .creator1g) }
#Preview("1h · large text · SAMPLE") { TodaySamplePreview(sample: .largeText1h) }
#Preview("1i · SE 375 · SAMPLE", traits: .fixedLayout(width: 375, height: 667)) { TodaySamplePreview(sample: .se1i) }
#endif
