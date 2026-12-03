// Optional Apple Health sleep data for bedtime verification (read-only).
// Needs the HealthKit capability (Config/WakeLock.entitlements, off by default). Without it,
// `isAvailable` is false and bedtime falls back to check-ins.
// HealthKit never says whether READ access was denied: no samples can mean "denied" or "no
// data". WakeLock therefore treats "no samples" as no data (bedtime stays unverified unless you
// check in), never as a miss.
import Foundation
import HealthKit

@MainActor
final class HealthSleep: ObservableObject {
    static let shared = HealthSleep()
    private let store = HKHealthStore()
    private let enabledKey = "healthSleep.enabled.v1"

    @Published private(set) var cachedSamples: [(start: Date, end: Date)] = []
    @Published private(set) var lastError: String?
    @Published private(set) var lastFetch: Date?

    var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) && isAvailable }

    /// Health data exists on this device AND the build has the HealthKit entitlement.
    var isAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
            && (Bundle.main.object(forInfoDictionaryKey: "WakeLockAppGroup") != nil)
            && BlockingShared.isProvisioned      // capability build (same entitlements file)
    }

    func setEnabled(_ on: Bool) async {
        guard on else { UserDefaults.standard.set(false, forKey: enabledKey); objectWillChange.send(); return }
        guard isAvailable else { lastError = "This build doesn't have the Health capability. See BLOCKING.md."; return }
        do {
            try await store.requestAuthorization(toShare: [], read: [HKCategoryType(.sleepAnalysis)])
            UserDefaults.standard.set(true, forKey: enabledKey)
            lastError = nil
            await refresh()
        } catch {
            lastError = "Health: \(error.localizedDescription)"
        }
        objectWillChange.send()
    }

    /// In-bed and asleep samples from the last 4 days.
    func refresh() async {
        guard isEnabled else { return }
        let type = HKCategoryType(.sleepAnalysis)
        let pred = HKQuery.predicateForSamples(withStart: Date().addingTimeInterval(-4 * 86_400), end: Date())
        let descriptor = HKSampleQueryDescriptor(predicates: [.categorySample(type: type, predicate: pred)],
                                                 sortDescriptors: [SortDescriptor(\.startDate)])
        do {
            let samples = try await descriptor.result(for: store)
            let awake = HKCategoryValueSleepAnalysis.awake.rawValue
            cachedSamples = samples.filter { $0.value != awake }.map { ($0.startDate, $0.endDate) }
            lastFetch = Date()
            lastError = nil
        } catch {
            lastError = "Health read failed: \(error.localizedDescription)"
        }
    }
}
