import Foundation

/// 轻量 HTML 工具：正则提取 + 实体解码。零第三方依赖。
enum HTML {
    static func matches(_ pattern: String, in text: String) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { m in
            (0..<m.numberOfRanges).map { i in
                m.range(at: i).location == NSNotFound ? "" : ns.substring(with: m.range(at: i))
            }
        }
    }

    static func first(_ pattern: String, in text: String) -> String? {
        matches(pattern, in: text).first?.dropFirst().first
    }

    static func decodeEntities(_ s: String) -> String {
        var out = s
        let map = ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"",
                   "&#39;": "'", "&apos;": "'", "&nbsp;": " "]
        for (k, v) in map { out = out.replacingOccurrences(of: k, with: v) }
        // &#12345; 数字实体
        for m in matches(#"&#(\d+);"#, in: out) where m.count > 1 {
            if let n = UInt32(m[1]), let scalar = UnicodeScalar(n) {
                out = out.replacingOccurrences(of: m[0], with: String(scalar))
            }
        }
        return out
    }

    static func stripTags(_ s: String) -> String {
        decodeEntities(s.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression))
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 相对/协议相对 URL 补全
    static func absolute(_ raw: String, base: URL) -> String {
        let s = decodeEntities(raw).trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("//") { return "https:" + s }
        if s.hasPrefix("http://") || s.hasPrefix("https://") { return s }
        return URL(string: s, relativeTo: base)?.absoluteString ?? s
    }

    static func isImageURL(_ s: String) -> Bool {
        let lower = s.lowercased()
        return [".jpg", ".jpeg", ".png", ".webp", ".gif", "cover-"].contains { lower.contains($0) }
    }

    static func isStreamURL(_ s: String) -> Bool {
        let lower = s.lowercased()
        return (lower.contains(".m3u8") || lower.contains(".mp4")) && !isImageURL(s)
    }

    /// 番号提取，如 SNOS-558 / FC2-PPV-1234567
    static func code(from title: String) -> String {
        first(#"\b([A-Z]{2,6}-\d{2,7})\b"#, in: title.uppercased()) ?? ""
    }

    static func durationSeconds(_ text: String) -> Int {
        // 02:30:00 或 130:00
        guard let m = matches(#"(\d{1,2}):(\d{2})(?::(\d{2}))?"#, in: text).first, m.count > 2 else { return 0 }
        if m.count > 3, !m[3].isEmpty {
            return (Int(m[1]) ?? 0) * 3600 + (Int(m[2]) ?? 0) * 60 + (Int(m[3]) ?? 0)
        }
        return (Int(m[1]) ?? 0) * 60 + (Int(m[2]) ?? 0)
    }
}
