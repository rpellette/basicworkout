import Foundation

enum StepKind: String, Codable, Hashable, Sendable {
    case ready
    case work
    case rest
}

enum TimerStatus: String, Codable, Hashable, Sendable {
    case running
    case paused
    case done
}

struct Step: Codable, Hashable, Sendable {
    var kind: StepKind
    var mode: BlockMode
    var seconds: Int
    var reps: Int
    var exerciseId: String?
    var set: Int
    var sets: Int
    var round: Int
    var rounds: Int
    var nextExerciseId: String?

    var isCountdown: Bool {
        kind == .ready || kind == .rest || mode == .time
    }
}

enum TimerEvent: Equatable, Sendable {
    case step(index: Int, step: Step)
    case done
}

struct TimerState: Codable, Hashable, Sendable {
    var steps: [Step]
    var index: Int
    var status: TimerStatus
    var stepStartedAt: Double
    var pausedAt: Double?
    var extraMs: Double
    var workMs: Double
    var setsDone: Int
    var startedAt: Double
    var endedAt: Double?

    var currentStep: Step? {
        guard steps.indices.contains(index) else { return nil }
        return steps[index]
    }

    var totalWorkSteps: Int {
        steps.filter { $0.kind == .work }.count
    }

    func isFinalWorkStep(_ idx: Int) -> Bool {
        guard steps.indices.contains(idx), steps[idx].kind == .work else { return false }
        return !steps[(idx + 1)...].contains { $0.kind == .work }
    }

    func elapsedMs(at now: Double) -> Double {
        let ref = (status == .paused) ? (pausedAt ?? now) : now
        return max(0, ref - stepStartedAt)
    }

    func stepDurationMs(for step: Step) -> Double {
        Double(max(0, step.seconds)) * 1000.0 + extraMs
    }

    func remainingMs(at now: Double) -> Double {
        guard let step = currentStep, step.isCountdown else { return 0 }
        return max(0, stepDurationMs(for: step) - elapsedMs(at: now))
    }

    func totalActiveMs(at now: Double) -> Double {
        var total = workMs
        if status != .done, let step = currentStep, step.kind == .work {
            total += elapsedMs(at: now)
        }
        return total
    }

    func totalElapsedMs(at now: Double) -> Double {
        let end = endedAt ?? (status == .paused ? (pausedAt ?? now) : now)
        return max(0, end - startedAt)
    }

    static func buildSteps(routine: Routine, getReadySeconds: Int) -> [Step] {
        guard !routine.blocks.isEmpty else { return [] }
        let totalRounds = max(1, routine.rounds)
        var result: [Step] = []

        if getReadySeconds > 0, let first = routine.blocks.first {
            result.append(
                Step(
                    kind: .ready,
                    mode: .time,
                    seconds: getReadySeconds,
                    reps: 0,
                    exerciseId: first.exerciseId,
                    set: 1,
                    sets: max(1, first.sets),
                    round: 1,
                    rounds: totalRounds,
                    nextExerciseId: first.exerciseId
                )
            )
        }

        for round in 1...totalRounds {
            for (bi, block) in routine.blocks.enumerated() {
                let sets = max(1, block.sets)
                for set in 1...sets {
                    let isLastSetOfBlock = (set == sets)
                    let isLastBlockOfRound = (bi == routine.blocks.count - 1)
                    let isLastRound = (round == totalRounds)
                    let isLastOverall = isLastSetOfBlock && isLastBlockOfRound && isLastRound

                    let nextExId: String?
                    let restSecs: Int
                    if !isLastSetOfBlock {
                        nextExId = block.exerciseId
                        restSecs = max(0, block.restSeconds)
                    } else if !isLastBlockOfRound {
                        nextExId = routine.blocks[bi + 1].exerciseId
                        restSecs = max(0, block.restAfterSeconds)
                    } else if !isLastRound {
                        nextExId = routine.blocks[0].exerciseId
                        restSecs = max(0, block.restAfterSeconds)
                    } else {
                        nextExId = nil
                        restSecs = 0
                    }

                    result.append(
                        Step(
                            kind: .work,
                            mode: block.mode,
                            seconds: max(1, block.seconds),
                            reps: max(1, block.reps),
                            exerciseId: block.exerciseId,
                            set: set,
                            sets: sets,
                            round: round,
                            rounds: totalRounds,
                            nextExerciseId: nextExId
                        )
                    )

                    if !isLastOverall && restSecs > 0 {
                        result.append(
                            Step(
                                kind: .rest,
                                mode: .time,
                                seconds: restSecs,
                                reps: 0,
                                exerciseId: block.exerciseId,
                                set: set,
                                sets: sets,
                                round: round,
                                rounds: totalRounds,
                                nextExerciseId: nextExId
                            )
                        )
                    }
                }
            }
        }

        return result
    }

