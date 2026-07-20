import SwiftUI

struct CourseCompleteView: View {
    let courseTitle: String
    let correctCount: Int
    let totalCount: Int
    let missedNames: [String]
    let onReplay: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Text(courseTitle).font(.headline).foregroundStyle(.secondary)

            Text("Course Complete").font(.largeTitle.bold())

            Text("\(correctCount) / \(totalCount)").font(.system(size: 56, weight: .bold, design: .rounded))
                .foregroundStyle(correctCount == totalCount ? Color.green : Color.primary)

            Text("correct").font(.subheadline).foregroundStyle(.secondary).offset(y: -12)

            if !missedNames.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    Text("Missed").font(.caption.bold()).foregroundStyle(.secondary)
                    ForEach(missedNames, id: \.self) { name in Text("• \(name)").font(.callout) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }

            Button("Play Again", action: onReplay).buttonStyle(.borderedProminent).controlSize(.large).padding(.top, 4)
        }.padding(28).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24)).shadow(
            color: .black.opacity(0.2), radius: 24, y: 8
        ).padding(.horizontal, 32).frame(maxWidth: 500)
    }
}
