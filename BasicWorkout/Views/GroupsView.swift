import SwiftUI

struct GroupsView: View {
    @Environment(AppStore.self) private var store
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section("My groups") {
                    if store.data.customGroups.isEmpty {
                        Text("Make your own groups of exercises, then turn any group into a routine.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 4)
                    } else {
                        ForEach(store.data.customGroups) { group in
                            NavigationLink(value: group.id) {
                                groupRow(group)
                            }
                        }
                        .onDelete { offsets in
                            for idx in offsets {
                                store.deleteGroup(id: store.data.customGroups[idx].id)
                            }
                        }
                    }
                }

                Section("Built in") {
                    ForEach(Library.shared.groups) { group in
                        NavigationLink(value: group.id) {
                            groupRow(group)
                        }
                    }
                }
            }
            .navigationTitle("Groups")
            .navigationDestination(for: String.self) { groupId in
                GroupDetailView(groupId: groupId)
            }
            .navigationDestination(for: Exercise.self) { exercise in
                ExerciseDetailView(exercise: exercise)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        let created = store.createGroup(
                            name: "New group",
                            color: "#4C6EF5",
                            icon: "💪"
                        )
                        path.append(created.id)
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("New group")
                }
            }
        }
    }

    private func groupRow(_ group: ExerciseGroup) -> some View {
        HStack(spacing: 12) {
            Text(group.icon)
                .font(.title3)
                .frame(width: 40, height: 40)
                .background(Color(hex: group.color).opacity(0.18), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(group.name)
                    .font(.body.weight(.semibold))
                Text("\(group.exerciseIds.count) exercises")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

struct GroupDetailView: View {
    let groupId: String

    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss

    @State private var picking = false
    @State private var createdRoutine = false

    private var group: ExerciseGroup? {
        store.group(id: groupId)
    }

    var body: some View {
        if let group {
            let isCustom = !group.builtin
            let binding = Binding<ExerciseGroup>(
                get: { store.group(id: groupId) ?? group },
                set: { store.updateGroup($0) }
            )

            List {
                if isCustom {
                    Section {
                        TextField("Group name", text: binding.name)
                            .font(.body.weight(.semibold))

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(Library.shared.groupColors, id: \.self) { hex in
                                    Button {
                                        var copy = binding.wrappedValue
                                        copy.color = hex
                                        store.updateGroup(copy)
                                    } label: {
                                        Circle()
                                            .fill(Color(hex: hex))
                                            .frame(width: 28, height: 28)
                                            .overlay {
                                                if binding.wrappedValue.color == hex {
                                                    Image(systemName: "checkmark")
                                                        .font(.caption.weight(.bold))
                                                        .foregroundStyle(.white)
                                                }
                                            }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 4)
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(Library.shared.groupIcons, id: \.self) { emoji in
                                    Button {
                                        var copy = binding.wrappedValue
                                        copy.icon = emoji
                                        store.updateGroup(copy)
                                    } label: {
                                        Text(emoji)
                                            .font(.title3)
                                            .frame(width: 36, height: 36)
                                            .background(
                                                binding.wrappedValue.icon == emoji
                                                    ? Color(hex: binding.wrappedValue.color).opacity(0.25)
                                                    : AppColors.subtleFill,
                                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }

                Section {
                    Button {
                        _ = store.createRoutine(fromGroup: binding.wrappedValue)
                        createdRoutine = true
                    } label: {
                        Label("Make a routine from this group", systemImage: "list.bullet.rectangle")
                    }
                    .disabled(binding.wrappedValue.exerciseIds.isEmpty)

                    if !isCustom {
                        Button {
                            _ = store.duplicateGroup(group)
                            dismiss()
                        } label: {
                            Label("Duplicate as my group", systemImage: "plus.square.on.square")
                        }
                    }
                }

                Section("Exercises") {
                    let exercises = binding.wrappedValue.exerciseIds.compactMap { Library.shared.exercise(id: $0) }
                    ForEach(exercises) { ex in
                        NavigationLink(value: ex) {
                            ExerciseRow(exercise: ex)
                        }
                    }
                    .onDelete(perform: isCustom ? { offsets in
                        var copy = binding.wrappedValue
                        copy.exerciseIds.remove(atOffsets: offsets)
                        store.updateGroup(copy)
                    } : nil)

                    if isCustom {
                        Button {
                            picking = true
                        } label: {
                            Label("Add exercise", systemImage: "plus.circle.fill")
                        }
                    }
                }

                if isCustom {
                    Section {
                        Button(role: .destructive) {
                            store.deleteGroup(id: groupId)
                            dismiss()
                        } label: {
                            Label("Delete group", systemImage: "trash")
                        }
                    }
                }
            }
            .navigationTitle("\(binding.wrappedValue.icon) \(binding.wrappedValue.name)")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $picking) {
                ExercisePicker { exId in
                    store.addExercise(exId, toGroup: groupId)
                }
            }
            .alert("Routine created", isPresented: $createdRoutine) {
                Button("Open Routines") {
                    router.tab = 1
                }
                Button("OK", role: .cancel) {}
            } message: {
                Text("“\(binding.wrappedValue.name)” is now in your routines, ready to adjust sets and rest.")
            }
        } else {
            ContentUnavailableView("Group not found", systemImage: "exclamationmark.triangle")
        }
    }
}
