import Foundation

enum ExportFormat: String, CaseIterable {
    case xlsx, csv

    var mime: String {
        self == .xlsx ? "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" : "text/csv"
    }

    func filename(ledger: Ledger, filter: EntryFilter) throws -> String {
        guard let start = filter.start, let end = filter.end else { throw EntryError.exportRange }
        let forbidden = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters)
        let name = ledger.name.components(separatedBy: forbidden).joined(separator: "_")
        let first = LedgerTime.label(start, format: "yyyyMMdd")
        let last = LedgerTime.label(end.addingTimeInterval(-1), format: "yyyyMMdd")
        return "Kethe_\(name)_\(first)_\(last).\(rawValue)"
    }
}

// The session owns the download until the share sheet releases it.
final class ExportFile: Decodable, Identifiable, Sendable {
    let folder: URL
    let format: ExportFormat
    var url: URL { folder.appending(path: "transactions." + format.rawValue) }

    init(from decoder: Decoder) throws { throw APIError.invalidResponse }

    init(source: URL, format: ExportFormat, mime: String?) throws {
        guard mime == format.mime else { throw APIError.invalidResponse }
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        let prefix = format == .xlsx ? Data([80, 75, 3, 4]) : Data("\u{feff}记账日期,记账时间,流水类型,".utf8)
        guard try input.read(upToCount: prefix.count) == prefix else { throw APIError.invalidResponse }
        let size = try input.seekToEnd()
        let tail = format == .xlsx ? 22 : 2
        guard size >= prefix.count + tail else { throw APIError.invalidResponse }
        try input.seek(toOffset: size - UInt64(tail))
        let suffix = format == .xlsx ? Data([80, 75, 5, 6]) : Data([13, 10])
        guard try input.read(upToCount: suffix.count) == suffix else { throw APIError.invalidResponse }
        self.format = format
        folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        try FileManager.default.moveItem(at: source, to: url)
    }

    func rename(_ name: String) throws -> URL {
        let destination = folder.appending(path: name)
        try FileManager.default.moveItem(at: url, to: destination)
        return destination
    }

    deinit { try? FileManager.default.removeItem(at: folder) }
}
