import SwiftUI

struct ExerciseInstructions: View {
    let exercise: Exercise

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if !exercise.summary.isEmpty {
                Text(exercise.summary)
                    .font(.body)
                    .foregroundStyle(.secondary)
            }

            if !exercise.steps.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("How to do it")
                        .font(.headline)

                    ForEach(Array(exercise.steps.enumerated()), id: \.offset) { idx, step in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(idx + 1)")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(.white)
                                .frame(width: 22, height: 22)
                                .background(AppColors.accent, in: Circle())

                            Text(step)
                                .font(.subheadline)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }

            if !exercise.tips.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Tips")
                        .font(.headline)

                    ForEach(exercise.tips, id: \.self) { tip in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "checkmark.circle")
                                .foregroundStyle(.green)
                                .font(.subheadline)
                                .padding(.top, 2)
                            Text(tip)
                                .font(.subheadline)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }

            if !exercise.mistakes.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Common mistakes")
                        .font(.headline)

                    ForEach(exercise.mistakes, id: \.self) { mistake in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "xmark.circle")
                                .foregroundStyle(.red)
                                .font(.subheadline)
                                .padding(.top, 2)
                            Text(mistake)
                                .font(.subheadline)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }

            Text("General guidance, not medical advice. Stop if something hurts.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.top, 4)
        }
    }
}
