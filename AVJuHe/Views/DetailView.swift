import SwiftUI

enum PlaySource: Equatable {
    case stream(Int)
    case embed(Int)
    case original
}

struct DetailView: View {
    let item: VideoItem
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.dismiss) var dismiss
    @State private var detail: VideoDetail?
    @State private var source: PlaySource = .original
    @State private var loading = true
    @State private var originalLocked = false
    @State private var downloadMessage: String?

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    playerBox
                    Text(item.title).font(.headline)
                    Text("来源：\(item.siteName)\(item.duration.isEmpty ? "" : " · \(item.duration)")")
                        .font(.caption).foregroundStyle(.secondary)
                    if loading {
                        HStack { ProgressView(); Text("正在解析播放地址…") }
                    }
                    if let detail {
                        if !detail.description.isEmpty {
                            Text(detail.description).font(.subheadline).foregroundStyle(.secondary)
                        }
                        if !detail.actresses.isEmpty {
                            Text("参演女优").font(.headline)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 14) {
                                    ForEach(detail.actresses) { actress in
                                        VStack(spacing: 6) {
                                            ZStack {
                                                Circle().fill(.white.opacity(0.2))
                                                if actress.avatarURL.isEmpty {
                                                    Text(String(actress.name.prefix(1)))
                                                        .font(.headline)
                                                } else {
                                                    RemoteImage(urlString: actress.avatarURL,
                                                                referer: item.detailURL)
                                                        .clipShape(Circle())
                                                }
                                            }
                                            .frame(width: 56, height: 56)
                                            Text(actress.name).font(.caption).lineLimit(1)
                                        }
                                        .frame(width: 72)
                                    }
                                }
                            }
                        }
                        if !detail.tags.isEmpty {
                            Text("标签").font(.headline)
                            FlowLayout(spacing: 8) {
                                ForEach(detail.tags, id: \.self) { tag in
                                    Button(tag) {
                                        if let site = Sites.site(id: item.siteId) {
                                            store.select(site: site)
                                            store.search(tag)
                                            dismiss()
                                        }
                                    }
                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                    .liquidGlass(cornerRadius: 14)
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        actionRow(detail: detail)
                        sourceRow(detail: detail)
                        if !detail.previewImages.isEmpty {
                            Text("预览图").font(.headline)
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()),
                                                GridItem(.flexible())], spacing: 8) {
                                ForEach(detail.previewImages, id: \.self) { img in
                                    RemoteImage(urlString: img, referer: item.detailURL)
                                        .aspectRatio(16 / 10, contentMode: .fill)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                            }
                        }
                    }
                    Spacer(minLength: 90)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                CircularGlassButton(systemImage: "chevron.left") { dismiss() }
            }
            ToolbarItem(placement: .principal) { Text(item.siteName).font(.headline) }
        }
        .task { await load() }
        .alert("下载", isPresented: Binding(get: { downloadMessage != nil },
                                           set: { if !$0 { downloadMessage = nil } })) {
            Button("好") { downloadMessage = nil }
        } message: { Text(downloadMessage ?? "") }
    }

    @ViewBuilder
    private var playerBox: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18).fill(.black)
            if let detail {
                switch source {
                case .stream(let i) where detail.streams.indices.contains(i):
                    NativePlayerView(streamURL: detail.streams[i], referer: item.detailURL,
                                     expectedDuration: detail.durationSeconds) { _ in
                        advanceSource(detail: detail)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                case .embed(let i) where detail.embeds.indices.contains(i):
                    if let url = URL(string: detail.embeds[i]) {
                        EmbedPlayerView(url: url)
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                    }
                default:
                    if let url = URL(string: item.detailURL) {
                        OriginalPageView(url: url, siteHost: Sites.site(id: item.siteId)?.host ?? "")
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                    }
                }
            } else {
                RemoteImage(urlString: item.coverURL, referer: item.detailURL)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                ProgressView().tint(.white)
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
    }

    private func actionRow(detail: VideoDetail) -> some View {
        HStack(spacing: 10) {
            Button {
                settings.toggleFavorite(item)
            } label: {
                Label(settings.isFavorite(item) ? "已收藏" : "收藏",
                      systemImage: settings.isFavorite(item) ? "heart.fill" : "heart")
                    .frame(maxWidth: .infinity).frame(height: 44)
                    .liquidGlass(cornerRadius: 16, tint: settings.themeColor)
            }
            .buttonStyle(.plain)

            Button {
                source = .original
                originalLocked = true
            } label: {
                Label("原站播放", systemImage: "safari")
                    .frame(maxWidth: .infinity).frame(height: 44)
                    .liquidGlass(cornerRadius: 16)
            }
            .buttonStyle(.plain)

            Button { download(detail: detail) } label: {
                Label("下载", systemImage: "arrow.down.circle")
                    .frame(maxWidth: .infinity).frame(height: 44)
                    .liquidGlass(cornerRadius: 16)
            }
            .buttonStyle(.plain)
        }
    }

    private func sourceRow(detail: VideoDetail) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("播放源").font(.headline)
            FlowLayout(spacing: 8) {
                ForEach(detail.streams.indices, id: \.self) { i in
                    sourceChip("源\(i + 1)", selected: source == .stream(i)) {
                        source = .stream(i); originalLocked = false
                    }
                }
                ForEach(detail.embeds.indices, id: \.self) { i in
                    sourceChip("网页源\(i + 1)", selected: source == .embed(i)) {
                        source = .embed(i); originalLocked = false
                    }
                }
                sourceChip("原站页", selected: source == .original) {
                    source = .original; originalLocked = true
                }
            }
        }
    }

    private func sourceChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .liquidGlass(cornerRadius: 16, tint: selected ? settings.themeColor : nil)
            .buttonStyle(.plain)
    }

    private func load() async {
        loading = true
        let loaded = await store.loadDetail(item)
        detail = loaded
        loading = false
        // 有原生流先播原生；无流直接原站页（JavDock 不无限转圈）
        if !loaded.streams.isEmpty {
            source = .stream(0)
        } else if !loaded.embeds.isEmpty {
            source = .embed(0)
        } else {
            source = .original
        }
    }

    /// 切源顺序：原生流 → 网页源 → 原站页；原站页锁定后不被自动抢占
    private func advanceSource(detail: VideoDetail) {
        guard !originalLocked else { return }
        switch source {
        case .stream(let i):
            if i + 1 < detail.streams.count { source = .stream(i + 1) }
            else if !detail.embeds.isEmpty { source = .embed(0) }
            else { source = .original }
        case .embed(let i):
            if i + 1 < detail.embeds.count { source = .embed(i + 1) }
            else { source = .original }
        case .original:
            break
        }
        AppLog.shared.log(item.siteName, "自动切源 -> \(source)")
    }

    private func download(detail: VideoDetail) {
        guard let stream = detail.streams.first, let url = URL(string: stream) else {
            downloadMessage = "当前无可下载的原生流，请用原站播放"
            return
        }
        Task {
            do {
                var request = URLRequest(url: url, timeoutInterval: 120)
                request.setValue(DirectEngine.userAgent, forHTTPHeaderField: "User-Agent")
                request.setValue(item.detailURL, forHTTPHeaderField: "Referer")
                let (tempURL, _) = try await URLSession.shared.download(for: request)
                let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                    .appendingPathComponent("AV聚合/视频", isDirectory: true)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let dest = dir.appendingPathComponent("\(item.code.isEmpty ? "video" : item.code).mp4")
                try? FileManager.default.removeItem(at: dest)
                try FileManager.default.moveItem(at: tempURL, to: dest)
                settings.addDownload(title: item.title, url: dest.path, isPhoto: false)
                downloadMessage = "已保存到文件 App：AV聚合/视频"
            } catch {
                downloadMessage = "下载失败：\(error.localizedDescription)"
            }
        }
    }
}