    static func start(
        routine: Routine,
        getReadySeconds: Int,
        now: Double = DateFormatters.nowMs()
    ) -> TimerState {
        let steps = buildSteps(routine: routine, getReadySeconds: getReadySeconds)
        let status: TimerStatus = steps.isEmpty ? .done : .running
        return TimerState(
            steps: steps,
            index: 0,
            status: status,
            stepStartedAt: now,
            pausedAt: nil,
            extraMs: 0,
            workMs: 0,
            setsDone: 0,
            startedAt: now,
            endedAt: steps.isEmpty ? now : nil
        )
    }

    mutating func tick(now: Double) -> [TimerEvent] {
        guard status == .running else { return [] }
        var events: [TimerEvent] = []

        while status == .running, let step = currentStep, step.isCountdown {
            let duration = stepDurationMs(for: step)
            let endTime = stepStartedAt + duration
            guard now >= endTime else { break }

            if step.kind == .work {
                workMs += duration
                setsDone += 1
            }

            if index + 1 < steps.count {
                index += 1
                stepStartedAt = endTime
                extraMs = 0
                events.append(.step(index: index, step: steps[index]))
            } else {
                status = .done
                endedAt = endTime
                events.append(.done)
            }
        }

        return events
    }

    @discardableResult
    mutating func advance(now: Double, completedWork: Bool = true) -> TimerEvent {
        guard status != .done else { return .done }
        if let step = currentStep, step.kind == .work {
            let elapsed = elapsedMs(at: now)
            workMs += elapsed
            if completedWork {
                setsDone += 1
            }
        }

        if index + 1 < steps.count {
            index += 1
            stepStartedAt = now
            extraMs = 0
            if status == .paused {
                pausedAt = now
            }
            return .step(index: index, step: steps[index])
        } else {
            status = .done
            endedAt = now
            pausedAt = nil
            return .done
        }
    }

    @discardableResult
    mutating func previous(now: Double) -> TimerEvent? {
        guard status != .done, !steps.isEmpty else { return nil }
        // If > 3 seconds into current step, restart it; otherwise step back
        if elapsedMs(at: now) > 3000 {
            stepStartedAt = now
            extraMs = 0
            if status == .paused { pausedAt = now }
            return .step(index: index, step: steps[index])
        }
        guard index > 0 else {
            stepStartedAt = now
            extraMs = 0
            if status == .paused { pausedAt = now }
            return .step(index: 0, step: steps[0])
        }
        // Jump back to the previous step (preferring work if stepping back from work over rest)
        var target = index - 1
        if steps[index].kind == .work && target > 0 && steps[target].kind == .rest {
            target -= 1
        }
        index = target
        stepStartedAt = now
        extraMs = 0
        if status == .paused { pausedAt = now }
        return .step(index: index, step: steps[index])
    }

    mutating func pause(now: Double) {
        guard status == .running else { return }
        status = .paused
        pausedAt = now
    }

    mutating func resume(now: Double) {
        guard status == .paused else { return }
        if let paused = pausedAt {
            let delta = max(0, now - paused)
            stepStartedAt += delta
        }
        pausedAt = nil
        status = .running
    }

    mutating func togglePause(now: Double) {
        if status == .running {
            pause(now: now)
        } else if status == .paused {
            resume(now: now)
        }
    }

    mutating func addSeconds(_ seconds: Int) {
        extraMs += Double(seconds) * 1000.0
    }

    mutating func finishEarly(now: Double) {
        guard status != .done else { return }
        if let step = currentStep, step.kind == .work {
            workMs += elapsedMs(at: now)
        }
        status = .done
        endedAt = now
        pausedAt = nil
    }
}
