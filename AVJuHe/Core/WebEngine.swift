import Foundation
import WebKit

/// WKWebView 提取引擎：直连失败时加载原站页过验证，JS 提取 DOM 条目/详情。
/// 与直连共用同一 UA；提取结果再经 Kotlin 版同等规则过滤（导航/广告/图片当流）。
@MainActor
final class WebEngine: NSObject, WKNavigationDelegate {
    static let shared = WebEngine()
    private var webView: WKWebView?
    private var continuation: CheckedContinuation<Bool, Never>?
    private var timeoutTask: Task<Void, Never>?

    private func makeWebView() -> WKWebView {
        if let webView { return webView }
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: config)
        wv.customUserAgent = DirectEngine.userAgent
        wv.navigationDelegate = self
        webView = wv
        return wv
    }

    /// 加载并等待页面完成（或超时），返回是否到达目标域
    func load(_ url: URL, timeout: TimeInterval = 25) async -> Bool {
        let wv = makeWebView()
        return await withCheckedContinuation { cont in
            continuation = cont
            timeoutTask?.cancel()
            timeoutTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                self?.finish(false)
            }
            wv.load(URLRequest(url: url, timeoutInterval: timeout))
        }
    }

    private func finish(_ ok: Bool) {
        timeoutTask?.cancel()
        continuation?.resume(returning: ok)
        continuation = nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // 给懒加载一点时间
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            self?.finish(true)
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finish(false)
    }

    func evaluate(_ js: String) async -> Any? {
        guard let webView else { return nil }
        return try? await webView.evaluateJavaScript(js)
    }

    var currentURL: URL? { webView?.url }

    /// 列表提取 JS：返回 JSON 字符串 [{title, href, cover, duration}]
    static let listJS = """
    (() => {
      const out = []; const seen = new Set();
      document.querySelectorAll('a[href]').forEach(a => {
        const href = a.href; if (!href || seen.has(href)) return;
        const img = a.querySelector('img');
        const title = (a.title || (img && img.alt) || a.textContent || '').trim();
        if (!img || title.length < 4) return;
        seen.add(href);
        out.push({title: title.slice(0, 200), href: href,
                  cover: img.dataset.src || img.dataset.original || img.src || '',
                  duration: (a.textContent.match(/\\d{1,2}:\\d{2}(:\\d{2})?/) || [''])[0]});
      });
      return JSON.stringify(out.slice(0, 80));
    })()
    """

    /// 详情提取 JS：流/embed/女优/标签/预览图
    static let detailJS = """
    (() => {
      const streams = new Set(), embeds = new Set(), images = new Set();
      const pushStream = u => { if (u && /\\.(m3u8|mp4)/i.test(u) && !/\\.(jpg|jpeg|png|webp)/i.test(u)) streams.add(u); };
      document.querySelectorAll('video, source').forEach(v => pushStream(v.src || v.currentSrc));
      document.querySelectorAll('iframe').forEach(f => { const s = f.src || f.dataset.src; if (s) embeds.add(s); });
      const html = document.documentElement.innerHTML;
      (html.match(/https?:[^"'\\s]+\\.(?:m3u8|mp4)[^"'\\s]*/gi) || []).forEach(pushStream);
      try { performance.getEntriesByType('resource').forEach(r => pushStream(r.name)); } catch (e) {}
      document.querySelectorAll('img').forEach(i => {
        const s = i.dataset.src || i.dataset.original || i.src;
        if (s && /\\.(jpg|jpeg|png|webp)/i.test(s)) images.add(s);
      });
      const actresses = [], tags = [];
      document.querySelectorAll('a[href]').forEach(a => {
        const t = (a.textContent || '').trim();
        if (!t || t.length > 30) return;
        if (/actress|actor|star|model/i.test(a.href)) actresses.push({name: t, href: a.href});
        if (/tag|category|genre/i.test(a.href)) tags.push(t);
      });
      const desc = (document.querySelector('meta[name="description"],meta[property="og:description"]') || {}).content || '';
      return JSON.stringify({streams: [...streams], embeds: [...embeds],
        images: [...images].slice(0, 20), actresses: actresses.slice(0, 12),
        tags: [...new Set(tags)].slice(0, 20), description: desc});
    })()
    """

    func listViaWeb(site: Site, url: URL) async throws -> ListResult {
        AppLog.shared.log(site.name, "WebView 列表 \(AppLog.safe(url.absoluteString))")
        _ = await load(url)
        // 滚动触发懒加载（Jable 中文搜索等）
        _ = await evaluate("window.scrollTo(0, document.body.scrollHeight); true")
        try? await Task.sleep(nanoseconds: 800_000_000)
        guard let raw = await evaluate(Self.listJS) as? String,
              let data = raw.data(using: .utf8),
              let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: String]] else {
            throw SiteError.empty("WebView 提取失败")
        }
        var items: [VideoItem] = []
        for row in rows {
            guard let href = row["href"], let title = row["title"] else { continue }
            guard href.range(of: site.detailPattern, options: [.regularExpression, .caseInsensitive]) != nil,
                  !DirectEngine.isNavTitle(title) else { continue }
            items.append(VideoItem(siteId: site.id, siteName: site.name, title: title,
                                   coverURL: row["cover"] ?? "", detailURL: href,
                                   duration: row["duration"] ?? "", code: HTML.code(from: title)))
        }
        AppLog.shared.log(site.name, "WebView 列表 \(items.count) 条")
        if items.isEmpty { throw SiteError.empty("WebView 列表为空，可能需完成验证") }
        return ListResult(items: Array(items.prefix(10)), totalPages: 0, totalCount: 0)
    }

    func detailViaWeb(site: Site, item: VideoItem) async throws -> VideoDetail {
        guard let url = URL(string: item.detailURL) else { throw SiteError.network("详情地址无效") }
        AppLog.shared.log(site.name, "WebView 详情 \(AppLog.safe(item.detailURL))")
        _ = await load(url)
        // 轮询等流出现，最多约 12 秒；无源也返回详情走原站页
        var detail = VideoDetail(item: item)
        for _ in 0..<8 {
            if let raw = await evaluate(Self.detailJS) as? String,
               let data = raw.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                detail.streams = ((obj["streams"] as? [String]) ?? [])
                    .filter { HTML.isStreamURL($0) && !DirectEngine.isPreviewStream($0, code: item.code) }
                detail.embeds = ((obj["embeds"] as? [String]) ?? [])
                    .filter { !DirectEngine.isAdURL($0) }
                detail.previewImages = obj["images"] as? [String] ?? []
                detail.tags = (obj["tags"] as? [String] ?? [])
                    .filter { $0.range(of: #"^\d+部$"#, options: .regularExpression) == nil && !$0.hasPrefix("#") }
                detail.description = obj["description"] as? String ?? ""
                let rows = obj["actresses"] as? [[String: String]] ?? []
                var seen = Set<String>()
                detail.actresses = rows.compactMap { row in
                    guard var name = row["name"] else { return nil }
                    name = name.replacingOccurrences(of: #"\s*\(.*\)\s*$"#, with: "", options: .regularExpression)
                    guard name.count >= 2, !DirectEngine.isNavTitle(name), !seen.contains(name.lowercased()) else { return nil }
                    seen.insert(name.lowercased())
                    return Actress(name: name, url: row["href"] ?? "")
                }
                if !detail.streams.isEmpty || !detail.embeds.isEmpty { break }
            }
            try? await Task.sleep(nanoseconds: 1_500_000_000)
        }
        detail.streams = Array(detail.streams.prefix(6))
        detail.embeds = Array(detail.embeds.prefix(4))
        detail.durationSeconds = HTML.durationSeconds(item.duration)
        AppLog.shared.log(site.name, "WebView 详情 streams=\(detail.streams.count) embeds=\(detail.embeds.count)")
        return detail
    }
}
