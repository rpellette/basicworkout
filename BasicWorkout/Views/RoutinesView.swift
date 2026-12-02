import SwiftUI

struct IdBox: Identifiable, Hashable {
    let id: String
}

struct RoutinesView: View {
    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            List {
                ForEach(store.data.routines) { routine in
                    NavigationLink(value: routine.id) {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(routine.name)
                                    .font(.body.weight(.semibold))
                                HStack(spacing: 6) {
                                    Text("\(routine.blocks.count) \(routine.blocks.count == 1 ? "exercise" : "exercises")")
                                    if routine.rounds > 1 {
                                        Text("·")
                                        Text("\(routine.rounds) rounds")
                                    }
                                    Text("·")
                                    Text("~\(routine.estimatedMinutes) min")
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }

                            Spacer()

                            if !routine.blocks.isEmpty {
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
                        }
                        .padding(.vertical, 2)
                    }
                }
                .onDelete { offsets in
                    for idx in offsets {
                        store.deleteRoutine(id: store.data.routines[idx].id)
                    }
                }
            }
            .navigationTitle("Routines")
            .navigationDestination(for: String.self) { routineId in
                RoutineEditor(routineId: routineId)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        let created = store.createRoutine()
                        path.append(created.id)
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("New routine")
                }
            }
        }
    }
}

struct RoutineEditor: View {
    let routineId: String

    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss

    @State private var picking = false
    @State private var editing: IdBox? = nil
    @State private var confirmDelete = false

    private var routineIndex: Int? {
        store.data.routines.firstIndex { $0.id == routineId }
    }

