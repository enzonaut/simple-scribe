import SimpleScribeCore

/// PB-4: when an import (initiated from one tab) contains a book whose format belongs to
/// the *other* tab -- an m4b picked while on the Books tab, say -- the user must not be
/// left wondering where it went. `ImportStatusBanner` appends this hint under its normal
/// "Imported N books" line whenever it applies; `nil` means every imported book already
/// landed in `currentTab`, so there is nothing to call out.
enum ImportDestinationHint {
    static func text(for imported: [Book], currentTab: LibraryTab) -> String? {
        let elsewhere = imported.filter { !currentTab.formats.contains($0.format) }
        guard !elsewhere.isEmpty else { return nil }

        // With exactly two tabs, every book not in `currentTab` belongs to the same other
        // tab -- no need to bucket by which "other" tab each book landed in.
        let otherTab: LibraryTab = currentTab == .books ? .audio : .books
        let count = elsewhere.count
        let noun = count == 1 ? "book" : "books"
        return "\(count) \(noun) went to the \(otherTab.title) tab."
    }
}
