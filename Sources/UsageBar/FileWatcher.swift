import CoreServices
import Foundation
import UsageCore

/// Watches the tools' log folders with FSEvents. No polling: the app sleeps until a tool
/// writes, and the kernel batches events for `latency` seconds before waking it.
final class FileWatcher {
    private var stream: FSEventStreamRef?
    private let roots: [(path: String, tool: Tool)]
    private let handler: (Tool) -> Void
    private let queue = DispatchQueue(label: "UsageBar.FileWatcher", qos: .utility)

    init(roots: [String: Tool], latency: CFTimeInterval = 3, handler: @escaping (Tool) -> Void) {
        self.roots = roots.map { ($0.key.hasSuffix("/") ? $0.key : $0.key + "/", $0.value) }
        self.handler = handler
        guard !roots.isEmpty else { return }

        var ctx = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                       retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, count, paths, _, _ in
            guard let info else { return }
            let me = Unmanaged<FileWatcher>.fromOpaque(info).takeUnretainedValue()
            let list = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String] ?? []
            var tools = Set<Tool>()
            for p in list.prefix(count) {
                for r in me.roots where (p + "/").hasPrefix(r.path) || p.hasPrefix(r.path) { tools.insert(r.tool) }
            }
            tools.forEach(me.handler)
        }
        let flags = UInt32(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagIgnoreSelf)
        stream = FSEventStreamCreate(kCFAllocatorDefault, callback, &ctx, Array(roots.keys) as CFArray,
                                     FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency, flags)
        if let stream {
            FSEventStreamSetDispatchQueue(stream, queue)
            FSEventStreamStart(stream)
        }
    }

    deinit {
        if let stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
        }
    }
}
