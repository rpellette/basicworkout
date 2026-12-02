import SwiftUI
import UIKit
import UserNotifications

struct ScheduleView: View {
    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router

    @State private var editing: WorkoutSchedule? = nil
    @State private var permission: UNAuthorizationStatus = .notDetermined

    private var upcomingDays: [(date: Date, items: [(WorkoutSchedule, Routine)])] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return (0..<7).compactMap { offset in
            guard let day = cal.date(byAdding: .day, value: offset, to: today) else { return nil }
            let items: [(WorkoutSchedule, Routine)] = store.schedules(for: day, calendar: cal).compactMap { sched in
                guard let routine = store.routine(id: sched.routineId) else { return nil }
                return (sched, routine)
            }
            guard !items.isEmpty else { return nil }
            return (day, items)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if permission == .denied {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Notifications are off for Basic Workout. Turn them on in Settings to get reminders.")
                                .font(.subheadline)
                            Button("Open Settings") {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    UIApplication.shared.open(url)
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        .padding(.vertical, 4)
                    }
                }

                if !upcomingDays.isEmpty {
                    Section("Next 7 days") {
                        ForEach(upcomingDays, id: \.date) { dayGroup in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(DateFormatters.friendlyDayLabel(for: dayGroup.date))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .textCase(.uppercase)

                                ForEach(dayGroup.items, id: \.0.id) { schedule, routine in
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(routine.name)
                                                .font(.body.weight(.semibold))
                                            Text("\(DateFormatters.displayTime(schedule.time)) · ~\(routine.estimatedMinutes) min")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        if Calendar.current.isDateInToday(dayGroup.date) {
                                            Button("Start") {
                                                router.start(
                                                    routine: routine,
                                                    getReady: store.data.settings.getReadySeconds
                                                )
                                            }
                                            .buttonStyle(.borderedProminent)
                                            .controlSize(.small)
                                        }
                                    }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }

                Section("Plans") {
                    if store.data.schedules.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Nothing planned.")
                                .font(.subheadline.weight(.medium))
                            Text("Plan a routine on certain days, every few days, or once, and get a reminder.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Button("Plan a workout") {
                                startNewSchedule()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .padding(.top, 2)
                        }
                        .padding(.vertical, 4)
                    } else {
                        ForEach(store.data.schedules) { schedule in
                            let routine = store.routine(id: schedule.routineId)
                            HStack(spacing: 12) {
                                Button {
                                    editing = schedule
                                } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(routine?.name ?? "Missing routine")
                                            .font(.body.weight(.semibold))
                                            .foregroundStyle(routine == nil ? .secondary : .primary)
                                        HStack(spacing: 6) {
                                            Text(schedule.repeat.summary)
                                            Text("·")
                                            Text(DateFormatters.displayTime(schedule.time))
                                            if schedule.remindBefore > 0 {
                                                Text("·")
                                                Text("\(schedule.remindBefore) min before")
                                            }
                                        }
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.plain)

                                Toggle(
                                    "",
                                    isOn: Binding(
                                        get: { schedule.enabled },
                                        set: { newValue in
                                            var copy = schedule
                                            copy.enabled = newValue
                                            store.upsertSchedule(copy)
                                        }
                                    )
                                )
                                .labelsHidden()
                            }
                            .padding(.vertical, 2)
                        }
                        .onDelete { offsets in
                            for idx in offsets {
                                store.deleteSchedule(id: store.data.schedules[idx].id)
                            }
                        }
                    }
                }

                if !store.data.schedules.isEmpty {
                    Section {
                        let ics = CalendarExport.generate(
                            schedules: store.data.schedules,
                            routines: store.data.routines
                        )
                        ShareLink(
                            item: ics,
                            preview: SharePreview("basic-workout-schedule.ics")
                        ) {
                            Label("Add to calendar (.ics)", systemImage: "calendar.badge.plus")
                        }
                    } footer: {
                        Text("Exports your plans so any calendar app can remind you too.")
                    }
                }
            }
            .navigationTitle("Schedule")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        startNewSchedule()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Plan a workout")
                    .disabled(store.data.routines.isEmpty)
                }
            }
            .sheet(item: $editing) { schedule in
                ScheduleEditor(schedule: schedule)
            }
            .task {
                permission = await Notifier.shared.authorizationStatus()
            }
        }
    }

    private func startNewSchedule() {
        guard let firstRoutine = store.data.routines.first else { return }
        editing = WorkoutSchedule(
            id: "s-\(UUID().uuidString.prefix(8).lowercased())",
            routineId: firstRoutine.id,
            repeat: .weekly(days: [1, 3, 5]),
            time: "07:00",
            remindBefore: 10,
            enabled: true
        )
    }
}