    var body: some View {
        if let idx = routineIndex {
            let routine = store.data.routines[idx]
            let binding = Binding<Routine>(
                get: { store.data.routines.first(where: { $0.id == routineId }) ?? routine },
                set: { store.updateRoutine($0) }
            )

            List {
                Section {
                    Button {
                        router.start(
                            routine: binding.wrappedValue,
                            getReady: store.data.settings.getReadySeconds
                        )
                    } label: {
                        HStack {
                            Spacer()
                            Label("Start workout", systemImage: "play.fill")
                                .font(.headline)
                            Spacer()
                        }
                    }
                    .disabled(binding.wrappedValue.blocks.isEmpty)
                    .listRowBackground(binding.wrappedValue.blocks.isEmpty ? AppColors.surfaceFill : AppColors.accent)
                    .foregroundStyle(binding.wrappedValue.blocks.isEmpty ? Color.secondary : Color.white)
                }

                Section {
                    TextField("Routine name", text: binding.name)
                        .font(.body.weight(.semibold))
                    TextField("Notes", text: binding.notes, axis: .vertical)
                        .lineLimit(1...4)
                    NumberStepper(
                        title: "Rounds",
                        value: binding.rounds,
                        range: 1...20,
                        step: 1,
                        format: { "\($0)" }
                    )
                } footer: {
                    Text("About \(binding.wrappedValue.estimatedMinutes) min · rounds repeat the whole list, circuit style.")
                }

                Section("Exercises") {
                    ForEach(binding.wrappedValue.blocks) { block in
                        let ex = Library.shared.exercise(id: block.exerciseId)
                        Button {
                            editing = IdBox(id: block.id)
                        } label: {
                            HStack(spacing: 12) {
                                FigureView(frames: ex?.frames ?? ["stand"], playing: false)
                                    .frame(width: 44, height: 44)
                                    .background(AppColors.subtleFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(ex?.name ?? block.exerciseId)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Text(blockSummary(block))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .onDelete { offsets in
                        var copy = binding.wrappedValue
                        copy.blocks.remove(atOffsets: offsets)
                        store.updateRoutine(copy)
                    }
                    .onMove { from, to in
                        var copy = binding.wrappedValue
                        copy.blocks.move(fromOffsets: from, toOffset: to)
                        store.updateRoutine(copy)
                    }

                    Button {
                        picking = true
                    } label: {
                        Label("Add exercise", systemImage: "plus.circle.fill")
                    }
                }

                Section {
                    Button {
                        _ = store.duplicateRoutine(binding.wrappedValue)
                        dismiss()
                    } label: {
                        Label("Duplicate routine", systemImage: "plus.square.on.square")
                    }

                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Label("Delete routine", systemImage: "trash")
                    }
                }
            }
            .navigationTitle(binding.wrappedValue.name.isEmpty ? "Routine" : binding.wrappedValue.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    EditButton()
                }
            }
            .sheet(isPresented: $picking) {
                ExercisePicker { exerciseId in
                    store.addExercise(exerciseId, toRoutine: routineId)
                }
            }
            .sheet(item: $editing) { box in
                BlockEditor(routineId: routineId, blockId: box.id)
            }
            .confirmationDialog(
                "Delete routine",
                isPresented: $confirmDelete,
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    store.deleteRoutine(id: routineId)
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Its schedules are removed too. History is kept.")
            }
        } else {
            ContentUnavailableView("Routine not found", systemImage: "exclamationmark.triangle")
        }
    }

    private func blockSummary(_ block: Block) -> String {
        let workPart = block.mode == .time
            ? "\(block.sets) × \(DateFormatters.formatDurationShort(block.seconds))"
            : "\(block.sets) × \(block.reps) reps"
        var parts = [workPart]
        if block.sets > 1 && block.restSeconds > 0 {
            parts.append("\(DateFormatters.formatDurationShort(block.restSeconds)) rest")
        }
        if block.restAfterSeconds > 0 {
            parts.append("\(DateFormatters.formatDurationShort(block.restAfterSeconds)) after")
        }
        return parts.joined(separator: " · ")
    }
}

struct BlockEditor: View {
    let routineId: String
    let blockId: String

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private var blockBinding: Binding<Block>? {
        guard let rIdx = store.data.routines.firstIndex(where: { $0.id == routineId }),
              let bIdx = store.data.routines[rIdx].blocks.firstIndex(where: { $0.id == blockId }) else {
            return nil
        }
        let initial = store.data.routines[rIdx].blocks[bIdx]
        return Binding<Block>(
            get: {
                guard let ri = store.data.routines.firstIndex(where: { $0.id == routineId }),
                      let bi = store.data.routines[ri].blocks.firstIndex(where: { $0.id == blockId }) else {
                    return initial
                }
                return store.data.routines[ri].blocks[bi]
            },
            set: { updated in
                guard let ri = store.data.routines.firstIndex(where: { $0.id == routineId }),
                      let bi = store.data.routines[ri].blocks.firstIndex(where: { $0.id == blockId }) else {
                    return
                }
                var routine = store.data.routines[ri]
                routine.blocks[bi] = updated
                store.updateRoutine(routine)
            }
        )
    }

    var body: some View {
        NavigationStack {
            if let binding = blockBinding {
                let block = binding.wrappedValue
                let exercise = Library.shared.exercise(id: block.exerciseId)

                Form {
                    if let exercise {
                        Section {
                            HStack(spacing: 14) {
                                FigureView(frames: exercise.frames, playing: true)
                                    .frame(width: 68, height: 68)
                                    .background(AppColors.subtleFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(exercise.name)
                                        .font(.headline)
                                    if exercise.isPerSide {
                                        Text("Done on each side.")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .padding(.vertical, 4)

                            DisclosureGroup("How to do it") {
                                ExerciseInstructions(exercise: exercise)
                                    .padding(.vertical, 6)
                            }
                        }
                    }

                    Section {
                        Picker("Mode", selection: binding.mode) {
                            Text("Reps").tag(BlockMode.reps)
                            Text("Timed").tag(BlockMode.time)
                        }
                        .pickerStyle(.segmented)

                        NumberStepper(
                            title: "Sets",
                            value: binding.sets,
                            range: 1...20,
                            step: 1,
                            format: { "\($0)" }
                        )

                        if block.mode == .reps {
                            NumberStepper(
                                title: "Reps",
                                value: binding.reps,
                                range: 1...100,
                                step: 1,
                                format: { "\($0)" }
                            )
                        } else {
                            NumberStepper(
                                title: "Duration",
                                value: binding.seconds,
                                range: 5...600,
                                step: 5,
                                format: { DateFormatters.formatDurationShort($0) }
                            )
                        }
                    }

                    Section {
                        NumberStepper(
                            title: "Rest between sets",
                            value: binding.restSeconds,
                            range: 0...300,
                            step: 5,
                            format: { $0 == 0 ? "None" : DateFormatters.formatDurationShort($0) }
                        )
                        NumberStepper(
                            title: "Rest after",
                            value: binding.restAfterSeconds,
                            range: 0...300,
                            step: 5,
                            format: { $0 == 0 ? "None" : DateFormatters.formatDurationShort($0) }
                        )
                    }
                }
                .navigationTitle(exercise?.name ?? "Exercise")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
            } else {
                ContentUnavailableView("Exercise", systemImage: "exclamationmark.triangle")
            }
        }
    }
}
