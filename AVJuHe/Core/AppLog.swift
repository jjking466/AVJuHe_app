import Foundation

/// 运行日志：内存环形缓冲 + 文件持久化，可查看/复制/导出。
/// 不记录密码、Cookie 值、播放流 token（URL 只记 host+path）。
final class AppLog {
    static let shared = AppLog()
    private let queue = DispatchQueue(label: "avjuhe.log")
    private var lines: [String] = []
    private let maxLines = 2000
    private let formatter: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "MM-dd HH:mm:ss.SSS"; return f
    }()

    private var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("avjuhe.log")
    }

    func log(_ tag: String, _ message: String) {
        let line = "\(formatter.string(from: Date())) [\(tag)] \(message)"
        queue.async {
            self.lines.append(line)
            if self.lines.count > self.maxLines {
                self.lines.removeFirst(self.lines.count - self.maxLines)
            }
            if let data = (line + "\n").data(using: .utf8) {
                if let handle = try? FileHandle(forWritingTo: self.fileURL) {
                    handle.seekToEndOfFile(); handle.write(data); try? handle.close()
                } else {
                    try? data.write(to: self.fileURL)
                }
            }
        }
    }

    func all() -> String {
        queue.sync { lines.joined(separator: "\n") }
    }

    func clear() {
        queue.async {
            self.lines.removeAll()
            try? FileManager.default.removeItem(at: self.fileURL)
        }
    }

    /// URL 脱敏：只留 host+path
    static func safe(_ urlString: String) -> String {
        guard let u = URL(string: urlString) else { return "(bad url)" }
        return (u.host ?? "") + u.path
    }
}
