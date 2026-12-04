// Full path questions: B1 Working toward (52:461), B2 Biggest distraction (52:519), B4 Sleep
// target (52:646), B5 Work begins + Desk Lock (52:699), B6 Your answers, added up (52:1974),
// B7 Distracting apps (52:2021), B8 Social, professionally (52:2076), B9 Strictness (52:2128),
// B11 Contract (53:1917). One question per screen, defaults already chosen.
import SwiftUI
import FamilyControls

extension D2OnboardingView {
    // MARK: B1

    var goalStep: some View {
        VStack(alignment: .leading, spacing: LI.Space.s24) {
            D2OBTitle(eyebrow: "Your day", title: "What are you working toward?",
                      detail: "It goes into your contract. Nothing else uses it.")
            D2OBChoiceList(options: OnboardingAnswers.Goal.allCases.map { (value: $0, title: $0.title, detail: String?.none) },
                           selection: $answers.goal)
        }
    }

    // MARK: B2

    var distractionStep: some View {
        VStack(alignment: .leading, spacing: LI.Space.s24) {
            D2OBTitle(eyebrow: "Distractions", title: "What takes the time you'd rather spend elsewhere?")
            D2OBChoiceList(options: OnboardingAnswers.Distraction.allCases.map { (value: $0, title: $0.title, detail: String?.none) },
                           selection: $answers.distraction)
            Text("About how long a day?")
                .liFont(.labelCaps)
                .foregroundStyle(LI.Colors.textSecondary)
            LISegmented(OnboardingAnswers.distractionMinuteOptions.prefix(4).map { (value: $0, title: D2Format.duration(minutes: $0)) },
                        selection: $answers.distractionMinutesPerDay)
            Text("Your own estimate. WakeLock doesn't read your Screen Time.")
                .liFont(.caption)
                .foregroundStyle(LI.Colors.textTertiary)
        }
    }

    // MARK: B4

    var sleepTargetStep: some View {
        VStack(alignment: .leading, spacing: LI.Space.s24) {
            D2OBTitle(eyebrow: "Sleep", title: "How long do you want in bed?",
                      detail: "Bedtime follows from your wake time.")
            HStack {
                Button { answers.sleepTargetMinutes = SleepTarget(minutes: answers.sleepTargetMinutes - SleepTarget.stepMinutes).minutes } label: {
                    Image(systemName: "minus").frame(width: LI.Space.hit, height: LI.Space.hit)
                }
                .accessibilityLabel("Fifteen minutes less")
                Spacer()
                Text(D2Format.duration(minutes: answers.sleepTargetMinutes))
                    .liFont(.numeralsL)
                    .foregroundStyle(LI.Colors.textPrimary)
                    .accessibilityHidden(true)
                Spacer()
                Button { answers.sleepTargetMinutes = SleepTarget(minutes: answers.sleepTargetMinutes + SleepTarget.stepMinutes).minutes } label: {
                    Image(systemName: "plus").frame(width: LI.Space.hit, height: LI.Space.hit)
                }
                .accessibilityLabel("Fifteen minutes more")
            }
            .buttonStyle(LIButtonStyle(variant: .secondary))
            .accessibilityElement(children: .ignore)
            .accessibilityAdjustableAction { dir in
                let step = dir == .increment ? SleepTarget.stepMinutes : -SleepTarget.stepMinutes
                answers.sleepTargetMinutes = SleepTarget(minutes: answers.sleepTargetMinutes + step).minutes
            }
            .accessibilityLabel("Time in bed, \(D2Format.duration(minutes: answers.sleepTargetMinutes))")
            D2OBInfoLine(icon: .moon,
                         text: "Lights out at \(D2Format.time(minuteOfDay: answers.bedtimeMinute, style: clockStyle)), wind down 30 min before. This is a sleep opportunity: WakeLock doesn't know whether you sleep.")
            Toggle("Wind-down reminder", isOn: $answers.windDownReminders)
                .toggleStyle(LIToggleStyle())
            if !SleepTarget.isHealthy(answers.sleepTargetMinutes) {
                Text("Most adults need 7–9 h.")
                    .liFont(.caption)
                    .foregroundStyle(LI.Colors.textTertiary)
            }
        }
    }

