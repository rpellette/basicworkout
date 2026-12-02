import SwiftUI

struct LibraryView: View {
    @Environment(AppStore.self) private var store
    @State private var query: String = ""
    @State private var category: String? = nil
    @State private var favoritesOnly: Bool = false
    @State private var path = NavigationPath()

    private var filteredExercises: [Exercise] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return Library.shared.exercises.filter { ex in
            if favoritesOnly && !store.isFavorite(ex.id) {
                return false
            }
            if let cat = category, ex.category != cat {
                return false
            }
            if q.isEmpty { return true }
            if ex.name.lowercased().contains(q) { return true }
            if ex.muscles.contains(where: { $0.lowercased().contains(q) }) { return true }
            if ex.equipment.contains(where: { $0.lowercased().contains(q) }) { return true }
            if Library.shared.categoryLabel(for: ex.category).lowercased().contains(q) { return true }
            return false
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            filterChip(title: "All", isSelected: category == nil && !favoritesOnly) {
                                category = nil
                                favoritesOnly = false
                            }
                            filterChip(title: "Favorites", systemImage: "star.fill", isSelected: favoritesOnly) {
                                favoritesOnly.toggle()
                                if favoritesOnly { category = nil }
                            }
                            ForEach(Library.shared.orderedCategories, id: \.self) { key in
                                filterChip(
                                    title: Library.shared.categoryLabel(for: key),
                                    isSelected: category == key && !favoritesOnly
                                ) {
                                    favoritesOnly = false
                                    category = (category == key) ? nil : key
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .listRowBackground(Color.clear)
                }

                Section {
                    ForEach(filteredExercises) { exercise in
                        NavigationLink(value: exercise) {
                            HStack {
                                ExerciseRow(exercise: exercise)
                                if store.isFavorite(exercise.id) {
                                    Image(systemName: "star.fill")
                                        .font(.caption)
                                        .foregroundStyle(.yellow)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Library")
            .searchable(text: $query, prompt: "Search exercises, muscles, equipment")
            .navigationDestination(for: Exercise.self) { exercise in
                ExerciseDetailView(exercise: exercise)
            }
        }
    }

    private func filterChip(
        title: String,
        systemImage: String? = nil,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.caption2)
                }
                Text(title)
                    .font(.subheadline.weight(.medium))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                isSelected ? AppColors.accent : AppColors.surfaceFill,
                in: Capsule()
            )
            .foregroundStyle(isSelected ? .white : .primary)
        }
        .buttonStyle(.plain)
    }
}

struct ExerciseDetailView: View {
    let exercise: Exercise

    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    @State private var addTo = false

    private var isFav: Bool {
        store.isFavorite(exercise.id)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                FigureView(frames: exercise.frames, playing: true)
                    .frame(height: 220)
                    .frame(maxWidth: .infinity)
                    .background(AppColors.subtleFill, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        badge(Library.shared.categoryLabel(for: exercise.category))
                        badge(exercise.difficulty.capitalized)
                        ForEach(exercise.equipment, id: \.self) { eq in
                            badge(eq == "none" ? "No equipment" : eq.capitalized)
                        }
                    }

                    if !exercise.muscles.isEmpty {
                        Text("Works: \(exercise.muscles.joined(separator: ", "))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    if exercise.isPerSide {
                        Text("Done on each side.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                // Quick start button for single exercise
                Button {
                    let block = Block(
                        id: "quick-b1",
                        exerciseId: exercise.id,
                        mode: exercise.defaultBlockMode,
                        sets: 1,
                        reps: exercise.defaultReps ?? 10,
                        seconds: exercise.defaultSeconds ?? 30,
                        restSeconds: 0,
                        restAfterSeconds: 0
                    )
                    let quick = Routine(
                        id: "quick",
                        name: exercise.name,
                        notes: "",
                        rounds: 1,
                        blocks: [block],
                        createdAt: DateFormatters.nowMs(),
                        updatedAt: DateFormatters.nowMs()
                    )
                    router.start(
                        routine: quick,
                        getReady: store.data.settings.getReadySeconds,
                        generic: false
                    )
                } label: {
                    HStack {
                        Spacer()
                        Image(systemName: "play.fill")
                        if exercise.defaultBlockMode == .time {
                            Text("Start \(DateFormatters.formatDurationShort(exercise.defaultSeconds ?? 30)) timer")
                        } else {
                            Text("Do a set of \(exercise.defaultReps ?? 10)")
                        }
                        Spacer()
                    }
                    .font(.headline)
                    .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)

                ExerciseInstructions(exercise: exercise)

                if !exercise.videos.isEmpty {
                    VideoList(videos: exercise.videos)
                }
            }
            .padding()
        }
        .navigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    store.toggleFavorite(exercise.id)
                } label: {
                    Image(systemName: isFav ? "star.fill" : "star")
                        .foregroundStyle(isFav ? .yellow : .primary)
                }
                .accessibilityLabel(isFav ? "Remove from favorites" : "Add to favorites")

                Button {
                    addTo = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Add to group or routine")
            }
        }
        .sheet(isPresented: $addTo) {
            AddToSheet(exerciseId: exercise.id)
        }
    }

    private func badge(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(AppColors.surfaceFill, in: Capsule())
            .foregroundStyle(.secondary)
    }
}

struct AddToSheet: View {
    let exerciseId: String

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var added: Set<String> = []

    var body: some View {
        NavigationStack {
            List {
                Section("Add to a routine") {
                    ForEach(store.data.routines) { routine in
                        let isAdded = added.contains("r:\(routine.id)")
                        Button {
                            store.addExercise(exerciseId, toRoutine: routine.id)
                            added.insert("r:\(routine.id)")
                        } label: {
                            HStack {
                                Text(routine.name)
                                    .foregroundStyle(.primary)
                                Spacer()
                                if isAdded {
                                    Label("Added", systemImage: "checkmark")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.green)
                                }
                            }
                        }
                    }
                }

                Section("My groups") {
                    if store.data.customGroups.isEmpty {
                        Text("No custom groups yet.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.data.customGroups) { group in
                            let alreadyIn = group.exerciseIds.contains(exerciseId) || added.contains("g:\(group.id)")
                            Button {
                                store.addExercise(exerciseId, toGroup: group.id)
                                added.insert("g:\(group.id)")
                            } label: {
                                HStack {
                                    Text(group.icon)
                                    Text(group.name)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    if alreadyIn {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(.green)
                                    }
                                }
                            }
                        }
                    }

                    Button {
                        let created = store.createGroup(
                            name: "My group",
                            color: "#4C6EF5",
                            icon: "💪",
                            exerciseIds: [exerciseId]
                        )
                        added.insert("g:\(created.id)")
                    } label: {
                        Label("New group with this exercise", systemImage: "plus.circle.fill")
                    }
                }
            }
            .navigationTitle("Add to group or routine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct ExercisePicker: View {
    let onPick: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query: String = ""

    private var filtered: [Exercise] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return Library.shared.exercises }
        return Library.shared.exercises.filter { ex in
            ex.name.lowercased().contains(q)
                || ex.muscles.contains(where: { $0.lowercased().contains(q) })
                || ex.equipment.contains(where: { $0.lowercased().contains(q) })
        }
    }

    var body: some View {
        NavigationStack {
            List(filtered) { exercise in
                Button {
                    onPick(exercise.id)
                    dismiss()
                } label: {
                    ExerciseRow(exercise: exercise)
                }
                .buttonStyle(.plain)
            }
            .navigationTitle("Add exercise")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "Search exercises, muscles, equipment")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}
