import Foundation

/// Reads a JSONL file from a byte offset, handing over only the lines worth parsing.
///
/// Some tool logs are hundreds of megabytes with single lines of several megabytes, so:
/// - the file is read in fixed 1 MiB chunks (bounded memory);
/// - each line is judged by its first `prefixLength` bytes; a line that is not wanted is
///   skipped to its newline without being copied;
/// - a trailing line without a newline is left for the next pass (it is still being written).
public struct LineScanner {
    public static let chunkSize = 1 << 20

    /// - Parameters:
    ///   - prefixLength: bytes inspected before deciding; `Int.max` means "decide on the whole line".
    ///   - wants: decides from the line's first bytes (or the whole line).
    ///   - onLine: receives each wanted, complete line (without the newline).
    /// - Returns: the offset just after the last complete line read.
    public static func scan(path: String, from start: Int64, prefixLength: Int,
                            wants: (UnsafeRawBufferPointer) -> Bool,
                            onLine: (UnsafeRawBufferPointer) throws -> Void) throws -> Int64 {
        let fd = open(path, O_RDONLY | O_CLOEXEC)
        guard fd >= 0 else { throw SQLiteError(message: "cannot open \(path)") }
        defer { close(fd) }
        // Tell the kernel we read straight through once; pages need not stay cached.
        _ = fcntl(fd, F_RDAHEAD, 1)
        _ = fcntl(fd, F_NOCACHE, 1)

        let chunk = UnsafeMutableRawPointer.allocate(byteCount: chunkSize, alignment: 16)
        defer { chunk.deallocate() }

        var fileOffset = start          // offset of the next byte to read
        var lineStart = start           // offset where the current line began
        var line = [UInt8]()            // current line, while undecided or wanted
        enum Mode { case undecided, keep, skip }
        var mode = Mode.undecided

        func decide() {
            let ok = line.withUnsafeBytes { buf in
                wants(UnsafeRawBufferPointer(rebasing: buf[0..<min(buf.count, prefixLength)]))
            }
            if ok { mode = .keep } else { mode = .skip; line.removeAll(keepingCapacity: line.capacity <= 1 << 16) }
        }

        while true {
            let n = pread(fd, chunk, chunkSize, off_t(fileOffset))
            if n < 0 { throw SQLiteError(message: "read failed \(path)") }
            if n == 0 { break }
            var i = 0
            while i < n {
                let rest = n - i
                let nlPtr = memchr(chunk + i, Int32(UInt8(ascii: "\n")), rest)
                let segEnd = nlPtr.map { $0 - chunk } ?? n       // index of newline, or end of chunk
                let seg = UnsafeRawBufferPointer(start: chunk + i, count: segEnd - i)

                if mode != .skip {
                    line.append(contentsOf: seg)
                    if mode == .undecided && line.count >= prefixLength { decide() }
                }
                if nlPtr != nil {
                    if mode == .undecided { decide() }
                    if mode == .keep, !line.isEmpty {
                        try line.withUnsafeBytes { try onLine($0) }
                    }
                    line.removeAll(keepingCapacity: line.capacity <= 1 << 16)
                    mode = .undecided
                    lineStart = fileOffset + Int64(segEnd + 1)
                    i = segEnd + 1
                } else {
                    i = n
                }
            }
            fileOffset += Int64(n)
        }
        return lineStart
    }

    /// True when `needle` occurs in `hay`.
    public static func contains(_ hay: UnsafeRawBufferPointer, _ needle: StaticString) -> Bool {
        guard hay.count >= needle.utf8CodeUnitCount, let base = hay.baseAddress else { return false }
        return memmem(base, hay.count, needle.utf8Start, needle.utf8CodeUnitCount) != nil
    }
}

/// Small helpers to read decoded JSON without ceremony.
extension Dictionary where Key == String, Value == Any {
    func dict(_ k: String) -> [String: Any]? { self[k] as? [String: Any] }
    func str(_ k: String) -> String? { self[k] as? String }
    func int(_ k: String) -> Int64? {
        switch self[k] {
        case let n as NSNumber: return n.int64Value
        case let s as String: return Int64(s)
        default: return nil
        }
    }
    func double(_ k: String) -> Double? { (self[k] as? NSNumber)?.doubleValue }
}

enum JSON {
    static func object(_ bytes: UnsafeRawBufferPointer) -> [String: Any]? {
        let data = Data(bytesNoCopy: UnsafeMutableRawPointer(mutating: bytes.baseAddress!), count: bytes.count, deallocator: .none)
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private static let isoFrac: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let iso = ISO8601DateFormatter()

    static func date(_ s: String?) -> Date? {
        guard let s else { return nil }
        return isoFrac.date(from: s) ?? iso.date(from: s)
    }
}

/// Signature of a file used to notice it changed or was replaced.
func fileSignature(_ path: String) -> (signature: String, size: Int64)? {
    var st = stat()
    guard stat(path, &st) == 0 else { return nil }
    return ("\(st.st_ino)-\(st.st_size)-\(st.st_mtimespec.tv_sec).\(st.st_mtimespec.tv_nsec)", Int64(st.st_size))
}

func inode(_ path: String) -> UInt64? {
    var st = stat()
    guard stat(path, &st) == 0 else { return nil }
    return UInt64(st.st_ino)
}

/// Finds files under `root` (recursively) whose name passes `match`.
func findFiles(under root: String, match: (String) -> Bool) -> [String] {
    guard let e = FileManager.default.enumerator(at: URL(fileURLWithPath: root, isDirectory: true),
                                                 includingPropertiesForKeys: [.isRegularFileKey],
                                                 options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
    var out: [String] = []
    for case let url as URL in e where match(url.lastPathComponent) {
        out.append(url.path)
    }
    return out
}