    // MARK: B5

    var workStartStep: some View {
        VStack(alignment: .leading, spacing: LI.Space.s24) {
            D2OBTitle(eyebrow: "Work", title: "When does work begin?")
            DatePicker("Work begins", selection: workDateBinding, displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: LI.Radius.lg, style: .continuous).fill(LI.Colors.surface1))
            if features.macPaired {
                Toggle(isOn: $answers.deskLock) {
                    VStack(alignment: .leading, spacing: LI.Space.s4) {
                        Text("Desk Lock at this time").liFont(.headline)
                        Text("An alarm that only the code on your Mac ends, so you start at your desk.")
                            .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                    }
                }
                .toggleStyle(LIToggleStyle())
            } else {
                D2OBInfoLine(icon: .desk,
                             text: "Desk Lock needs your Mac. Pair it later in Settings › Desk Lock, then add it in Plan.")
            }
        }
    }

    var workDateBinding: Binding<Date> {
        Binding(get: { WakeSchedule.referenceDate(hour: answers.workStartMinute / 60, minute: answers.workStartMinute % 60) },
                set: { d in
                    let c = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: d)
                    answers.workStartMinute = (c.hour ?? 9) * 60 + (c.minute ?? 0)
                })
    }

    // MARK: B6

    var answersStep: some View {
        let t = DistractionTally(answers: answers)
        return VStack(alignment: .leading, spacing: LI.Space.s24) {
            D2OBTitle(eyebrow: "Your answers, added up", title: "\(D2Format.duration(minutes: t.perYearMinutes)) a year.")
            VStack(alignment: .leading, spacing: LI.Space.s8) {
                Text("\(answers.distraction.title), \(D2Format.duration(minutes: t.perDayMinutes)) a day")
                    .liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
                Text(t.weekLine).liFont(.body).monospacedDigit().foregroundStyle(LI.Colors.textSecondary)
                Text("\(D2Format.duration(minutes: t.perWeekMinutes)) × 52 = \(t.yearLine)")
                    .liFont(.body).monospacedDigit().foregroundStyle(LI.Colors.textSecondary)
            }
            .accessibilityElement(children: .combine)
            Text("That's time you could give to: \(answers.goal.title.lowercased()).")
                .liFont(.callout)
                .foregroundStyle(LI.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(DistractionTally.footnote)
                .liFont(.caption)
                .foregroundStyle(LI.Colors.textTertiary)
        }
    }

    // MARK: B7 (only when Screen Time blocking is available in this build)

    var distractingAppsStep: some View {
        let blocking = BlockingManager.shared
        return VStack(alignment: .leading, spacing: LI.Space.s24) {
            D2OBTitle(eyebrow: "Distractions", title: "Pause the apps you choose at bedtime?",
                      detail: "Apple's Screen Time shows the list. WakeLock never sees which apps you pick.")
            Toggle("Pause at bedtime", isOn: $answers.bedtimeBlocking)
                .toggleStyle(LIToggleStyle())
            if answers.bedtimeBlocking {
                LIButton(blocking.hasSelection ? "Change apps" : "Choose apps", icon: .shield, variant: .secondary) {
                    if blocking.isAuthorized {
                        pickingApps = true
                    } else {
                        Task {
                            await blocking.requestAuthorization()
                            if blocking.isAuthorized { pickingApps = true }
                        }
                    }
                }
                if let error = blocking.lastError {
                    Text(error).liFont(.caption).foregroundStyle(LI.Colors.warning)
                }
                Text("Blocking can be removed in Settings › Screen Time. Emergency unlock stays in Settings › Distraction blocking.")
                    .liFont(.caption)
                    .foregroundStyle(LI.Colors.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .familyActivityPicker(isPresented: $pickingApps,
                              selection: Binding(get: { blocking.selection }, set: { blocking.saveSelection($0) }))
    }

    // MARK: B8 (UIFlags.creatorWindows only)

    var creatorStep: some View {
        VStack(alignment: .leading, spacing: LI.Space.s24) {
            D2OBTitle(eyebrow: "Social, professionally", title: "Do you post for work?",
                      detail: "A Creator window gives you 15 minutes to publish, then it closes.")
            Toggle("Add a Creator window", isOn: $answers.creatorWindow)
                .toggleStyle(LIToggleStyle())
        }
    }

    // MARK: B9 (UIFlags.focusCommitments only) — GLOSSARY "Strictness — ending early"

    var strictnessStep: some View {
        VStack(alignment: .leading, spacing: LI.Space.s24) {
            D2OBTitle(eyebrow: "Strictness", title: "How hard should it be to end a focus block early?",
                      detail: "You choose per commitment. This is the default.")
            D2OBChoiceList(options: Strictness.allCases.map { (value: $0, title: $0.title, detail: Optional(OnboardingCopy.strictnessRule($0))) },
                           selection: $answers.strictness)
            D2OBInfoLine(icon: .emergency, text: OnboardingCopy.strictnessEmergency)
            Text(OnboardingCopy.strictnessHonesty)
                .liFont(.caption)
                .foregroundStyle(LI.Colors.textTertiary)
        }
    }

    // MARK: B11 Contract

    var contractText: String {
        let wake = wakeText
        let bed = D2Format.time(minuteOfDay: answers.bedtimeMinute, style: clockStyle)
        return "I'll be in bed by \(bed) and up at \(wake), so I can \(answers.goal.contractClause)."
    }

    var contractStep: some View {
        VStack(alignment: .leading, spacing: LI.Space.s24) {
            D2OBTitle(eyebrow: "Contract with your future self", title: contractText)
            D2OBSignaturePad(signed: $contractSigned)
            Text("A signature here doesn't enforce anything. The alarm does. It's a promise you can see.")
                .liFont(.caption)
                .foregroundStyle(LI.Colors.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// B11 signature: draw with a finger, or (VoiceOver / Switch Control) "Sign by typing your name".
/// Nothing is stored except the fact and date of signing.
struct D2OBSignaturePad: View {
    @Binding var signed: Bool
    @State private var strokes: [[CGPoint]] = []
    @State private var typing = false
    @State private var name = ""
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    var body: some View {
        VStack(alignment: .leading, spacing: LI.Space.s8) {
            if typing || voiceOver {
                TextField("Type your name", text: $name)
                    .textContentType(.name)
                    .liFont(.editorial)
                    .padding(LI.Space.s16)
                    .background(RoundedRectangle(cornerRadius: LI.Radius.md).fill(LI.Colors.surface1))
                    .onChange(of: name) { _, n in signed = !n.trimmingCharacters(in: .whitespaces).isEmpty }
            } else {
                Canvas { ctx, _ in
                    for s in strokes where s.count > 1 {
                        var p = Path()
                        p.addLines(s)
                        ctx.stroke(p, with: .color(LI.Colors.textPrimary), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    }
                }
                .frame(height: 140)
                .background(RoundedRectangle(cornerRadius: LI.Radius.md).fill(LI.Colors.surface1))
                .overlay(alignment: .bottomLeading) {
                    Rectangle().fill(LI.Colors.borderStrong).frame(height: LI.Stroke.hairline)
                        .padding(.horizontal, LI.Space.s16).padding(.bottom, LI.Space.s32)
                }
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        if v.translation == .zero { strokes.append([v.location]) } else if !strokes.isEmpty { strokes[strokes.count - 1].append(v.location) }
                        signed = true
                    })
                .accessibilityHidden(true)
            }
            HStack {
                LITextButton(typing || voiceOver ? "Clear" : "Type your name instead") {
                    if typing || voiceOver { name = ""; signed = false } else { typing = true }
                }
                Spacer()
                if !strokes.isEmpty && !typing {
                    LITextButton("Clear") { strokes = []; signed = false }
                }
            }
        }
    }
}
