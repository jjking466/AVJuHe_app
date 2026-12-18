import SwiftUI
import Photos

struct TagsView: View {
    @EnvironmentObject var store: AppStore
    @State private var site: Site = Sites.video[0]
    @State private var tags: [String] = []
    @State private var loading = false

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("标签").font(.largeTitle.bold())
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(Sites.video) { s in
                                    Button(s.name) {
                                        site = s
                                        Task { await load() }
                                    }
                                    .padding(.horizontal, 14).padding(.vertical, 8)
                                    .liquidGlass(cornerRadius: 16, tint: site.id == s.id ? .teal : nil)
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        if loading {
                            ProgressView().frame(maxWidth: .infinity).padding(.vertical, 40)
                        } else if tags.isEmpty {
                            Text("未获取到 \(site.name) 标签（可能需验证），点重试")
                                .foregroundStyle(.secondary)
                            Button("重试") { Task { await load() } }
                                .buttonStyle(.borderedProminent)
                        } else {
                            FlowLayout(spacing: 8) {
                                ForEach(tags, id: \.self) { tag in
                                    Button(tag) {
                                        store.select(site: site)
                                        store.search(tag)
                                    }
                                    .padding(.horizontal, 12).padding(.vertical, 8)
                                    .liquidGlass(cornerRadius: 14)
                                    .buttonStyle(.plain)
                                }
                            }
                            Text("点标签按当前站筛选，回到首页查看结果")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 90)
                    }
                    .padding(16)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .task { await load() }
        }
    }

    private func load() async {
        loading = true
        tags = await store.loadTags(site: site)
        loading = false
    }
}

struct PhotosView: View {
    @EnvironmentObject var settings: SettingsStore
    @State private var site: Site = Sites.photo[0]
    @State private var albums: [PhotoAlbum] = []
    @State private var page = 1
    @State private var loading = false
    @State private var errorMessage: String?
    @State private var showSearch = false
    @State private var keyword = ""

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text("写真").font(.largeTitle.bold())
                            Spacer()
                            CircularGlassButton(systemImage: "magnifyingglass") { showSearch = true }
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(Sites.photo) { s in
                                    Button(s.name) {
                                        site = s; page = 1; keyword = ""
                                        Task { await load() }
                                    }
                                    .padding(.horizontal, 14).padding(.vertical, 8)
                                    .liquidGlass(cornerRadius: 16, tint: site.id == s.id ? .teal : nil)
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        if loading {
                            ProgressView().frame(maxWidth: .infinity).padding(.vertical, 40)
                        } else if let errorMessage {
                            VStack(spacing: 10) {
                                Text(errorMessage).multilineTextAlignment(.center)
                                Button("重试") { Task { await load() } }
                                    .buttonStyle(.borderedProminent)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 40)
                        } else {
                            LazyVGrid(columns: columns, spacing: 14) {
                                ForEach(albums) { album in
                                    NavigationLink(value: album) {
                                        VStack(alignment: .leading, spacing: 8) {
                                            RemoteImage(urlString: album.coverURL, referer: album.detailURL)
                                                .aspectRatio(3 / 4, contentMode: .fill)
                                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                            Text(album.title).font(.subheadline).lineLimit(2)
                                                .multilineTextAlignment(.leading)
                                        }
                                        .padding(10)
                                        .liquidGlass(cornerRadius: 18)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        HStack(spacing: 12) {
                            Button("上一页") { page = max(1, page - 1); Task { await load() } }
                                .disabled(page <= 1)
                            Text("第 \(page) 页").font(.subheadline.weight(.semibold))
                            Button("下一页") { page += 1; Task { await load() } }
                        }
                        .frame(maxWidth: .infinity)
                        Spacer(minLength: 90)
                    }
                    .padding(16)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: PhotoAlbum.self) { album in
                PhotoDetailView(album: album)
            }
            .alert("搜索写真", isPresented: $showSearch) {
                TextField("关键词", text: $keyword)
                Button("搜索") { page = 1; Task { await load() } }
                Button("取消", role: .cancel) {}
            }
            .task { if albums.isEmpty { await load() } }
        }
    }

    private func load() async {
        loading = true; errorMessage = nil
        defer { loading = false }
        let url: URL?
        if keyword.isEmpty {
            url = Sites.listURL(site: site, categoryPath: "/", page: page)
        } else {
            url = Sites.searchURL(site: site, keyword: keyword, page: page)
        }
        guard let url else { errorMessage = "地址无效"; return }
        do {
            albums = try await DirectEngine.photoList(site: site, url: url,
                                                      wallhavenKey: settings.wallhavenKey)
        } catch {
            AppLog.shared.log(site.name, "写真直连失败：\(error.localizedDescription)")
            albums = []
            errorMessage = "加载失败：\(error.localizedDescription)（可能需原站登录/验证，见网站页）"
        }
    }
}

struct PhotoDetailView: View {
    let album: PhotoAlbum
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.dismiss) var dismiss
    @State private var images: [String] = []
    @State private var loading = true
    @State private var message: String?

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(album.title).font(.headline)
                    if loading {
                        ProgressView().frame(maxWidth: .infinity).padding(.vertical, 40)
                    } else if images.isEmpty {
                        Text("未提取到图片，可能需原站登录").foregroundStyle(.secondary)
                    } else {
                        ForEach(images, id: \.self) { img in
                            VStack(spacing: 8) {
                                RemoteImage(urlString: img, referer: album.detailURL)
                                    .aspectRatio(contentMode: .fit)
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                                Button("保存这张") { Task { await save(img) } }
                                    .font(.subheadline)
                            }
                        }
                    }
                    Spacer(minLength: 90)
                }
                .padding(16)
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                CircularGlassButton(systemImage: "chevron.left") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("全部保存") { Task { await saveAll() } }
                    .disabled(images.isEmpty)
            }
        }
        .task {
            loading = true
            if let site = Sites.site(id: album.siteId) {
                images = (try? await DirectEngine.photoImages(
                    site: site, album: album, wallhavenKey: settings.wallhavenKey)) ?? []
            }
            loading = false
        }
        .alert("保存", isPresented: Binding(get: { message != nil },
                                           set: { if !$0 { message = nil } })) {
            Button("好") { message = nil }
        } message: { Text(message ?? "") }
    }

    private func save(_ urlString: String) async {
        let ok = await saveToPhotos(urlString)
        message = ok ? "已保存到相册" : "保存失败（检查相册权限/网络）"
        if ok { settings.addDownload(title: album.title, url: urlString, isPhoto: true) }
    }

    private func saveAll() async {
        var count = 0
        for img in images where await saveToPhotos(img) { count += 1 }
        message = "已保存 \(count)/\(images.count) 张到相册"
        if count > 0 { settings.addDownload(title: album.title, url: album.detailURL, isPhoto: true) }
    }

    private func saveToPhotos(_ urlString: String) async -> Bool {
        guard let url = URL(string: urlString) else { return false }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue(DirectEngine.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(album.detailURL, forHTTPHeaderField: "Referer")
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let image = UIImage(data: data) else { return false }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { return false }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }
            return true
        } catch {
            return false
        }
    }
}
