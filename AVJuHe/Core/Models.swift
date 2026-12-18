import Foundation

struct Site: Identifiable, Hashable {
    let id: String
    let name: String
    let homeURL: String
    let loginURL: String?
    let isPhoto: Bool
    /// 详情链接特征（正则片段），用于过滤导航/广告条目
    let detailPattern: String
    var host: String { URL(string: homeURL)?.host ?? "" }
}

struct VideoItem: Identifiable, Hashable, Codable {
    var id: String { siteId + "|" + detailURL }
    let siteId: String
    let siteName: String
    var title: String
    var coverURL: String
    var detailURL: String
    var duration: String = ""
    var code: String = ""
}

struct Actress: Identifiable, Hashable {
    var id: String { name }
    var name: String
    var avatarURL: String = ""
    var url: String = ""
}

struct VideoDetail: Identifiable {
    var id: String { item.id }
    var item: VideoItem
    var description: String = ""
    var actresses: [Actress] = []
    var tags: [String] = []
    var previewImages: [String] = []
    /// 原生流（m3u8/mp4），已过滤图片与预览短流
    var streams: [String] = []
    /// 网页 embed 源
    var embeds: [String] = []
    var durationSeconds: Int = 0
}

struct PhotoAlbum: Identifiable, Hashable {
    var id: String { siteId + "|" + detailURL }
    let siteId: String
    let siteName: String
    var title: String
    var coverURL: String
    var detailURL: String
}

struct ListResult {
    var items: [VideoItem] = []
    var totalPages: Int = 0   // 0 = 未知，界面显示 —
    var totalCount: Int = 0
}

enum SiteError: LocalizedError {
    case blocked(String)
    case empty(String)
    case network(String)
    var errorDescription: String? {
        switch self {
        case .blocked(let m), .empty(let m), .network(let m): return m
        }
    }
}
