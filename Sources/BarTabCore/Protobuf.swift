import Foundation
import SQLite3

/// Just enough protobuf wire-format reading for Antigravity's records. There is no
/// published .proto, so fields are addressed by number (see docs/DATA-SOURCES.md).
enum Protobuf {
    enum Value {
        case varint(UInt64)
        case bytes(ArraySlice<UInt8>)
        case fixed64(UInt64)
        case fixed32(UInt32)

        var uint: UInt64? { if case .varint(let v) = self { return v }; return nil }
        var data: ArraySlice<UInt8>? { if case .bytes(let b) = self { return b }; return nil }
        var string: String? { data.flatMap { String(bytes: $0, encoding: .utf8) } }
    }

    static func varint(_ b: ArraySlice<UInt8>, _ i: inout Int) -> UInt64? {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while i < b.endIndex, shift < 64 {
            let c = b[i]; i += 1
            result |= UInt64(c & 0x7F) << shift
            if c < 0x80 { return result }
            shift += 7
        }
        return nil
    }

    /// Decodes one message level. Returns nil when the bytes are not a valid message.
    static func fields(_ b: ArraySlice<UInt8>) -> [(Int, Value)]? {
        var out: [(Int, Value)] = []
        var i = b.startIndex
        while i < b.endIndex {
            guard let key = varint(b, &i) else { return nil }
            let field = Int(key >> 3)
            guard field > 0 else { return nil }
            switch key & 7 {
            case 0:
                guard let v = varint(b, &i) else { return nil }
                out.append((field, .varint(v)))
            case 1:
                guard i + 8 <= b.endIndex else { return nil }
                var v: UInt64 = 0
                for k in 0..<8 { v |= UInt64(b[i + k]) << (8 * UInt64(k)) }
                i += 8; out.append((field, .fixed64(v)))
            case 2:
                guard let n = varint(b, &i), n <= UInt64(b.endIndex - i) else { return nil }
                let end = i + Int(n)
                out.append((field, .bytes(b[i..<end]))); i = end
            case 5:
                guard i + 4 <= b.endIndex else { return nil }
                var v: UInt32 = 0
                for k in 0..<4 { v |= UInt32(b[i + k]) << (8 * UInt32(k)) }
                i += 4; out.append((field, .fixed32(v)))
            default:
                return nil
            }
        }
        return out
    }

    static func first(_ f: [(Int, Value)], _ n: Int) -> Value? { f.first { $0.0 == n }?.1 }
    static func all(_ f: [(Int, Value)], _ n: Int) -> [Value] { f.filter { $0.0 == n }.map(\.1) }

    /// Depth-first search for the first string value that starts with `prefix`.
    static func findString(_ b: ArraySlice<UInt8>, prefix: String, depth: Int = 0) -> String? {
        guard depth < 6, let f = fields(b) else { return nil }
        for (_, v) in f {
            guard let d = v.data else { continue }
            if let s = String(bytes: d, encoding: .utf8), s.hasPrefix(prefix) { return s }
            if let s = findString(d, prefix: prefix, depth: depth + 1) { return s }
        }
        return nil
    }
}

/// Walks a protobuf message stored in a SQLite blob without loading it.
/// Antigravity keeps the whole prompt (often 400 KB+) in the same record as the 132-byte usage
/// block; jumping over length-prefixed fields reads a few hundred bytes instead.
final class BlobWalker {
    private let blob: OpaquePointer
    let size: Int

    init?(db: OpaquePointer, table: String, column: String, rowid: Int64) {
        var b: OpaquePointer?
        guard sqlite3_blob_open(db, "main", table, column, rowid, 0, &b) == SQLITE_OK, let b else { return nil }
        blob = b
        size = Int(sqlite3_blob_bytes(b))
    }

    deinit { sqlite3_blob_close(blob) }

    func read(_ offset: Int, _ count: Int) -> [UInt8]? {
        guard offset >= 0, count >= 0, offset + count <= size else { return nil }
        var buf = [UInt8](repeating: 0, count: count)
        let rc = buf.withUnsafeMutableBytes { sqlite3_blob_read(blob, $0.baseAddress, Int32(count), Int32(offset)) }
        return rc == SQLITE_OK ? buf : nil
    }

    private func varint(at offset: inout Int) -> UInt64? {
        guard let head = read(offset, min(10, size - offset)) else { return nil }
        var i = head.startIndex
        guard let v = Protobuf.varint(head[...], &i) else { return nil }
        offset += i
        return v
    }

    /// Visits the fields of the message in [start, end). For length-delimited fields the
    /// visitor gets (field, payloadOffset, payloadLength); other fields are skipped.
    /// Return false from the visitor to stop.
    func walk(from start: Int, to end: Int, _ visit: (Int, Int, Int) -> Bool) {
        var off = start
        while off < end {
            guard let key = varint(at: &off) else { return }
            switch key & 7 {
            case 0: guard varint(at: &off) != nil else { return }
            case 1: off += 8
            case 5: off += 4
            case 2:
                guard let n = varint(at: &off), off + Int(n) <= end else { return }
                if !visit(Int(key >> 3), off, Int(n)) { return }
                off += Int(n)
            default: return
            }
        }
    }
}
