import Combine
import SwiftUI
import UIKit

struct PlayerView: View {
    let request: PlayerRequest

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @State private var state: TimerState
    @State private var now: Double = DateFormatters.nowMs()
    @State private var lastBeep: Int? = nil
    @State private var logged: Bool = false
    @State private var confirmEnd: Bool = false
    @State private var wasRunningBeforeConfirm: Bool = false
    @State private var infoExercise: Exercise? = nil

    private let clock = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    init(request: PlayerRequest) {
        self.request = request
        if let active = request.resume {
            _state = State(initialValue: active.timer)
        } else {
            _state = State(initialValue: TimerState.start(
                routine: request.routine,
                getReadySeconds: request.getReady
            ))
        }
    }

    private var currentExercise: Exercise? {
        guard !request.generic,
              let step = state.currentStep,
              let exId = step.kind == .rest ? step.nextExerciseId : step.exerciseId else {
            return nil
        }
        return Library.shared.exercise(id: exId)
    }

    private var nextExercise: Exercise? {
        guard !request.generic,
              let step = state.currentStep,
              let nextId = step.nextExerciseId else { return nil }
        return Library.shared.exercise(id: nextId)
    }

    private var phaseColor: Color {
        guard let step = state.currentStep else { return AppColors.accent }
        switch step.kind {
        case .ready: return AppColors.ready
        case .work: return AppColors.work
        case .rest: return AppColors.rest
        }
    }

