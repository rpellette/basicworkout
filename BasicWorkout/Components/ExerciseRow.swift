import SwiftUI

struct ExerciseRow: View {
    let exercise: Exercise

    var body: some View {
        HStack(spacing: 12) {
            FigureView(frames: exercise.frames, playing: false)
                .frame(width: 48, height: 48)
                .background(AppColors.subtleFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(exercise.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)

                HStack(spacing: 6) {
                    Text(Library.shared.categoryLabel(for: exercise.category))
                    if !exercise.muscles.isEmpty {
                        Text("·")
                        Text(exercise.muscles.prefix(2).joined(separator: ", "))
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            Spacer(minLength: 4)

            if exercise.kind == "time", let secs = exercise.defaultSeconds {
                Text("\(secs)s")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            } else if let reps = exercise.defaultReps {
                Text("\(reps) reps")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
