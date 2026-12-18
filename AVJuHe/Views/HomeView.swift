import SwiftUI

struct HomeView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var settings: SettingsStore
    @State private var showSearch = false
    @State private var showFavorites = false
    @State private var showDownloads = false
    @State private var jumpPageText = ""
    @State private var showJump = false

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    siteCards
                    categoryCapsules
                    if store.loading {
                        ProgressView().frame(maxWidth: .infinity).padding(.vertical, 40)
                    } else if let error = store.errorMessage {
                        VStack(spacing: 10) {
                            Text(error).multilineTextAlignment(.center)
                            Button("重试") { Task { await store.loadList() } }
                                .buttonStyle(.borderedProminent)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 40)
                    } else {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(store.items) { item in
                                NavigationLink(value: item) { VideoCard(item: item) }
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                    pagination
                    Spacer(minLength: 90)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
            .navigationDestination(for: VideoItem.self) { item in
                DetailView(item: item)
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showSearch) { SearchSheet() }
            .sheet(isPresented: $showFavorites) { FavoritesView() }
            .sheet(isPresented: $showDownloads) { DownloadsView() }
            .alert("跳转到第几页", isPresented: $showJump) {
                TextField("页码", text: $jumpPageText).keyboardType(.numberPad)
                Button("跳转") {
                    if let p = Int(jumpPageText) { store.goPage(p) }
                }
                Button("取消", role: .cancel) {}
            }
            .task {
                if store.items.isEmpty { await store.loadList() }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button { showSearch = true } label: {
                HStack {
                    Image(systemName: "magnifyingglass")
                    Text(store.searchKeyword.isEmpty ? "搜索视频" : store.searchKeyword)
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .frame(height: 44)
                .liquidGlass(cornerRadius: 22)
            }
            .buttonStyle(.plain)
            CircularGlassButton(systemImage: "heart.fill") { showFavorites = true }
            CircularGlassButton(systemImage: "arrow.down.circle.fill") { showDownloads = true }
        }
    }

    private var siteCards: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(Sites.video) { site in
                    Button { store.select(site: site) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(site.name)
                                .font(.headline)
                                .foregroundStyle(store.site.id == site.id ? settings.themeColor : .primary)
                            Text(site.host).font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(width: 128, height: 64, alignment: .leading)
                        .padding(.horizontal, 14)
                        .liquidGlass(cornerRadius: 18,
                                     tint: store.site.id == site.id ? settings.themeColor : nil)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var categoryCapsules: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Sites.categories(for: store.site), id: \.path) { cat in
                    Button { store.selectCategory(cat.path) } label: {
                        Text(cat.name)
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .liquidGlass(cornerRadius: 16,
                                         tint: store.categoryPath == cat.path && store.searchKeyword.isEmpty
                                            ? settings.themeColor : nil)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var pagination: some View {
        HStack(spacing: 12) {
            Button { store.goPage(store.page - 1) } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 40)
                    .liquidGlass(cornerRadius: 14)
            }
            .buttonStyle(.plain)
            .disabled(store.page <= 1)

            Button { showJump = true } label: {
                Text("第 \(store.page) / \(store.totalPages > 0 ? String(store.totalPages) : "—") 页")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 18).frame(height: 40)
                    .liquidGlass(cornerRadius: 20, tint: settings.themeColor)
            }
            .buttonStyle(.plain)

            Button { store.goPage(store.page + 1) } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 40)
                    .liquidGlass(cornerRadius: 14, tint: settings.themeColor)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
    }
}

struct VideoCard: View {
    let item: VideoItem
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                RemoteImage(urlString: item.coverURL, referer: item.detailURL)
                    .aspectRatio(16 / 10, contentMode: .fill)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                if !item.duration.isEmpty {
                    Text(item.duration)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(.black.opacity(0.55), in: Capsule())
                        .foregroundStyle(.white)
                        .padding(6)
                }
            }
            Text(item.title)
                .font(.subheadline)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(item.siteName).font(.caption).foregroundStyle(.secondary)
        }
        .padding(10)
        .liquidGlass(cornerRadius: 18)
    }
}

struct SearchSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @State private var keyword = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Image(systemName: "magnifyingglass")
                    TextField("搜索视频（当前站 \(store.site.name)）", text: $keyword)
                        .submitLabel(.search)
                        .onSubmit { submit() }
                }
                .padding(14)
                .liquidGlass(cornerRadius: 18)

                if !store.searchHistory.isEmpty {
                    Text("搜索历史").font(.headline)
                    FlowLayout(spacing: 8) {
                        ForEach(store.searchHistory, id: \.self) { word in
                            Button(word) { keyword = word; submit() }
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .liquidGlass(cornerRadius: 14)
                                .buttonStyle(.plain)
                        }
                    }
                }
                Spacer()
            }
            .padding(16)
            .background { AppBackground() }
            .navigationTitle("搜索")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("搜索") { submit() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func submit() {
        guard !keyword.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        store.search(keyword)
        dismiss()
    }
}

/// 简单流式布局（标签/历史胶囊）
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 {
                x = 0; y += rowHeight + spacing; rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: width, height: y + rowHeight)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX; y += rowHeight + spacing; rowHeight = 0
            }
            sub.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
