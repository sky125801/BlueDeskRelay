import Foundation

/// 滚动文件日志：`~/Library/Logs/BlueDeskRelay.log`
///
/// 菜单栏应用出问题时用户很难去 Console 翻统一日志，而「连接频繁断开」这类问题
/// 没有时间线就完全无从判断（是手机没回心跳、通道被拆、还是 ACL 掉了）。
/// 这里把连接生命周期相关的关键事件落盘，超过 1 MB 轮转一份 `.1`，最多留两份。
///
/// 写盘在专用串行队列上做，绝不阻塞调用方（调用方常在主线程）。
enum RelayLog {

    private static let queue = DispatchQueue(label: "bluedesk.relay.log")
    private static let maxBytes = 1024 * 1024

    /// 日志文件路径（首次访问时创建目录）
    static var fileURL: URL {
        let logs = FileManager.default
            .urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Logs", isDirectory: true)
        try? FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)
        return logs.appendingPathComponent("BlueDeskRelay.log")
    }

    /// 记一行（同时写 NSLog，方便用 Console 实时看）
    static func write(_ message: String) {
        NSLog("%@", message)
        queue.async { append(message) }
    }

    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm:ss.SSS"
        return f
    }()

    private static func append(_ message: String) {
        guard let data = "\(stamp.string(from: Date())) \(message)\n".data(using: .utf8) else { return }
        let url = fileURL

        if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
           let size = attrs[.size] as? Int, size > maxBytes {
            rotate(url)
        }

        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            handle.write(data)
        } else {
            try? data.write(to: url)   // 文件不存在时创建
        }
    }

    private static func rotate(_ url: URL) {
        let old = url.deletingPathExtension().appendingPathExtension("1.log")
        try? FileManager.default.removeItem(at: old)
        try? FileManager.default.moveItem(at: url, to: old)
    }
}
