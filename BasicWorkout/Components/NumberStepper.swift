import SwiftUI

struct NumberStepper: View {
    let title: String
    @Binding var value: Int
    var range: ClosedRange<Int>
    var step: Int = 1
    var format: (Int) -> String = { "\($0)" }

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            HStack(spacing: 12) {
                Button {
                    value = max(range.lowerBound, value - step)
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(value <= range.lowerBound ? Color.secondary.opacity(0.35) : AppColors.accent)
                }
                .buttonStyle(.plain)
                .disabled(value <= range.lowerBound)

                Text(format(value))
                    .font(.body.weight(.semibold).monospacedDigit())
                    .frame(minWidth: 56, alignment: .center)

                Button {
                    value = min(range.upperBound, value + step)
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(value >= range.upperBound ? Color.secondary.opacity(0.35) : AppColors.accent)
                }
                .buttonStyle(.plain)
                .disabled(value >= range.upperBound)
            }
        }
    }
}
