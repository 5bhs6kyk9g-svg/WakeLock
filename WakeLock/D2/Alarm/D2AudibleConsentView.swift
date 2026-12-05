// Direction 2 · Alarm: the audible-fallback consent step (DECISIONS #12; behind
// UIFlags.audibleFallbackConsent). Copy v1 = docs/validation/ALARM_ENGINE_VALIDATION.md §0.2
// (`AudibleConsentCopy`, version == AudibleFallbackConsent.currentCopyVersion), without the
// sentence pending device test V4 step 6. Explicit authorise / decline; nothing is defaulted.
// Records with the EXISTING `AlarmEngine.recordAudibleFallbackConsent(granted:source:)`, which
// stores the copy version and re-arms future mornings (a ringing morning is never touched).
import SwiftUI

struct D2AudibleConsentView: View {
    /// `.onboarding` from setup, `.settings` from an alarm's Sound settings.
    let source: AudibleFallbackConsent.Source
    /// Called after the person answered (or closed without answering: nothing is recorded).
    let onDone: () -> Void

    @EnvironmentObject private var engine: AlarmEngine
    @State private var answered: Bool?

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: LI.Space.s16) {
                    Text("Sound backup · v\(AudibleConsentCopy.version)").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                        .padding(.top, LI.Space.s32)
                        .accessibilityHidden(true)
                    Text(AudibleConsentCopy.title).liFont(.titleL).foregroundStyle(LI.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(AudibleConsentCopy.intro).liFont(.body).foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(AudibleConsentCopy.ifYouAllow).liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
                    VStack(alignment: .leading, spacing: LI.Space.s12) {
                        ForEach(AudibleConsentCopy.points, id: \.self) { p in
                            HStack(alignment: .firstTextBaseline, spacing: LI.Space.s8) {
                                Text("·").liFont(.body).foregroundStyle(LI.Colors.textSecondary).accessibilityHidden(true)
                                Text(p).liFont(.callout).foregroundStyle(LI.Colors.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    D2Notice(tone: .info, title: "Who will hear it", text: AudibleConsentCopy.whoHears)
                    Text(AudibleConsentCopy.changeLater).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                    if let answered {
                        D2Notice(tone: answered ? .info : .warning, title: nil,
                                 text: answered ? AudibleConsentCopy.afterAllow : AudibleConsentCopy.afterDecline)
                    }
                }
                .padding(.horizontal, LI.Space.margin)
                .padding(.bottom, LI.Space.s24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: LI.Space.s8) {
                if !UIFlags.audibleFallbackConsent {
                    // Not validated yet (device tests V1–V12): never recordable from this build.
                    Text("Sound backup isn't available yet.").liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                    LIButton("Close", variant: .secondary, action: onDone)
                } else if answered == nil {
                    LIButton(AudibleConsentCopy.allow, variant: .primary) { record(true) }
                    LIButton(AudibleConsentCopy.decline, variant: .secondary) { record(false) }
                    LITextButton("Decide later", action: onDone)
                        .accessibilityHint("Nothing is recorded. Your alarms stay as they are.")
                } else {
                    LIButton("Done", variant: .primary, action: onDone)
                }
            }
            .padding(.horizontal, LI.Space.s20)
            .padding(.bottom, LI.Space.s8)
            .background(LI.Colors.bg)
        }
        .liScreen()
    }

    private func record(_ granted: Bool) {
        guard UIFlags.audibleFallbackConsent, answered == nil else { return }
        engine.recordAudibleFallbackConsent(granted: granted, source: source)
        answered = granted
    }
}
