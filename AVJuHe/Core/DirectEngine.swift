import Foundation
import WebKit

/// 直连优先引擎：URLSession + HTML 解析；403/验证页/条目过少/无源时由上层回退 WKWebView。
/// 转发 WKWebView 的 Cookie（含 CF clearance / 登录态），UA 与 WebView 统一。
enum DirectEngine {
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

    static func fetch(_ url: URL, referer: String? = nil) async throws -> (html: String, finalURL: URL) {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "Accept-Language")
        if let referer { request.setValue(referer, forHTTPHeaderField: "Referer") }
        // 转发 WebView Cookie
        let cookies: [HTTPCookie] = await withCheckedContinuation { cont in
            WKWebsiteDataStore.default().httpCookieStore.getAllCookies { cont.resume(returning: $0) }
        }
        let host = url.host ?? ""
        let relevant = cookies.filter { cookie in
            let domain = cookie.domain.trimmingCharacters(in: CharacterSet(charactersIn: "."))
            return !domain.isEmpty && (host == domain || host.hasSuffix("." + domain))
        }
        if !relevant.isEmpty {
            let header = relevant.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
            request.setValue(header, forHTTPHeaderField: "Cookie")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let http = response as? HTTPURLResponse
        let finalURL = response.url ?? url
        if let code = http?.statusCode, [403, 429, 503].contains(code) {
            AppLog.shared.log("Direct", "HTTP \(code) \(AppLog.safe(url.absoluteString)) 回退 WebView")
            throw SiteError.blocked("直连被拦截 HTTP \(code)")
        }
        let html = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .isoLatin1) ?? ""
        if isChallenge(html) {
            throw SiteError.blocked("直连遇到验证页")
        }
        return (html, finalURL)
    }

    static func isChallenge(_ html: String) -> Bool {
        let lower = html.lowercased()
        return lower.contains("just a moment") || lower.contains("cf-challenge")
            || lower.contains("attention required") || lower.contains("verify you are human")
    }

    // MARK: 列表

    static func list(site: Site, url: URL) async throws -> ListResult {
        let (html, finalURL) = try await fetch(url)
        let items = parseItems(site: site, html: html, base: finalURL)
        AppLog.shared.log(site.name, "直连列表 \(items.count) 条 \(AppLog.safe(url.absoluteString))")
        if items.count < 3 { throw SiteError.empty("直连条目过少 \(items.count)") }
        return ListResult(items: Array(items.prefix(10)),
                          totalPages: parseTotalPages(html),
                          totalCount: parseTotalCount(html))
    }

    /// 通用条目提取：详情链接 + 就近封面/标题，导航与广告条目过滤、去重。
    static func parseItems(site: Site, html: String, base: URL) -> [VideoItem] {
        var seen = Set<String>()
        var items: [VideoItem] = []
        // <a href="详情"> ... <img ...> ... </a> 及 img 在 a 外的卡片结构都覆盖：
        // 先抓所有详情链接，再在链接前后窗口内找封面与标题。
        let linkPattern = #"<a[^>]+href=["']([^"']+)["'][^>]*>(.*?)</a>"#
        for m in HTML.matches(linkPattern, in: html) where m.count > 2 {
            let href = HTML.absolute(m[1], base: base)
            guard href.range(of: site.detailPattern, options: [.regularExpression, .caseInsensitive]) != nil else { continue }
            guard !seen.contains(href) else { continue }
            let inner = m[2]
            var title = HTML.first(#"title=["']([^"']+)["']"#, in: m[0]) ?? ""
            if title.isEmpty { title = HTML.first(#"alt=["']([^"']+)["']"#, in: inner) ?? "" }
            if title.isEmpty { title = HTML.stripTags(inner) }
            title = HTML.decodeEntities(title).trimmingCharacters(in: .whitespacesAndNewlines)
            guard title.count >= 4, !isNavTitle(title) else { continue }
            var cover = HTML.first(#"(?:data-src|data-original|src)=["']([^"']+\.(?:jpg|jpeg|png|webp)[^"']*)["']"#, in: inner) ?? ""
            if cover.isEmpty {
                // 链接前 600 字符窗口找封面
                if let range = html.range(of: m[0]) {
                    let start = html.index(range.lowerBound, offsetBy: -600, limitedBy: html.startIndex) ?? html.startIndex
                    let window = String(html[start..<range.lowerBound])
                    cover = HTML.matches(#"(?:data-src|data-original|src)=["']([^"']+\.(?:jpg|jpeg|png|webp)[^"']*)["']"#, in: window).last?.dropFirst().first ?? ""
                }
            }
            let duration = HTML.first(#"(\d{1,2}:\d{2}(?::\d{2})?)"#, in: inner) ?? ""
            seen.insert(href)
            items.append(VideoItem(siteId: site.id, siteName: site.name, title: title,
                                   coverURL: cover.isEmpty ? "" : HTML.absolute(cover, base: base),
                                   detailURL: href, duration: duration,
                                   code: HTML.code(from: title)))
        }
        return items
    }

    static func isNavTitle(_ title: String) -> Bool {
        let bad = ["女优一览", "女优排行", "我的收藏", "观看记录", "最近更新", "最新更新",
                   "首页", "登录", "注册", "直播", "片单", "发行商", "更多", "Home", "Login"]
        return bad.contains { title == $0 }
    }

    /// 总页数：只认分页器最大页码，不猜假总数
    static func parseTotalPages(_ html: String) -> Int {
        var maxPage = 0
        for m in HTML.matches(#"[?&/]page[=/](\d+)"#, in: html) where m.count > 1 {
            maxPage = max(maxPage, Int(m[1]) ?? 0)
        }
        return maxPage >= 2 ? maxPage : 0
    }

    static func parseTotalCount(_ html: String) -> Int {
        for m in HTML.matches(#"([\d,]{3,})\s*(?:部|个视频|videos|results)"#, in: html) where m.count > 1 {
            let n = Int(m[1].replacingOccurrences(of: ",", with: "")) ?? 0
            if n >= 200, n % 10000 != 0 { return n }  // 整万多为假总数，不认
        }
        return 0
    }

    // MARK: 详情

    static func detail(site: Site, item: VideoItem) async throws -> VideoDetail {
        guard let url = URL(string: item.detailURL) else { throw SiteError.network("详情地址无效") }
        let (html, finalURL) = try await fetch(url)
        var detail = parseDetail(site: site, item: item, html: html, base: finalURL)
        AppLog.shared.log(site.name, "直连详情 streams=\(detail.streams.count) embeds=\(detail.embeds.count) \(AppLog.safe(item.detailURL))")
        // MissAV 只有 m3u8 直连才判成功；无流转 WebView 核对
        if detail.streams.isEmpty {
            throw SiteError.empty("直连无播放源，转 WebView")
        }
        detail.item = item
        return detail
    }

    static func parseDetail(site: Site, item: VideoItem, html: String, base: URL) -> VideoDetail {
        var detail = VideoDetail(item: item)
        // 描述
        detail.description = HTML.first(#"<meta[^>]+(?:name|property)=["'](?:description|og:description)["'][^>]+content=["']([^"']+)["']"#, in: html)
            .map(HTML.decodeEntities) ?? ""
        // 流：脚本变量 / data-* / video src，只收 m3u8/mp4，过滤图片与预览
        var streams: [String] = []
        let streamPatterns = [
            #"(?:hlsUrl|file|source|src|url)\s*[:=]\s*["']([^"']+\.(?:m3u8|mp4)[^"']*)["']"#,
            #"data-(?:src|file|url)=["']([^"']+\.(?:m3u8|mp4)[^"']*)["']"#,
            #"<source[^>]+src=["']([^"']+)["']"#,
            #"<video[^>]+src=["']([^"']+)["']"#,
        ]
        for pattern in streamPatterns {
            for m in HTML.matches(pattern, in: html) where m.count > 1 {
                let u = HTML.absolute(m[1], base: base)
                if HTML.isStreamURL(u), !isPreviewStream(u, code: item.code), !streams.contains(u) {
                    streams.append(u)
                }
            }
        }
        detail.streams = Array(streams.prefix(6))
        // embed
        var embeds: [String] = []
        for m in HTML.matches(#"<iframe[^>]+(?:src|data-src)=["']([^"']+)["']"#, in: html) where m.count > 1 {
            let u = HTML.absolute(m[1], base: base)
            if !isAdURL(u), !embeds.contains(u) { embeds.append(u) }
        }
        detail.embeds = Array(embeds.prefix(4))
        // 女优：限定主内容区链接，排除导航/计数
        detail.actresses = parseActresses(site: site, html: html, base: base)
        // 标签
        detail.tags = parseTags(site: site, html: html)
        // 预览图
        var images: [String] = []
        for m in HTML.matches(#"(?:data-src|data-original|src)=["']([^"']+\.(?:jpg|jpeg|png|webp)[^"']*)["']"#, in: html) where m.count > 1 {
            let u = HTML.absolute(m[1], base: base)
            if !images.contains(u), !u.contains("avatar"), !u.contains("logo") { images.append(u) }
        }
        detail.previewImages = Array(images.prefix(20))
        detail.durationSeconds = HTML.durationSeconds(item.duration)
        return detail
    }

    static func isPreviewStream(_ url: String, code: String) -> Bool {
        let lower = url.lowercased()
        if ["preview", "trailer", "sample", "/loop", "hover"].contains(where: { lower.contains($0) }) {
            return true
        }
        // 假源：URL 含其它番号且与本片番号不符
        if !code.isEmpty {
            let other = HTML.code(from: url.uppercased())
            if !other.isEmpty, other != code.uppercased() { return true }
        }
        return false
    }

    static func isAdURL(_ url: String) -> Bool {
        let ads = ["creative", "myavlive", "mayzaent", "stripchat", "mevola",
                   "tsyndicate", "exoclick", "juicyads", "popads", "adsterra"]
        return ads.contains { url.lowercased().contains($0) }
    }

    static func parseActresses(site: Site, html: String, base: URL) -> [Actress] {
        var result: [Actress] = []
        var seen = Set<String>()
        let patterns = [#"<a[^>]+href=["']([^"']*(?:actress|actor|star|model|girl)[^"']*)["'][^>]*>(.*?)</a>"#]
        for pattern in patterns {
            for m in HTML.matches(pattern, in: html) where m.count > 2 {
                var name = HTML.stripTags(m[2])
                name = name.replacingOccurrences(of: #"\s*\(.*\)\s*$"#, with: "", options: .regularExpression)
                guard name.count >= 2, name.count <= 20,
                      !isNavTitle(name),
                      name.range(of: #"^\d+部$"#, options: .regularExpression) == nil,
                      !name.hasPrefix("#") else { continue }
                let key = name.lowercased()
                guard !seen.contains(key) else { continue }
                seen.insert(key)
                let avatar = HTML.first(#"(?:data-src|src)=["']([^"']+\.(?:jpg|jpeg|png|webp)[^"']*)["']"#, in: m[2]) ?? ""
                result.append(Actress(name: name,
                                      avatarURL: avatar.isEmpty ? "" : HTML.absolute(avatar, base: base),
                                      url: HTML.absolute(m[1], base: base)))
                if result.count >= 12 { return result }
            }
        }
        return result
    }

    static func parseTags(site: Site, html: String) -> [String] {
        var tags: [String] = []
        for m in HTML.matches(#"<a[^>]+href=["'][^"']*(?:tag|category|genre)[^"']*["'][^>]*>(.*?)</a>"#, in: html) where m.count > 1 {
            let tag = HTML.stripTags(m[1])
            guard tag.count >= 2, tag.count <= 30,
                  tag.range(of: #"^\d+部$"#, options: .regularExpression) == nil,
                  !tags.contains(tag) else { continue }
            tags.append(tag)
            if tags.count >= 20 { break }
        }
        return tags
    }

    // MARK: 写真

    static func photoList(site: Site, url: URL, wallhavenKey: String) async throws -> [PhotoAlbum] {
        if site.id == "wallhaven" {
            return try await wallhavenList(url: url, key: wallhavenKey)
        }
        let (html, finalURL) = try await fetch(url)
        var seen = Set<String>()
        var albums: [PhotoAlbum] = []
        for m in HTML.matches(#"<a[^>]+href=["']([^"']+)["'][^>]*>(.*?)</a>"#, in: html) where m.count > 2 {
            let href = HTML.absolute(m[1], base: finalURL)
            guard href.contains(site.host), !seen.contains(href) else { continue }
            let cover = HTML.first(#"(?:data-src|data-original|src)=["']([^"']+\.(?:jpg|jpeg|png|webp)[^"']*)["']"#, in: m[2]) ?? ""
            guard !cover.isEmpty else { continue }
            var title = HTML.first(#"alt=["']([^"']+)["']"#, in: m[2]) ?? HTML.stripTags(m[2])
            title = HTML.decodeEntities(title).trimmingCharacters(in: .whitespacesAndNewlines)
            guard title.count >= 3, !isNavTitle(title) else { continue }
            seen.insert(href)
            albums.append(PhotoAlbum(siteId: site.id, siteName: site.name, title: title,
                                     coverURL: HTML.absolute(cover, base: finalURL), detailURL: href))
            if albums.count >= 30 { break }
        }
        AppLog.shared.log(site.name, "写真列表 \(albums.count) 条")
        if albums.isEmpty { throw SiteError.empty("写真列表为空") }
        return albums
    }

    static func wallhavenList(url: URL, key: String) async throws -> [PhotoAlbum] {
        let page = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "page" }?.value ?? "1"
        var api = "https://wallhaven.cc/api/v1/search?sorting=date_added&page=\(page)"
        if !key.isEmpty { api += "&apikey=\(key)&purity=111" }
        guard let apiURL = URL(string: api) else { throw SiteError.network("Wallhaven 地址无效") }
        var request = URLRequest(url: apiURL, timeoutInterval: 20)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: request)
        struct Resp: Decodable {
            struct Item: Decodable { let id: String; let url: String; let thumbs: Thumbs }
            struct Thumbs: Decodable { let large: String }
            let data: [Item]
        }
        let resp = try JSONDecoder().decode(Resp.self, from: data)
        return resp.data.map {
            PhotoAlbum(siteId: "wallhaven", siteName: "Wallhaven", title: $0.id,
                       coverURL: $0.thumbs.large, detailURL: $0.url)
        }
    }

    static func photoImages(site: Site, album: PhotoAlbum, wallhavenKey: String) async throws -> [String] {
        guard let url = URL(string: album.detailURL) else { throw SiteError.network("图集地址无效") }
        if site.id == "wallhaven" {
            let id = url.lastPathComponent
            var api = "https://wallhaven.cc/api/v1/w/\(id)"
            if !wallhavenKey.isEmpty { api += "?apikey=\(wallhavenKey)" }
            guard let apiURL = URL(string: api) else { return [] }
            let (data, _) = try await URLSession.shared.data(from: apiURL)
            struct Resp: Decodable { struct D: Decodable { let path: String }; let data: D }
            let resp = try JSONDecoder().decode(Resp.self, from: data)
            return [resp.data.path]
        }
        let (html, finalURL) = try await fetch(url)
        var images: [String] = []
        for m in HTML.matches(#"(?:data-src|data-original|data-lazy-src|src)=["']([^"']+\.(?:jpg|jpeg|png|webp)[^"']*)["']"#, in: html) where m.count > 1 {
            let u = HTML.absolute(m[1], base: finalURL)
            if !images.contains(u), !u.contains("avatar"), !u.contains("logo"), !u.contains("thumb") {
                images.append(u)
            }
        }
        AppLog.shared.log(site.name, "图集图片 \(images.count) 张")
        return images
    }
}
