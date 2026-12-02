import Foundation
import Observation

@MainActor
@Observable
final class AppStore {
    var data: AppData {
        didSet { scheduleSave() }
    }

    @ObservationIgnored
    private var saveWork: DispatchWorkItem?

    @ObservationIgnored
    private let url: URL

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.url = docs.appendingPathComponent("basic-workout.json")
        if let raw = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(AppData.self, from: raw),
           decoded.app == "basic-workout" {
            self.data = decoded
        } else {
            self.data = AppData()
        }
        syncNotifications()
    }

    // MARK: - Persistence

    private func scheduleSave() {
        saveWork?.cancel()
        let snapshot = data
        let targetURL = url
        let work = DispatchWorkItem {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            if let encoded = try? encoder.encode(snapshot) {
                try? FileManager.default.createDirectory(
                    at: targetURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try? encoded.write(to: targetURL, options: .atomic)
            }
        }
        saveWork = work
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    func flushSave() {
        saveWork?.cancel()
        saveWork = nil
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let encoded = try? encoder.encode(data) {
            try? encoded.write(to: url, options: .atomic)
        }
    }

    func syncNotifications() {
        Notifier.shared.syncSchedules(data.schedules, routines: data.routines)
        let lastDate = data.logs.max(by: { $0.endedAt < $1.endedAt })?.endedDate
        Notifier.shared.syncInactivityNudge(days: data.settings.inactivityNudgeDays, lastWorkoutDate: lastDate)
    }

    // MARK: - Exercises & Favorites

    var allGroups: [ExerciseGroup] {
        data.customGroups + Library.shared.groups
    }

    func group(id: String) -> ExerciseGroup? {
        allGroups.first { $0.id == id }
    }

    func isFavorite(_ exerciseId: String) -> Bool {
        data.favorites.contains(exerciseId)
    }

    func toggleFavorite(_ exerciseId: String) {
        if let idx = data.favorites.firstIndex(of: exerciseId) {
            data.favorites.remove(at: idx)
        } else {
            data.favorites.append(exerciseId)
        }
    }

    // MARK: - Groups CRUD

    @discardableResult
    func createGroup(
        name: String = "New group",
        color: String = "#4C6EF5",
        icon: String = "💪",
        exerciseIds: [String] = []
    ) -> ExerciseGroup {
        let group = ExerciseGroup(
            id: "g-\(UUID().uuidString.prefix(8).lowercased())",
            name: name,
            color: color,
            icon: icon,
            builtin: false,
            exerciseIds: exerciseIds
        )
        data.customGroups.insert(group, at: 0)
        return group
    }

    @discardableResult
    func duplicateGroup(_ source: ExerciseGroup) -> ExerciseGroup {
        createGroup(
            name: "\(source.name) (copy)",
            color: source.color,
            icon: source.icon,
            exerciseIds: source.exerciseIds
        )
    }

    func updateGroup(_ group: ExerciseGroup) {
        guard let idx = data.customGroups.firstIndex(where: { $0.id == group.id }) else { return }
        data.customGroups[idx] = group
    }

    func addExercise(_ exerciseId: String, toGroup groupId: String) {
        guard let idx = data.customGroups.firstIndex(where: { $0.id == groupId }) else { return }
        if !data.customGroups[idx].exerciseIds.contains(exerciseId) {
            data.customGroups[idx].exerciseIds.append(exerciseId)
        }
    }

    func deleteGroup(id: String) {
        data.customGroups.removeAll { $0.id == id }
    }

    // MARK: - Routines CRUD

    func routine(id: String) -> Routine? {
        data.routines.first { $0.id == id }
    }

    @discardableResult
    func createRoutine(name: String = "New routine", notes: String = "", blocks: [Block] = []) -> Routine {
        let now = DateFormatters.nowMs()
        let routine = Routine(
            id: "r-\(UUID().uuidString.prefix(8).lowercased())",
            name: name,
            notes: notes,
            rounds: 1,
            blocks: blocks,
            createdAt: now,
            updatedAt: now
        )
        data.routines.insert(routine, at: 0)
        return routine
    }

    @discardableResult
    func createRoutine(fromGroup group: ExerciseGroup) -> Routine {
        let blocks = group.exerciseIds.compactMap { Library.shared.exercise(id: $0) }.map { Block.from(exercise: $0) }
        return createRoutine(name: group.name, notes: "", blocks: blocks)
    }

    @discardableResult
    func duplicateRoutine(_ source: Routine) -> Routine {
        let now = DateFormatters.nowMs()
        let copiedBlocks = source.blocks.map { block in
            Block(
                id: "b-\(UUID().uuidString.prefix(8).lowercased())",
                exerciseId: block.exerciseId,
                mode: block.mode,
                sets: block.sets,
                reps: block.reps,
                seconds: block.seconds,
                restSeconds: block.restSeconds,
                restAfterSeconds: block.restAfterSeconds
            )
        }
        let copy = Routine(
            id: "r-\(UUID().uuidString.prefix(8).lowercased())",
            name: "\(source.name) (copy)",
            notes: source.notes,
            rounds: source.rounds,
            blocks: copiedBlocks,
            createdAt: now,
            updatedAt: now
        )
        data.routines.insert(copy, at: 0)
        return copy
    }

    func updateRoutine(_ routine: Routine) {
        guard let idx = data.routines.firstIndex(where: { $0.id == routine.id }) else { return }
        var updated = routine
        updated.updatedAt = DateFormatters.nowMs()
        data.routines[idx] = updated
        syncNotifications()
    }

    func addExercise(_ exerciseId: String, toRoutine routineId: String) {
        guard let idx = data.routines.firstIndex(where: { $0.id == routineId }),
              let ex = Library.shared.exercise(id: exerciseId) else { return }
        data.routines[idx].blocks.append(Block.from(exercise: ex))
        data.routines[idx].updatedAt = DateFormatters.nowMs()
    }

    func deleteRoutine(id: String) {
        data.routines.removeAll { $0.id == id }
        data.schedules.removeAll { $0.routineId == id }
        syncNotifications()
    }

    // MARK: - Schedules CRUD

    func upsertSchedule(_ schedule: WorkoutSchedule) {
        if let idx = data.schedules.firstIndex(where: { $0.id == schedule.id }) {
            data.schedules[idx] = schedule
        } else {
            data.schedules.append(schedule)
        }
        syncNotifications()
    }

    func deleteSchedule(id: String) {
        data.schedules.removeAll { $0.id == id }
        syncNotifications()
    }

    func schedules(for date: Date, calendar: Calendar = .current) -> [WorkoutSchedule] {
        data.schedules
            .filter { $0.enabled && $0.occurs(on: date, calendar: calendar) }
            .sorted { $0.time < $1.time }
    }

    // MARK: - Active Workout & History Logs

    func setActiveWorkout(_ active: ActiveWorkout?) {
        data.active = active
    }

    func logSession(
        routineId: String?,
        routineName: String,
        timer: TimerState,
        completed: Bool
    ) {
        let now = DateFormatters.nowMs()
        let activeSec = Int((timer.totalActiveMs(at: now) / 1000.0).rounded())
        let log = SessionLog(
            id: "l-\(UUID().uuidString.prefix(8).lowercased())",
            routineId: routineId,
            routineName: routineName,
            startedAt: timer.startedAt,
            endedAt: timer.endedAt ?? now,
            activeSeconds: max(0, activeSec),
            completed: completed,
            setsDone: timer.setsDone
        )
        data.logs.insert(log, at: 0)
        syncNotifications()
    }

    func deleteLog(id: String) {
        data.logs.removeAll { $0.id == id }
        syncNotifications()
    }

    func clearHistory() {
        data.logs.removeAll()
        syncNotifications()
    }

    // MARK: - Stats

    var completedCountAllTime: Int {
        data.logs.filter(\.completed).count
    }

    var activeMinutesLast7Days: Int {
        let cutoff = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        let secs = data.logs
            .filter { $0.endedDate >= cutoff }
            .reduce(0) { $0 + $1.activeSeconds }
        return Int((Double(secs) / 60.0).rounded())
    }

    var currentStreakDays: Int {
        let calendar = Calendar.current
        let workoutDays = Set(data.logs.map { DateFormatters.dayKey(from: $0.endedDate, calendar: calendar) })
        guard !workoutDays.isEmpty else { return 0 }

        var streak = 0
        var cursor = calendar.startOfDay(for: Date())

        // Allow streak to continue if user hasn't worked out yet today, starting from yesterday
        if !workoutDays.contains(DateFormatters.dayKey(from: cursor, calendar: calendar)) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor) else { return 0 }
            cursor = yesterday
        }

        while workoutDays.contains(DateFormatters.dayKey(from: cursor, calendar: calendar)) {
            streak += 1
            guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
        }
        return streak
    }

    var last7DaysActivity: [(date: Date, count: Int)] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let counts = Dictionary(grouping: data.logs) {
            DateFormatters.dayKey(from: $0.endedDate, calendar: calendar)
        }.mapValues(\.count)

        return (-6...0).compactMap { offset in
            guard let d = calendar.date(byAdding: .day, value: offset, to: today) else { return nil }
            let key = DateFormatters.dayKey(from: d, calendar: calendar)
            return (d, counts[key] ?? 0)
        }
    }

    // MARK: - Backup & Reset

    func exportBackupData() -> Data {
        var copy = data
        copy.exportedAt = DateFormatters.isoTimestamp()
        copy.active = nil
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (try? encoder.encode(copy)) ?? Data()
    }

    func importBackup(from raw: Data) throws {
        guard let decoded = try? JSONDecoder().decode(AppData.self, from: raw),
              decoded.app == "basic-workout" else {
            throw ImportError.invalid
        }
        var clean = decoded
        clean.active = nil
        data = clean
        flushSave()
        syncNotifications()
    }

    func resetAll() {
        data = AppData()
        flushSave()
        syncNotifications()
    }
}
