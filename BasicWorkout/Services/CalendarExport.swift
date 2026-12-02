import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct IcsFile: FileDocument, Transferable {
    static var readableContentTypes: [UTType] { [.calendarEvent, .plainText] }
    static var writableContentTypes: [UTType] { [.calendarEvent] }

    var text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        if let data = configuration.file.regularFileContents,
           let str = String(data: data, encoding: .utf8) {
            self.text = str
        } else {
            self.text = ""
        }
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .calendarEvent) { file in
            Data(file.text.utf8)
        }
        .suggestedFileName("basic-workout-schedule.ics")
    }
}

enum CalendarExport {
    private static let byDay = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"]

    static func generate(schedules: [WorkoutSchedule], routines: [Routine]) -> IcsFile {
        let routineMap = Dictionary(uniqueKeysWithValues: routines.map { ($0.id, $0) })
        let calendar = Calendar.current
        let now = Date()

        let utcFormatter = DateFormatter()
        utcFormatter.locale = DateFormatters.posixLocale
        utcFormatter.timeZone = TimeZone(secondsFromGMT: 0)
        utcFormatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        let dtStamp = utcFormatter.string(from: now)

        let localFormatter = DateFormatter()
        localFormatter.locale = DateFormatters.posixLocale
        localFormatter.timeZone = calendar.timeZone
        localFormatter.dateFormat = "yyyyMMdd'T'HHmm'00'"

        var lines: [String] = [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//Basic Workout//Workout Schedule//EN",
            "CALSCALE:GREGORIAN"
        ]

        for schedule in schedules where schedule.enabled {
            guard let routine = routineMap[schedule.routineId] else { continue }
            let startDate = firstOccurrenceDate(for: schedule, from: now, calendar: calendar)
            let durationSec = max(300, routine.estimatedSeconds)
            let endDate = startDate.addingTimeInterval(Double(durationSec))

            lines.append("BEGIN:VEVENT")
            lines.append("UID:\(schedule.id)@basicworkout.local")
            lines.append("DTSTAMP:\(dtStamp)")
            lines.append("DTSTART:\(localFormatter.string(from: startDate))")
            lines.append("DTEND:\(localFormatter.string(from: endDate))")
            lines.append("SUMMARY:\(escape(routine.name))")
            if !routine.notes.isEmpty {
                lines.append("DESCRIPTION:\(escape(routine.notes))")
            }

            switch schedule.repeat {
            case .weekly(let days):
                let valid = Array(Set(days)).sorted().compactMap { (0..<7).contains($0) ? byDay[$0] : nil }
                if !valid.isEmpty {
                    lines.append("RRULE:FREQ=WEEKLY;BYDAY=\(valid.joined(separator: ","))")
                }
            case .interval(let everyDays, _):
                lines.append("RRULE:FREQ=DAILY;INTERVAL=\(max(1, everyDays))")
            case .once:
                break
            }

            if schedule.remindBefore > 0 {
                lines.append("BEGIN:VALARM")
                lines.append("ACTION:DISPLAY")
                lines.append("DESCRIPTION:\(escape(routine.name))")
                lines.append("TRIGGER:-PT\(schedule.remindBefore)M")
                lines.append("END:VALARM")
            }

            lines.append("END:VEVENT")
        }

        lines.append("END:VCALENDAR")
        return IcsFile(text: lines.joined(separator: "\r\n") + "\r\n")
    }

    private static func firstOccurrenceDate(
        for schedule: WorkoutSchedule,
        from now: Date,
        calendar: Calendar
    ) -> Date {
        switch schedule.repeat {
        case .once(let key):
            let day = DateFormatters.date(fromDayKey: key, calendar: calendar) ?? now
            return DateFormatters.dateFromTimeString(schedule.time, on: day, calendar: calendar)
        case .interval(_, let startDate):
            let day = DateFormatters.date(fromDayKey: startDate, calendar: calendar) ?? now
            return DateFormatters.dateFromTimeString(schedule.time, on: day, calendar: calendar)
        case .weekly(let days):
            for offset in 0..<7 {
                if let candidate = calendar.date(byAdding: .day, value: offset, to: now) {
                    let wd0 = calendar.component(.weekday, from: candidate) - 1
                    if days.contains(wd0) {
                        return DateFormatters.dateFromTimeString(schedule.time, on: candidate, calendar: calendar)
                    }
                }
            }
            return DateFormatters.dateFromTimeString(schedule.time, on: now, calendar: calendar)
        }
    }

    private static func escape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: "\n", with: "\\n")
    }
}
