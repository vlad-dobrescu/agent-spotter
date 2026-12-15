import Foundation

/// Reads and writes event streams as JSON Lines (one `EventRecord` per line).
/// Lines that are not event records (tap status lines, blanks) are skipped.
public enum JSONL {
    public static func decode(_ data: Data) -> [EventRecord] {
        let decoder = JSONDecoder()
        return data.split(separator: UInt8(ascii: "\n")).compactMap { line in
            try? decoder.decode(EventRecord.self, from: Data(line))
        }
    }

    public static func read(from url: URL) throws -> [EventRecord] {
        decode(try Data(contentsOf: url))
    }

    public static func encode(_ events: [EventRecord]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var out = Data()
        for e in events {
            out.append(try encoder.encode(e))
            out.append(UInt8(ascii: "\n"))
        }
        return out
    }
}
