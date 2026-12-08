import SwiftUI

/// What the Full Version adds, as a card of icon rows. Keep it in step with the premium courses
/// in `CourseCatalogue`.
struct FullVersionFeatures: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Self.features) { feature in
                featureRow(feature)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14))
    }

    private func featureRow(_ feature: Feature) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: feature.systemImage)
                .font(.headline)
                .foregroundStyle(.tint)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 3) {
                Text(feature.title)
                    .font(.headline)
                Text(feature.description)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private struct Feature: Identifiable {
        let id: String
        let systemImage: String
        let title: LocalizedStringResource
        let description: LocalizedStringResource
    }

    private static let features = [
        Feature(
            id: "capitals",
            systemImage: "building.columns.fill",
            title: "Capitals worldwide",
            description: "Asia, Africa, the Americas and Oceania, plus US state and Canadian capitals"
        ),
        Feature(
            id: "us-states",
            systemImage: "map.fill",
            title: "US states",
            description: "All 50 states"
        ),
        Feature(
            id: "canadian-provinces",
            systemImage: "leaf.fill",
            title: "Canadian provinces",
            description: "Provinces and territories"
        ),
        Feature(
            id: "uk-ireland-counties",
            systemImage: "globe.europe.africa.fill",
            title: "UK & Ireland counties",
            description: "English, Welsh and Irish counties, and Scottish council areas"
        )
    ]
}

#Preview(traits: .sizeThatFitsLayout) {
    FullVersionFeatures()
        .padding()
}
