import Foundation

/// What an extractor could determine about a file, before `BookImporter` applies the
/// filename-fallback rule (DW-2.5) and assembles a `Book`.
struct ImportedMetadata {
    var title: String? = nil
    var author: String? = nil
    var coverData: Data? = nil
}

extension String {
    /// nil for empty/whitespace-only strings, so blank metadata fields fall back to the
    /// filename the same way genuinely missing metadata does (DW-2.5).
    var nonBlankTrimmed: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