struct ScheduleEditor: View {
    enum Kind: String, CaseIterable {
        case weekly
        case interval
        case once

        var label: String {
            switch self {
            case .weekly: return "Days of week"
            case .interval: return "Every N days"
            case .once: return "Once"
            }
        }
    }

    @State private var schedule: WorkoutSchedule
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var kind: Kind
    @State private var selectedDays: Set<Int>
    @State private var everyDays: Int
    @State private var startDate: Date
    @State private var onceDate: Date
    @State private var timeDate: Date

    private let weekdayLabels = ["S", "M", "T", "W", "T", "F", "S"]
    private let reminderOptions = [0, 5, 10, 15, 30, 60]

    init(schedule: WorkoutSchedule) {
        _schedule = State(initialValue: schedule)
        switch schedule.repeat {
        case .weekly(let days):
            _kind = State(initialValue: .weekly)
            _selectedDays = State(initialValue: Set(days))
            _everyDays = State(initialValue: 2)
            _startDate = State(initialValue: Date())
            _onceDate = State(initialValue: Date())
        case .interval(let every, let startKey):
            _kind = State(initialValue: .interval)
            _selectedDays = State(initialValue: [1, 3, 5])
            _everyDays = State(initialValue: max(1, every))
            _startDate = State(initialValue: DateFormatters.date(fromDayKey: startKey) ?? Date())
            _onceDate = State(initialValue: Date())
        case .once(let dateKey):
            _kind = State(initialValue: .once)
            _selectedDays = State(initialValue: [1, 3, 5])
            _everyDays = State(initialValue: 2)
            _startDate = State(initialValue: Date())
            _onceDate = State(initialValue: DateFormatters.date(fromDayKey: dateKey) ?? Date())
        }
        _timeDate = State(initialValue: DateFormatters.dateFromTimeString(schedule.time))
    }

    private var existsInStore: Bool {
        store.data.schedules.contains { $0.id == schedule.id }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Routine") {
                    Picker("Routine", selection: $schedule.routineId) {
                        ForEach(store.data.routines) { routine in
                            Text(routine.name).tag(routine.id)
                        }
                    }
                    .labelsHidden()
                }

                Section("Repeat") {
                    Picker("Repeat", selection: $kind) {
                        ForEach(Kind.allCases, id: \.self) { k in
                            Text(k.label).tag(k)
                        }
                    }
                    .pickerStyle(.segmented)

                    switch kind {
                    case .weekly:
                        HStack(spacing: 6) {
                            ForEach(0..<7, id: \.self) { day in
                                let active = selectedDays.contains(day)
                                Button {
                                    if active {
                                        if selectedDays.count > 1 {
                                            selectedDays.remove(day)
                                        }
                                    } else {
                                        selectedDays.insert(day)
                                    }
                                } label: {
                                    Text(weekdayLabels[day])
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 36)
                                        .background(
                                            active ? AppColors.accent : AppColors.surfaceFill,
                                            in: Circle()
                                        )
                                        .foregroundStyle(active ? .white : .primary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)

                    case .interval:
                        NumberStepper(
                            title: "Every",
                            value: $everyDays,
                            range: 1...30,
                            step: 1,
                            format: { $0 == 1 ? "Every day" : "\($0) days" }
                        )
                        DatePicker("Starting", selection: $startDate, displayedComponents: .date)

                    case .once:
                        DatePicker("Date", selection: $onceDate, displayedComponents: .date)
                    }
                }

                Section("Reminder") {
                    DatePicker("Time", selection: $timeDate, displayedComponents: .hourAndMinute)

                    Picker("Reminder", selection: $schedule.remindBefore) {
                        ForEach(reminderOptions, id: \.self) { mins in
                            Text(mins == 0 ? "At start time" : "\(mins) min before")
                                .tag(mins)
                        }
                    }
                }

                if existsInStore {
                    Section {
                        Button("Delete plan", role: .destructive) {
                            store.deleteSchedule(id: schedule.id)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle("Plan a workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private func save() {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: timeDate)
        schedule.time = DateFormatters.timeString(hour: comps.hour ?? 7, minute: comps.minute ?? 0)

        switch kind {
        case .weekly:
            let days = selectedDays.isEmpty ? [1, 3, 5] : Array(selectedDays).sorted()
            schedule.repeat = .weekly(days: days)
        case .interval:
            schedule.repeat = .interval(
                everyDays: max(1, everyDays),
                startDate: DateFormatters.dayKey(from: startDate)
            )
        case .once:
            schedule.repeat = .once(date: DateFormatters.dayKey(from: onceDate))
        }

        store.upsertSchedule(schedule)
        Task {
            await Notifier.shared.requestAuthorization()
            store.syncNotifications()
        }
        dismiss()
    }
}