    var body: some View {
        Group {
            if state.status == .done {
                summaryView
            } else if let step = state.currentStep {
                activePlayerView(step: step)
            } else {
                summaryView
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = store.data.settings.keepAwake
            Notifier.shared.clearPhaseNotifications()
            now = DateFormatters.nowMs()
            if request.resume == nil {
                announceInitialStep()
            }
            persistActive()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            Feedback.shared.stopSpeech()
            Notifier.shared.clearPhaseNotifications()
        }
        .onReceive(clock) { _ in
            guard state.status == .running else { return }
            let currentNow = DateFormatters.nowMs()
            now = currentNow
            let events = state.tick(now: currentNow)
            handleEvents(events)
            checkCountdownBeeps(at: currentNow)
        }
        .onChange(of: scenePhase) { _, newPhase in
            let currentNow = DateFormatters.nowMs()
            if newPhase == .background {
                if state.status == .running {
                    Notifier.shared.scheduleBackgroundPhases(
                        timer: state,
                        routineName: request.routine.name,
                        now: currentNow
                    )
                    persistActive()
                    store.flushSave()
                }
            } else if newPhase == .active {
                Notifier.shared.clearPhaseNotifications()
                now = currentNow
                let events = state.tick(now: currentNow)
                handleEvents(events)
            }
        }
        .confirmationDialog(
            "End workout?",
            isPresented: $confirmEnd,
            titleVisibility: .visible
        ) {
            Button("End workout", role: .destructive) {
                endWorkoutEarly()
            }
            Button("Keep going", role: .cancel) {
                if wasRunningBeforeConfirm {
                    state.resume(now: DateFormatters.nowMs())
                }
            }
        } message: {
            if state.setsDone > 0 {
                Text("You finished \(state.setsDone) \(state.setsDone == 1 ? "set" : "sets"). They’ll be saved to your history.")
            } else {
                Text("Nothing will be saved.")
            }
        }
        .sheet(item: $infoExercise) { exercise in
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        FigureView(frames: exercise.frames, playing: true)
                            .frame(height: 200)
                            .frame(maxWidth: .infinity)
                            .background(AppColors.subtleFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                        ExerciseInstructions(exercise: exercise)

                        if !exercise.videos.isEmpty {
                            VideoList(videos: exercise.videos)
                        }
                    }
                    .padding()
                }
                .navigationTitle("How to do \(exercise.name)")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { infoExercise = nil }
                    }
                }
            }
        }
    }

    // MARK: - Active Player View

    private func activePlayerView(step: Step) -> some View {
        VStack(spacing: 0) {
            // Top bar
            HStack {
                Button {
                    wasRunningBeforeConfirm = (state.status == .running)
                    if wasRunningBeforeConfirm {
                        state.pause(now: DateFormatters.nowMs())
                    }
                    confirmEnd = true
                } label: {
                    Image(systemName: "xmark")
                        .font(.body.weight(.semibold))
                        .frame(width: 36, height: 36)
                        .background(AppColors.surfaceFill, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("End workout")

                Spacer()

                VStack(spacing: 2) {
                    Text(request.routine.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if step.rounds > 1 {
                        Text("Round \(step.round) of \(step.rounds) · Set \(step.set) of \(step.sets)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if step.sets > 1 {
                        Text("Set \(step.set) of \(step.sets)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if let ex = currentExercise {
                    Button {
                        infoExercise = ex
                    } label: {
                        Image(systemName: "info.circle")
                            .font(.title3)
                            .frame(width: 36, height: 36)
                    }
                    .accessibilityLabel("How to do \(ex.name)")
                } else {
                    Color.clear.frame(width: 36, height: 36)
                }
            }
            .padding(.horizontal)
            .padding(.top, 8)

            // Progress bar
            ProgressView(
                value: Double(state.index + 1),
                total: Double(max(1, state.steps.count))
            )
            .tint(phaseColor)
            .padding(.horizontal)
            .padding(.top, 12)

            Spacer(minLength: 12)

            // Phase badge & title
            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    Text(phaseTitle(for: step))
                        .font(.caption.weight(.bold))
                        .textCase(.uppercase)
                        .tracking(0.8)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(phaseColor.opacity(0.16), in: Capsule())
                        .foregroundStyle(phaseColor)

                    if state.status == .paused {
                        Text("Paused")
                            .font(.caption.weight(.bold))
                            .textCase(.uppercase)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(AppColors.surfaceFill, in: Capsule())
                            .foregroundStyle(.secondary)
                    } else if state.isFinalWorkStep(state.index) {
                        Text("Final set!")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(AppColors.accent.opacity(0.16), in: Capsule())
                            .foregroundStyle(AppColors.accent)
                    }
                }

                Text(stepHeadline(for: step))
                    .font(.title.weight(.bold))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                if step.kind == .rest, let next = nextExercise {
                    Text("Next: \(next.name)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else if step.kind == .work, currentExercise?.isPerSide == true {
                    Text("Done on each side.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            // Figure demonstrator
            if let ex = currentExercise {
                FigureView(
                    frames: ex.frames,
                    playing: state.status == .running
                )
                .frame(maxWidth: 210, maxHeight: 210)
                .padding(.vertical, 12)

                Button {
                    infoExercise = ex
                } label: {
                    Label("How to do it · videos", systemImage: "info.circle")
                        .font(.footnote.weight(.medium))
                }
                .foregroundStyle(.secondary)
            } else {
                Spacer().frame(height: 24)
            }

            // Main timer / reps readout
            VStack(spacing: 6) {
                if step.isCountdown {
                    let remSec = Int(ceil(state.remainingMs(at: now) / 1000.0))
                    Text(DateFormatters.formatClock(remSec))
                        .font(.system(size: 76, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(phaseColor)
                        .contentTransition(.numericText(countsDown: true))
                        .accessibilityLabel("\(remSec) seconds left")
                } else {
                    Text("\(step.reps) reps")
                        .font(.system(size: 62, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(phaseColor)
                    let elapsedSec = Int(state.elapsedMs(at: now) / 1000.0)
                    Text("\(DateFormatters.formatClock(elapsedSec)) elapsed")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 10)

            Spacer(minLength: 12)

            // Action buttons
            VStack(spacing: 14) {
                if step.kind == .work && step.mode == .reps {
                    Button {
                        let currentNow = DateFormatters.nowMs()
                        let event = state.advance(now: currentNow, completedWork: true)
                        handleEvents([event])
                    } label: {
                        Text("Done with this set")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(phaseColor)
                    .padding(.horizontal, 24)
                } else {
                    HStack(spacing: 14) {
                        Button {
                            state.addSeconds(15)
                            Feedback.shared.selectionHaptic(settings: store.data.settings)
                            persistActive()
                        } label: {
                            Text("+15s")
                                .font(.headline.monospacedDigit())
                                .frame(minWidth: 76)
                                .padding(.vertical, 14)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            let currentNow = DateFormatters.nowMs()
                            now = currentNow
                            state.togglePause(now: currentNow)
                            Feedback.shared.selectionHaptic(settings: store.data.settings)
                            persistActive()
                        } label: {
                            Label(
                                state.status == .paused ? "Resume" : "Pause",
                                systemImage: state.status == .paused ? "play.fill" : "pause.fill"
                            )
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(phaseColor)
                    }
                    .padding(.horizontal, 24)
                }

                // Transport strip: Previous / Pause / Skip
                HStack(spacing: 36) {
                    Button {
                        let currentNow = DateFormatters.nowMs()
                        now = currentNow
                        if let event = state.previous(now: currentNow) {
                            lastBeep = nil
                            handleEvents([event])
                        }
                    } label: {
                        Image(systemName: "backward.end.fill")
                            .font(.title2)
                            .frame(width: 48, height: 48)
                    }
                    .accessibilityLabel("Previous")

                    if step.kind == .work && step.mode == .reps {
                        Button {
                            let currentNow = DateFormatters.nowMs()
                            now = currentNow
                            state.togglePause(now: currentNow)
                            persistActive()
                        } label: {
                            Image(systemName: state.status == .paused ? "play.fill" : "pause.fill")
                                .font(.title2)
                                .frame(width: 48, height: 48)
                        }
                        .accessibilityLabel(state.status == .paused ? "Resume" : "Pause")
                    }

                    Button {
                        let currentNow = DateFormatters.nowMs()
                        now = currentNow
                        let event = state.advance(now: currentNow, completedWork: false)
                        lastBeep = nil
                        handleEvents([event])
                    } label: {
                        Image(systemName: "forward.end.fill")
                            .font(.title2)
                            .frame(width: 48, height: 48)
                    }
                    .accessibilityLabel("Next")
                }
                .foregroundStyle(.secondary)
                .padding(.bottom, 12)
            }
        }
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
    }

    // MARK: - Summary View

    private var summaryView: some View {
        let completedAll = state.index >= max(0, state.steps.count - 1) && state.setsDone >= state.totalWorkSteps
        let totalSec = Int((state.totalElapsedMs(at: now) / 1000.0).rounded())
        let activeSec = Int((state.totalActiveMs(at: now) / 1000.0).rounded())

        return VStack(spacing: 24) {
            Spacer()

            Image(systemName: completedAll ? "checkmark.seal.fill" : "hand.thumbsup.fill")
                .font(.system(size: 68))
                .foregroundStyle(completedAll ? AppColors.rest : AppColors.accent)

            VStack(spacing: 8) {
                Text(completedAll ? "Workout complete" : "Workout ended")
                    .font(.largeTitle.weight(.bold))
                Text(request.routine.name)
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                statBox(title: "Total time", value: DateFormatters.formatClock(totalSec))
                statBox(title: "Active", value: DateFormatters.formatClock(activeSec))
                statBox(title: "Sets", value: "\(state.setsDone)")
            }
            .padding(.horizontal)

            Spacer()

            VStack(spacing: 12) {
                Button {
                    dismiss()
                } label: {
                    Text("Done")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)

                Button {
                    logged = false
                    lastBeep = nil
                    now = DateFormatters.nowMs()
                    state = TimerState.start(
                        routine: request.routine,
                        getReadySeconds: store.data.settings.getReadySeconds,
                        now: now
                    )
                    announceInitialStep()
                    persistActive()
                } label: {
                    Text("Do it again")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.bordered)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
    }

    private func statBox(title: String, value: String) -> some View {
        VStack(spacing: 6) {
            Text(value)
                .font(.title2.weight(.bold).monospacedDigit())
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(AppColors.cardBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - Helpers & Cues

    private func phaseTitle(for step: Step) -> String {
        switch step.kind {
        case .ready: return "Get ready"
        case .work: return "Work"
        case .rest: return "Rest"
        }
    }

    private func stepHeadline(for step: Step) -> String {
        switch step.kind {
        case .ready:
            if request.generic { return "Get ready" }
            return currentExercise?.name ?? "Get ready"
        case .work:
            if request.generic { return "Work" }
            return currentExercise?.name ?? "Exercise"
        case .rest:
            return "Rest"
        }
    }

    private func announceInitialStep() {
        let settings = store.data.settings
        Feedback.shared.play(.start, settings: settings)
        guard let first = state.currentStep else { return }
        if first.kind == .ready {
            let exName = first.exerciseId.flatMap { Library.shared.exercise(id: $0)?.name }
            if request.generic {
                Feedback.shared.speak("\(request.routine.name). Get ready.", settings: settings, delay: 0.2)
            } else if let exName {
                Feedback.shared.speak("\(request.routine.name). Get ready. \(exName).", settings: settings, delay: 0.2)
            } else {
                Feedback.shared.speak("\(request.routine.name). Get ready.", settings: settings, delay: 0.2)
            }
        } else {
            announceStep(first, index: 0)
        }
    }

    private func handleEvents(_ events: [TimerEvent]) {
        guard !events.isEmpty else { return }
        lastBeep = nil
        for event in events {
            switch event {
            case .step(let idx, let step):
                announceStep(step, index: idx)
                persistActive()
            case .done:
                finishWorkout(completed: true)
            }
        }
    }

    private func announceStep(_ step: Step, index: Int) {
        let settings = store.data.settings
        switch step.kind {
        case .ready:
            Feedback.shared.play(.start, settings: settings)
        case .work:
            let isFinal = state.isFinalWorkStep(index)
            Feedback.shared.play(isFinal ? .final : .go, settings: settings)
            let name = request.generic
                ? "Go"
                : (step.exerciseId.flatMap { Library.shared.exercise(id: $0)?.name } ?? "Exercise")
            let prefix = isFinal ? "Final set! " : ""
            if step.mode == .reps && !request.generic {
                Feedback.shared.speak("\(prefix)\(name). \(step.reps) reps.", settings: settings, delay: 0.15)
            } else {
                Feedback.shared.speak("\(prefix)\(name).", settings: settings, delay: 0.15)
            }
        case .rest:
            Feedback.shared.play(.rest, settings: settings)
            if !request.generic, let nextId = step.nextExerciseId,
               let nextName = Library.shared.exercise(id: nextId)?.name {
                Feedback.shared.speak("Rest. Next: \(nextName).", settings: settings, delay: 0.15)
            } else {
                Feedback.shared.speak("Rest.", settings: settings, delay: 0.15)
            }
        }
    }

    private func checkCountdownBeeps(at currentNow: Double) {
        guard let step = state.currentStep, step.isCountdown else { return }
        let remSec = Int(ceil(state.remainingMs(at: currentNow) / 1000.0))
        guard remSec > 0, remSec != lastBeep else { return }

        let settings = store.data.settings
        if remSec <= 3 {
            lastBeep = remSec
            let isFinal = state.isFinalWorkStep(state.index)
            Feedback.shared.play(isFinal ? .finalTick : .tick, settings: settings)
        } else if remSec == 10 && step.kind == .work && step.seconds >= 20 && settings.warnBeep {
            lastBeep = remSec
            Feedback.shared.play(.warn, settings: settings)
        }
    }

    private func persistActive() {
        guard state.status != .done else {
            store.setActiveWorkout(nil)
            return
        }
        store.setActiveWorkout(
            ActiveWorkout(
                routineId: request.generic ? nil : request.routine.id,
                routineName: request.routine.name,
                timer: state
            )
        )
    }

    private func endWorkoutEarly() {
        let currentNow = DateFormatters.nowMs()
        now = currentNow
        state.finishEarly(now: currentNow)
        store.setActiveWorkout(nil)
        if state.setsDone > 0 {
            finishWorkout(completed: false)
        } else {
            dismiss()
        }
    }

    private func finishWorkout(completed: Bool) {
        store.setActiveWorkout(nil)
        guard !logged else { return }
        logged = true
        let settings = store.data.settings
        if completed {
            Feedback.shared.play(.done, settings: settings)
            Feedback.shared.speak("Workout complete. Nice work!", settings: settings, delay: 0.2)
        }
        store.logSession(
            routineId: request.generic ? nil : request.routine.id,
            routineName: request.routine.name,
            timer: state,
            completed: completed
        )
    }
}
