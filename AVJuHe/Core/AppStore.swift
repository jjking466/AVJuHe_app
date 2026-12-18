import Foundation

/// 数据协调：直连优先，失败回退 WebView（安卓版同策略）。
@MainActor
final class AppStore: ObservableObject {
    @Published var site: Site = Sites.video[0]
    @Published var categoryPath: String = Sites.categories(for: Sites.video[0])[0].path
    @Published var page: Int = 1
    @Published var totalPages: Int = 0
    @Published var items: [VideoItem] = []
    @Published var loading = false
    @Published var errorMessage: String?
    @Published var searchKeyword: String = ""
    @Published var searchHistory: [String] = UserDefaults.standard.stringArray(forKey: "searchHistory") ?? []

    func select(site: Site) {
        self.site = site
        categoryPath = Sites.categories(for: site)[0].path
        page = 1; searchKeyword = ""
        Task { await loadList() }
    }

    func selectCategory(_ path: String) {
        categoryPath = path; page = 1; searchKeyword = ""
        Task { await loadList() }
    }

    func goPage(_ p: Int) {
        page = max(1, totalPages > 0 ? min(p, totalPages) : p)
        Task { await loadList() }
    }

    func search(_ keyword: String) {
        searchKeyword = keyword.trimmingCharacters(in: .whitespaces)
        page = 1
        if !searchKeyword.isEmpty {
            searchHistory.removeAll { $0 == searchKeyword }
            searchHistory.insert(searchKeyword, at: 0)
            searchHistory = Array(searchHistory.prefix(20))
            UserDefaults.standard.set(searchHistory, forKey: "searchHistory")
        }
        Task { await loadList() }
    }

    func loadList() async {
        loading = true; errorMessage = nil
        defer { loading = false }
        let url: URL?
        if searchKeyword.isEmpty {
            url = Sites.listURL(site: site, categoryPath: categoryPath, page: page)
        } else {
            url = Sites.searchURL(site: site, keyword: searchKeyword, page: page)
        }
        guard let url else { errorMessage = "地址无效"; return }
        do {
            let result = try await DirectEngine.list(site: site, url: url)
            items = result.items
            if result.totalPages > 0 { totalPages = result.totalPages }
        } catch {
            AppLog.shared.log(site.name, "直连列表失败回退 WebView：\(error.localizedDescription)")
            do {
                let result = try await WebEngine.shared.listViaWeb(site: site, url: url)
                items = result.items
            } catch {
                items = []
                errorMessage = error.localizedDescription
            }
        }
    }

    func loadDetail(_ item: VideoItem) async -> VideoDetail {
        let site = Sites.site(id: item.siteId) ?? self.site
        do {
            return try await DirectEngine.detail(site: site, item: item)
        } catch {
            AppLog.shared.log(site.name, "直连详情失败回退 WebView：\(error.localizedDescription)")
            if let detail = try? await WebEngine.shared.detailViaWeb(site: site, item: item) {
                return detail
            }
            // JavDock 等无源时直接给详情走原站页，不无限转圈
            return VideoDetail(item: item)
        }
    }

    func loadTags(site: Site) async -> [String] {
        guard let url = URL(string: site.homeURL) else { return [] }
        if let (html, _) = try? await DirectEngine.fetch(url) {
            let tags = DirectEngine.parseTags(site: site, html: html)
            if !tags.isEmpty { return tags }
        }
        _ = await WebEngine.shared.load(url)
        if let raw = await WebEngine.shared.evaluate(WebEngine.detailJS) as? String,
           let data = raw.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return obj["tags"] as? [String] ?? []
        }
        return []
    }
}
