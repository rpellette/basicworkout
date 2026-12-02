import SwiftUI

struct TodayView: View {
    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    @State private var showSettings = false
    @State private var showTimer = false

    private var todaySchedules: [(WorkoutSchedule, Routine)] {
        store.schedules(for: Date()).compactMap { sched in
            guard let routine = store.routine(id: sched.routineId) else { return nil }
            return (sched, routine)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if let active = store.data.active {
                    Section {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Label("Workout in progress", systemImage: "flame.fill")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppColors.accent)
                                Spacer()
                            }
                            Text(active.routineName)
                                .font(.headline)

                            HStack(spacing: 12) {
                                Button {
                                    let routine = active.routineId.flatMap { store.routine(id: $0) }
                                    router.resume(active: active, routine: routine)
                                } label: {
                                    Text("Resume")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)

                                Button(role: .destructive) {
                                    store.setActiveWorkout(nil)
                                } label: {
                                    Text("Discard")
                                        .font(.subheadline.weight(.medium))
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Planned for today") {
                    if todaySchedules.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Nothing planned today.")
                                .font(.subheadline.weight(.medium))
                            Text("Plan workouts on the Schedule tab and get a reminder when it’s time.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    } else {
                        ForEach(todaySchedules, id: \.0.id) { schedule, routine in
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(routine.name)
                                        .font(.body.weight(.semibold))
                                    Text("\(DateFormatters.displayTime(schedule.time)) · ~\(routine.estimatedMinutes) min")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Start") {
                                    router.start(
                                        routine: routine,
                                        getReady: store.data.settings.getReadySeconds
                                    )
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }

                Section("Quick start") {
                    ForEach(store.data.routines.prefix(5)) { routine in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(routine.name)
                                    .font(.body.weight(.medium))
                                Text("\(routine.blocks.count) exercises · ~\(routine.estimatedMinutes) min")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                router.start(
                                    routine: routine,
                                    getReady: store.data.settings.getReadySeconds
                                )
                            } label: {
                                Image(systemName: "play.circle.fill")
                                    .font(.title2)
                                    .foregroundStyle(AppColors.accent)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Start \(routine.name)")
                        }
                        .padding(.vertical, 2)
                    }

                    Button {
                        showTimer = true
                    } label: {
                        Label("Interval timer", systemImage: "timer")
                    }
                }

                Section("This week") {
                    let days = store.last7DaysActivity
                    HStack(spacing: 0) {
                        ForEach(days, id: \.date) { item in
                            VStack(spacing: 6) {
                                Circle()
                                    .fill(item.count > 0 ? AppColors.accent : AppColors.surfaceFill)
                                    .frame(width: 28, height: 28)
                                    .overlay {
                                        if item.count > 0 {
                                            Image(systemName: "checkmark")
                                                .font(.caption2.weight(.bold))
                                                .foregroundStyle(.white)
                                        }
                                    }
                                Text(item.date.formatted(.dateTime.weekday(.narrow)))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.vertical, 6)

                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Streak")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            let streak = store.currentStreakDays
                            Text("\(streak) \(streak == 1 ? "day" : "days") in a row")
                                .font(.subheadline.weight(.semibold))
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("Workouts")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text("\(store.completedCountAllTime) completed all time")
                                .font(.subheadline.weight(.semibold))
                        }
                    }

                    Text("\(store.activeMinutesLast7Days) active min in the last 7 days")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    NavigationLink("History") {
                        HistoryView()
                    }
                }

                Section {
                    Text("Everything stays on this device. No account, no tracking.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .listRowBackground(Color.clear)
                }
            }
            .navigationTitle("Today")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showTimer = true
                    } label: {
                        Image(systemName: "timer")
                    }
                    .accessibilityLabel("Interval timer")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .sheet(isPresented: $showTimer) {
                IntervalTimerView()
            }
        }
    }
}

struct IntervalTimerView: View {
    @Environment(Router.self) private var router
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var work: Int = 30
    @State private var rest: Int = 15
    @State private var rounds: Int = 8

    private var totalSeconds: Int {
        rounds * work + max(0, rounds - 1) * rest
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NumberStepper(
                        title: "Work",
                        value: $work,
                        range: 5...300,
                        step: 5,
                        format: { DateFormatters.formatDurationShort($0) }
                    )
                    NumberStepper(
                        title: "Rest",
                        value: $rest,
                        range: 0...180,
                        step: 5,
                        format: { $0 == 0 ? "None" : DateFormatters.formatDurationShort($0) }
                    )
                    NumberStepper(
                        title: "Rounds",
                        value: $rounds,
                        range: 1...30,
                        step: 1,
                        format: { "\($0)" }
                    )
                } footer: {
                    Text("Total about \(DateFormatters.formatClock(totalSeconds))")
                }

                Section {
                    Button {
                        let block = Block(
                            id: "quick-b1",
                            exerciseId: "jumping-jack",
                            mode: .time,
                            sets: rounds,
                            reps: 10,
                            seconds: work,
                            restSeconds: rest,
                            restAfterSeconds: 0
                        )
                        let quickRoutine = Routine(
                            id: "quick",
                            name: "Interval timer",
                            notes: "",
                            rounds: 1,
                            blocks: [block],
                            createdAt: DateFormatters.nowMs(),
                            updatedAt: DateFormatters.nowMs()
                        )
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            router.start(
                                routine: quickRoutine,
                                getReady: store.data.settings.getReadySeconds,
                                generic: true
                            )
                        }
                    } label: {
                        HStack {
                            Spacer()
                            Label("Start", systemImage: "play.fill")
                                .font(.headline)
                            Spacer()
                        }
                    }
                    .listRowBackground(AppColors.accent)
                    .foregroundStyle(.white)
                }
            }
            .navigationTitle("Interval timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}

struct HistoryView: View {
    @Environment(AppStore.self) private var store
    @State private var confirmClear = false

    var body: some View {
        Group {
            if store.data.logs.isEmpty {
                ContentUnavailableView(
                    "History",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("No workouts yet. Finished and ended workouts show up here.")
                )
            } else {
                List {
                    ForEach(store.data.logs) { log in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(log.routineName)
                                    .font(.body.weight(.semibold))
                                Spacer()
                                if !log.completed {
                                    Text("ended early")
                                        .font(.caption2.weight(.medium))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 2)
                                        .background(AppColors.surfaceFill, in: Capsule())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            HStack(spacing: 8) {
                                Text(log.endedDate.formatted(date: .abbreviated, time: .shortened))
                                Text("·")
                                Text(DateFormatters.formatDurationShort(log.activeSeconds))
                                Text("·")
                                Text("\(log.setsDone) sets")
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                    .onDelete { offsets in
                        for idx in offsets {
                            store.deleteLog(id: store.data.logs[idx].id)
                        }
                    }
                }
            }
        }
        .navigationTitle("History")
        .toolbar {
            if !store.data.logs.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Clear", role: .destructive) {
                        confirmClear = true
                    }
                }
            }
        }
        .confirmationDialog(
            "Clear all history?",
            isPresented: $confirmClear,
            titleVisibility: .visible
        ) {
            Button("Clear history", role: .destructive) {
                store.clearHistory()
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}