struct FavoritesView: View {
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                if settings.favorites.isEmpty {
                    Text("暂无收藏").foregroundStyle(.secondary)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(settings.favorites) { item in
                                NavigationLink(value: item) {
                                    HStack(spacing: 12) {
                                        RemoteImage(urlString: item.coverURL, referer: item.detailURL)
                                            .frame(width: 110, height: 68)
                                            .clipShape(RoundedRectangle(cornerRadius: 10))
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(item.title).lineLimit(2).multilineTextAlignment(.leading)
                                            Text("\(item.siteName)\(item.duration.isEmpty ? "" : " · \(item.duration)")")
                                                .font(.caption).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Button {
                                            settings.removeFavorite(item)
                                        } label: {
                                            Image(systemName: "trash.circle.fill")
                                                .font(.title3)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(10)
                                    .liquidGlass(cornerRadius: 16)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .navigationTitle("收藏")
            .navigationDestination(for: VideoItem.self) { DetailView(item: $0) }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
        }
    }
}

struct DownloadsView: View {
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                if settings.downloads.isEmpty {
                    Text("暂无下载记录").foregroundStyle(.secondary)
                } else {
                    List(settings.downloads) { record in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(record.title).lineLimit(2)
                            Text("\(record.isPhoto ? "写真" : "视频") · \(record.date.formatted())")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .listRowBackground(Color.white.opacity(0.12))
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("下载")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
        }
    }
}
