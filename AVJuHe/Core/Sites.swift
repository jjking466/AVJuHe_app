import Foundation

/// 站点构成与安卓版一致：视频 5 站（SupJav/AirAV 已删），写真 6 站（俊美图已删）。
enum Sites {
    static let video: [Site] = [
        Site(id: "missav", name: "MissAV", homeURL: "https://missav.ws/cn",
             loginURL: nil, isPhoto: false, detailPattern: #"/(?:dm\d+/)?cn/[a-z0-9-]+"#),
        Site(id: "jable", name: "Jable", homeURL: "https://jable.tv/latest-updates/",
             loginURL: "https://jable.tv/login/", isPhoto: false, detailPattern: #"/videos/[a-z0-9-]+"#),
        Site(id: "javdock", name: "JavDock", homeURL: "https://www.javdock.com/",
             loginURL: "https://www.javdock.com/login", isPhoto: false, detailPattern: #"/video/[a-z0-9-]+"#),
        Site(id: "javrate", name: "JavRate", homeURL: "https://www.javrate.com/",
             loginURL: "https://www.javrate.com/login", isPhoto: false, detailPattern: #"/movie/detail/[a-f0-9-]+\.html"#),
        Site(id: "xmorex", name: "XMoreX", homeURL: "https://cn.xmorex.com/",
             loginURL: "https://cn.xmorex.com/login", isPhoto: false, detailPattern: #"/video/[a-f0-9]+"#),
    ]

    static let photo: [Site] = [
        Site(id: "coserslove", name: "Cosers爱", homeURL: "https://coserslove.com/",
             loginURL: nil, isPhoto: true, detailPattern: #"/[a-z0-9-]+/?$"#),
        Site(id: "vtacoser", name: "VtaCoser", homeURL: "https://www.vtacoser.com/",
             loginURL: "https://www.vtacoser.com/login", isPhoto: true, detailPattern: #"/[a-z0-9-]+/?$"#),
        Site(id: "v2ph", name: "V2PH", homeURL: "https://www.v2ph.com/?hl=zh-Hans",
             loginURL: nil, isPhoto: true, detailPattern: #"/album/[a-z0-9-]+"#),
        Site(id: "wallhaven", name: "Wallhaven", homeURL: "https://wallhaven.cc/latest?page=1",
             loginURL: "https://wallhaven.cc/login", isPhoto: true, detailPattern: #"/w/[a-z0-9]+"#),
        Site(id: "xiurenwang", name: "秀人网", homeURL: "https://www.xiurenwang.cc/index",
             loginURL: "https://www.xiurenwang.cc/denglu", isPhoto: true, detailPattern: #"/[a-z0-9/._-]+\.html"#),
        Site(id: "hentaicosplay", name: "Hentai Cosplay", homeURL: "https://hentai-cosplay-xxx.com/",
             loginURL: "https://member.hentai-cosplay-xxx.com/user-manager/login/",
             isPhoto: true, detailPattern: #"/[a-z0-9-]+/?$"#),
    ]

    static func site(id: String) -> Site? {
        (video + photo).first { $0.id == id }
    }

    /// 分类胶囊（与官网栏目对齐的常用入口；全部 = 全量）
    static func categories(for site: Site) -> [(name: String, path: String)] {
        switch site.id {
        case "missav":
            return [("全部", "/cn"), ("中文字幕", "/cn/chinese-subtitle"),
                    ("无码", "/cn/uncensored-leak"), ("女优一览", "/cn/actresses")]
        case "jable":
            return [("全部", "/latest-updates/"), ("热门", "/hot/"),
                    ("有码", "/categories/censored/"), ("无码", "/categories/uncensored/")]
        case "javdock":
            return [("全部", "/"), ("热门", "/trending/"), ("中文字幕", "/category/chinese-subtitle/")]
        case "javrate":
            return [("全部", "/"), ("热门", "/movie/hot.html"), ("无码", "/movie/uncensored.html")]
        case "xmorex":
            return [("全部", "/"), ("热门", "/hot"), ("中文字幕", "/chinese")]
        default:
            return [("全部", "/")]
        }
    }

    /// 列表页 URL：page 从 1 开始
    static func listURL(site: Site, categoryPath: String, page: Int) -> URL? {
        let base = "https://\(site.host)"
        var path = categoryPath
        if page > 1 {
            switch site.id {
            case "jable": path += "\(page)/"
            case "missav": path += "?page=\(page)"
            case "xiurenwang": path = "/index?page=\(page)"
            case "wallhaven": path = "/latest?page=\(page)"
            default:
                path += path.contains("?") ? "&page=\(page)" : "?page=\(page)"
            }
        }
        return URL(string: base + path)
    }

    static func searchURL(site: Site, keyword: String, page: Int = 1) -> URL? {
        let q = keyword.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? keyword
        let base = "https://\(site.host)"
        switch site.id {
        case "missav": return URL(string: "\(base)/cn/search/\(q)?page=\(page)")
        case "jable": return URL(string: "\(base)/search/\(q)/\(page)/")
        case "coserslove", "vtacoser":
            return URL(string: page > 1 ? "\(base)/page/\(page)/?s=\(q)" : "\(base)/?s=\(q)")
        case "wallhaven": return URL(string: "\(base)/search?q=\(q)&page=\(page)")
        case "xiurenwang": return URL(string: "\(base)/search?keyword=\(q)&page=\(page)")
        case "hentaicosplay": return URL(string: "\(base)/search/\(q)/\(page)/")
        default: return URL(string: "\(base)/search?q=\(q)&page=\(page)")
        }
    }
}
