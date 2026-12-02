import Foundation
import SwiftUI

enum BlockMode: String, Codable, Hashable, CaseIterable, Sendable {
    case reps
    case time
}

enum ThemeChoice: String, Codable, Hashable, CaseIterable, Sendable {
    case system
    case light
    case dark

    var label: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct ExerciseGroup: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var color: String
    var icon: String
    var builtin: Bool
    var exerciseIds: [String]
}

struct Block: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var exerciseId: String
    var mode: BlockMode
    var sets: Int
    var reps: Int
    var seconds: Int
    var restSeconds: Int
    var restAfterSeconds: Int

    static func from(exercise: Exercise) -> Block {
        Block(
            id: "b-\(UUID().uuidString.prefix(8).lowercased())",
            exerciseId: exercise.id,
            mode: exercise.defaultBlockMode,
            sets: 3,
            reps: exercise.defaultReps ?? 10,
            seconds: exercise.defaultSeconds ?? 30,
            restSeconds: 30,
            restAfterSeconds: 30
        )
    }
}

struct Routine: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var notes: String
    var rounds: Int
    var blocks: [Block]
    var createdAt: Double
    var updatedAt: Double

    var estimatedSeconds: Int {
        guard !blocks.isEmpty else { return 0 }
        let totalRounds = max(1, rounds)
        var total = 0
        for round in 0..<totalRounds {
            for (index, block) in blocks.enumerated() {
                let sets = max(1, block.sets)
                let perSetWork: Int = block.mode == .time
                    ? max(1, block.seconds)
                    : max(10, block.reps * 3)
                total += sets * perSetWork
                if sets > 1 {
                    total += (sets - 1) * max(0, block.restSeconds)
                }
                let isLastBlockInWorkout = (round == totalRounds - 1 && index == blocks.count - 1)
                if !isLastBlockInWorkout {
                    total += max(0, block.restAfterSeconds)
                }
            }
        }
        return total
    }

    var estimatedMinutes: Int {
        max(1, Int((Double(estimatedSeconds) / 60.0).rounded()))
    }
}

enum ScheduleRepeat: Hashable, Sendable {
    case weekly(days: [Int])
    case interval(everyDays: Int, startDate: String)
    case once(date: String)

    var summary: String {
        switch self {
        case .weekly(let days):
            let sorted = Array(Set(days)).sorted()
            if sorted.count == 7 { return "Every day" }
            if sorted == [1, 2, 3, 4, 5] { return "Weekdays" }
            if sorted == [0, 6] { return "Weekends" }
            let names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
            return sorted.compactMap { (0..<7).contains($0) ? names[$0] : nil }.joined(separator: ", ")
        case .interval(let everyDays, _):
            if everyDays <= 1 { return "Every day" }
            return "Every \(everyDays) days"
        case .once(let date):
            return DateFormatters.friendlyDayLabel(forDayKey: date)
        }
    }
}

extension ScheduleRepeat: Codable {
    enum Keys: String, CodingKey {
        case type
        case days
        case everyDays
        case startDate
        case date
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        let type = try c.decode(String.self, forKey: .type)
        switch type {
        case "weekly":
            let days = try c.decode([Int].self, forKey: .days)
            self = .weekly(days: days)
        case "interval":
            let everyDays = try c.decode(Int.self, forKey: .everyDays)
            let startDate = try c.decode(String.self, forKey: .startDate)
            self = .interval(everyDays: max(1, everyDays), startDate: startDate)
        case "once":
            let date = try c.decode(String.self, forKey: .date)
            self = .once(date: date)
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .type,
                in: c,
                debugDescription: "Unknown ScheduleRepeat type: \(type)"
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        switch self {
        case .weekly(let days):
            try c.encode("weekly", forKey: .type)
            try c.encode(days, forKey: .days)
        case .interval(let everyDays, let startDate):
            try c.encode("interval", forKey: .type)
            try c.encode(everyDays, forKey: .everyDays)
            try c.encode(startDate, forKey: .startDate)
        case .once(let date):
            try c.encode("once", forKey: .type)
            try c.encode(date, forKey: .date)
        }
    }
}

struct WorkoutSchedule: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var routineId: String
    var `repeat`: ScheduleRepeat
    var time: String
    var remindBefore: Int
    var enabled: Bool

    var timeComponents: (hour: Int, minute: Int) {
        let parts = time.split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2 else { return (7, 0) }
        return (min(23, max(0, parts[0])), min(59, max(0, parts[1])))
    }

    func occurs(on date: Date, calendar: Calendar = .current) -> Bool {
        let key = DateFormatters.dayKey(from: date, calendar: calendar)
        switch `repeat` {
        case .weekly(let days):
            // Calendar.component(.weekday) is 1=Sun..7=Sat -> convert to 0=Sun..6=Sat
            let weekday0 = calendar.component(.weekday, from: date) - 1
            return days.contains(weekday0)
        case .interval(let everyDays, let startDate):
            guard everyDays > 0,
                  let start = DateFormatters.date(fromDayKey: startDate, calendar: calendar) else {
                return false
            }
            let d0 = calendar.startOfDay(for: start)
            let d1 = calendar.startOfDay(for: date)
            guard let diff = calendar.dateComponents([.day], from: d0, to: d1).day, diff >= 0 else {
                return false
            }
            return diff % everyDays == 0
        case .once(let target):
            return key == target
        }
    }
}

struct SessionLog: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var routineId: String?
    var routineName: String
    var startedAt: Double
    var endedAt: Double
    var activeSeconds: Int
    var completed: Bool
    var setsDone: Int

    var startedDate: Date {
        DateFormatters.dateFromTimestamp(startedAt)
    }

    var endedDate: Date {
        DateFormatters.dateFromTimestamp(endedAt)
    }

    var totalSeconds: Int {
        max(0, Int(endedDate.timeIntervalSince(startedDate).rounded()))
    }
}

struct Settings: Codable, Hashable, Sendable {
    var sound: Bool = true
    var warnBeep: Bool = true
    var haptics: Bool = true
    var voice: Bool = false
    var voiceId: String? = nil
    var getReadySeconds: Int = 5
    var keepAwake: Bool = true
    var inactivityNudgeDays: Int = 3
    var theme: ThemeChoice = .system
}

struct ActiveWorkout: Codable, Hashable, Sendable {
    var routineId: String?
    var routineName: String
    var timer: TimerState
}

struct AppData: Codable, Sendable {
    var app: String = "basic-workout"
    var version: Int = 1
    var exportedAt: String? = nil
    var customGroups: [ExerciseGroup] = []
    var routines: [Routine] = Library.shared.routines
    var schedules: [WorkoutSchedule] = []
    var logs: [SessionLog] = []
    var settings: Settings = Settings()
    var favorites: [String] = []
    var active: ActiveWorkout? = nil
}

enum ImportError: LocalizedError {
    case invalid

    var errorDescription: String? {
        switch self {
        case .invalid:
            return "That doesn’t look like a Basic Workout backup file."
        }
    }
}
