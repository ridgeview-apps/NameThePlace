import Foundation
import Testing

/// Checks the source string catalog, so text added without a symbol key fails here rather than
/// shipping untranslatable. Xcode adds any plain literal (e.g. `Text("Hello")`) to the catalog
/// when it builds, which these tests then catch.
struct StringCatalogTests {
    private struct Catalog: Decodable {
        let strings: [String: Entry]
    }

    private struct Entry: Decodable {
        let comment: String?
        let extractionState: String?
        let shouldTranslate: Bool?
        let localizations: [String: Localization]?
    }

    private struct Localization: Decodable {
        let stringUnit: StringUnit?
        let variations: Variations?
    }

    private struct Variations: Decodable {
        let plural: [String: Localization]?
    }

    private struct StringUnit: Decodable {
        let value: String
    }

    private static func loadCatalog() throws -> Catalog {
        let url = URL(filePath: #filePath)
            .deletingLastPathComponent()
            .appending(path: "../NameThePlace/Resources/Localizable.xcstrings")
        return try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: url))
    }

    /// Debug-only text is marked "Don't translate" in the catalog instead of getting a symbol key.
    private static func translatableEntries() throws -> [(key: String, entry: Entry)] {
        try loadCatalog().strings
            .filter { $0.value.shouldTranslate != false }
            .map { (key: $0.key, entry: $0.value) }
    }

    @Test func everyTranslatableStringUsesASymbolKey() throws {
        let extracted = try Self.translatableEntries()
            .filter { $0.entry.extractionState != "manual" }
            .map(\.key)

        #expect(extracted.isEmpty, "Use a symbol key, or mark debug-only text \"Don't translate\"")
    }

    @Test func noStringIsStale() throws {
        let stale = try Self.loadCatalog().strings
            .filter { $0.value.extractionState == "stale" }
            .map(\.key)

        #expect(stale.isEmpty, "Remove strings the code no longer uses")
    }

    @Test func everyTranslatableStringHasEnglishTextAndAComment() throws {
        for (key, entry) in try Self.translatableEntries() {
            let english = entry.localizations?["en"]
            let value = english?.stringUnit?.value ?? english?.variations?.plural?["other"]?.stringUnit?.value

            #expect(value?.isEmpty == false, "\(key) has no English text")
            #expect(entry.comment?.isEmpty == false, "\(key) has no translator comment")
        }
    }
}
