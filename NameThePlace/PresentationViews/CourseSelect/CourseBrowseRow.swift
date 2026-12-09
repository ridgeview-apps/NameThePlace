import SwiftUI

/// A course-picker row: icon, title, subtitle, and an optional lock and chevron. Category rows
/// show it as a card; the Continue row draws its own card around it and the row's menu.
struct CourseBrowseRow: View {
    let title: Text
    let subtitle: Text
    let symbol: String
    var showsLock = false
    var showsChevron = true
    var appliesBackground = true

    var body: some View {
        if appliesBackground {
            row.courseCardBackground()
        } else {
            row
        }
    }

    private var row: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.title2).frame(width: 28)
                .foregroundStyle(.correctGreen)
            VStack(alignment: .leading, spacing: 2) {
                title.font(.headline).foregroundStyle(.primary)
                subtitle.font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
            }
            Spacer()
            if showsLock {
                Image(systemName: "lock.fill").foregroundStyle(.tertiary)
            }
            if showsChevron {
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

#Preview(traits: .sizeThatFitsLayout) {
    VStack(spacing: 10) {
        CourseBrowseRow(
            title: Text(verbatim: "Countries"),
            subtitle: Text(verbatim: "Every continent"),
            symbol: "globe.europe.africa.fill"
        )
        CourseBrowseRow(
            title: Text(verbatim: "Capitals"),
            subtitle: Text(verbatim: "Europe free · 7 more"),
            symbol: "building.columns.fill",
            showsLock: true
        )
    }
    .padding()
    .pickerBackground()
}
