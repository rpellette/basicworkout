import Foundation
import UserNotifications

final class Notifier: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = Notifier()

    let center = UNUserNotificationCenter.current()
    let reminder = "reminder-"
    let nudge = "nudge"
    let phase = "phase-"

    var onOpenRoutine: (@MainActor (String) -> Void)?

    private override init() {
        super.init()
        center.delegate = self
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    @discardableResult
    func requestAuthorization() async -> UNAuthorizationStatus {
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        return await authorizationStatus()
    }

    func syncSchedules(_ schedules: [WorkoutSchedule], routines: [Routine]) {
        let prefix = reminder
        center.getPendingNotificationRequests { [weak self] existing in
            guard let self else { return }
            let toRemove = existing
                .map(\.identifier)
                .filter { $0.hasPrefix(prefix) }
            if !toRemove.isEmpty {
                self.center.removePendingNotificationRequests(withIdentifiers: toRemove)
            }

            let routineMap = Dictionary(uniqueKeysWithValues: routines.map { ($0.id, $0) })
            let calendar = Calendar.current
            let now = Date()

            for schedule in schedules where schedule.enabled {
                guard let routine = routineMap[schedule.routineId] else { continue }
                let content = UNMutableNotificationContent()
                content.title = routine.name
                content.body = "\(routine.estimatedMinutes) min · tap to start"
                content.sound = .default
                content.userInfo = ["routineId": routine.id]

                let (hour, minute) = schedule.timeComponents
                let offsetMinutes = schedule.remindBefore

                switch schedule.repeat {
                case .weekly(let days):
                    for day0 in Set(days) where (0..<7).contains(day0) {
                        var totalMin = hour * 60 + minute - offsetMinutes
                        var adjustedDay = day0
                        while totalMin < 0 {
                            totalMin += 1440
                            adjustedDay = (adjustedDay + 6) % 7
                        }
                        var comps = DateComponents()
                        comps.weekday = adjustedDay + 1 // UNCalendar uses 1=Sun..7=Sat
                        comps.hour = totalMin / 60
                        comps.minute = totalMin % 60
                        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
                        let id = "\(prefix)\(schedule.id)-w\(day0)"
                        let req = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
                        self.center.add(req)
                    }

                case .interval:
                    // Schedule the next 14 days of matching occurrences
                    var scheduled = 0
                    for offset in 0..<30 where scheduled < 8 {
                        guard let day = calendar.date(byAdding: .day, value: offset, to: now),
                              schedule.occurs(on: day, calendar: calendar) else { continue }
                        let base = DateFormatters.dateFromTimeString(schedule.time, on: day, calendar: calendar)
                        let fireDate = base.addingTimeInterval(-Double(offsetMinutes * 60))
                        guard fireDate > now else { continue }
                        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
                        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                        let id = "\(prefix)\(schedule.id)-i\(scheduled)"
                        let req = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
                        self.center.add(req)
                        scheduled += 1
                    }

                case .once(let dayKey):
                    guard let day = DateFormatters.date(fromDayKey: dayKey, calendar: calendar) else { continue }
                    let base = DateFormatters.dateFromTimeString(schedule.time, on: day, calendar: calendar)
                    let fireDate = base.addingTimeInterval(-Double(offsetMinutes * 60))
                    guard fireDate > now else { continue }
                    let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
                    let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                    let id = "\(prefix)\(schedule.id)-once"
                    let req = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
                    self.center.add(req)
                }
            }
        }
    }

    func syncInactivityNudge(days: Int, lastWorkoutDate: Date?) {
        center.removePendingNotificationRequests(withIdentifiers: [nudge])
        guard days > 0 else { return }

        let calendar = Calendar.current
        let base = lastWorkoutDate ?? Date()
        guard let targetDay = calendar.date(byAdding: .day, value: days, to: base) else { return }
        var comps = calendar.dateComponents([.year, .month, .day], from: targetDay)
        comps.hour = 18
        comps.minute = 0
        guard let fireDate = calendar.date(from: comps), fireDate > Date() else { return }

        let content = UNMutableNotificationContent()
        content.title = "Ready to move?"
        content.body = "\(days) days since your last workout."
        content.sound = .default

        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let req = UNNotificationRequest(identifier: nudge, content: content, trigger: trigger)
        center.add(req)
    }

    func scheduleBackgroundPhases(timer: TimerState, routineName: String, now: Double = DateFormatters.nowMs()) {
        clearPhaseNotifications()
        guard timer.status == .running else { return }

        var sim = timer
        var t = now
        var scheduledCount = 0
        let maxScheduled = 12

        while sim.status == .running, let step = sim.currentStep, step.isCountdown, scheduledCount < maxScheduled {
            let remMs = sim.remainingMs(at: t)
            t += remMs
            let events = sim.tick(now: t)
            for event in events {
                let content = UNMutableNotificationContent()
                content.sound = .default
                switch event {
                case .step(_, let nextStep):
                    let exName = nextStep.exerciseId.flatMap { Library.shared.exercise(id: $0)?.name } ?? "Exercise"
                    switch nextStep.kind {
                    case .ready:
                        content.title = routineName
                        content.body = "Get ready: \(exName)"
                    case .work:
                        content.title = exName
                        if nextStep.mode == .reps {
                            content.body = "\(nextStep.reps) reps — open the app and tap Done"
                        } else {
                            content.body = "Go! \(nextStep.seconds)s"
                        }
                    case .rest:
                        let upNext = nextStep.nextExerciseId.flatMap { Library.shared.exercise(id: $0)?.name }
                        content.title = "Rest (\(nextStep.seconds)s)"
                        content.body = upNext.map { "Next: \($0)" } ?? "Catch your breath."
                    }
                case .done:
                    content.title = "Workout complete 🎉"
                    content.body = "Nice work."
                }
                let trigger = UNTimeIntervalNotificationTrigger(
                    timeInterval: max(1.0, (t - now) / 1000.0),
                    repeats: false
                )
                let req = UNNotificationRequest(
                    identifier: "\(phase)\(scheduledCount)",
                    content: content,
                    trigger: trigger
                )
                center.add(req)
                scheduledCount += 1
            }
            if let next = sim.currentStep, !next.isCountdown {
                break
            }
        }
    }

    func clearPhaseNotifications() {
        let prefix = phase
        center.getPendingNotificationRequests { [weak self] existing in
            guard let self else { return }
            let ids = existing.map(\.identifier).filter { $0.hasPrefix(prefix) }
            if !ids.isEmpty {
                self.center.removePendingNotificationRequests(withIdentifiers: ids)
            }
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if let routineId = response.notification.request.content.userInfo["routineId"] as? String {
            let callback = onOpenRoutine
            Task { @MainActor in
                callback?(routineId)
            }
        }
        completionHandler()
    }
}
