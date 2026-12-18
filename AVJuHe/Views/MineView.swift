import SwiftUI
import PhotosUI
import WebKit

struct MineView: View {
    @EnvironmentObject var settings: SettingsStore
    @State private var showAccount = false
    @State private var showPersonalize = false
    @State private var showWebsites = false
    @State private var showLogs = false
    @State private var showAbout = false
    @State private var networkResult: String?

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("我的").font(.largeTitle.bold())
                        accountCard
                        menuRow("个性化", icon: "paintpalette.fill") { showPersonalize = true }
                        menuRow("网站", icon: "globe") { showWebsites = true }
                        menuRow("网站网络测试", icon: "network") {
                            Task { await networkTest() }
                        }
                        if let networkResult {
                            Text(networkResult).font(.caption)
                                .padding(12).liquidGlass(cornerRadius: 14)
                        }
                        menuRow("运行日志", icon: "doc.text.fill") { showLogs = true }
                        menuRow("关于", icon: "info.circle.fill") { showAbout = true }
                        Spacer(minLength: 90)
                    }
                    .padding(16)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showAccount) { AccountSheet() }
            .sheet(isPresented: $showPersonalize) { PersonalizeSheet() }
            .sheet(isPresented: $showWebsites) { WebsitesSheet() }
            .sheet(isPresented: $showLogs) { LogsSheet() }
            .sheet(isPresented: $showAbout) { AboutSheet() }
        }
    }

    private var accountCard: some View {
        Button { showAccount = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(settings.themeColor)
                VStack(alignment: .leading, spacing: 4) {
                    Text(settings.currentUser ?? "未登录").font(.headline)
                    Text(settings.currentUser == nil ? "离线注册 / 登录，收藏按账号隔离" : "已登录（离线账号）")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
            .padding(16)
            .liquidGlass(cornerRadius: 20)
        }
        .buttonStyle(.plain)
    }

    private func menuRow(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundStyle(settings.themeColor)
                Text(title)
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
            .padding(16)
            .liquidGlass(cornerRadius: 16)
        }
        .buttonStyle(.plain)
    }

    private func networkTest() async {
        networkResult = "测试中…"
        var lines: [String] = []
        for site in Sites.video {
            guard let url = URL(string: site.homeURL) else { continue }
            let start = Date()
            do {
                _ = try await DirectEngine.fetch(url)
                lines.append("\(site.name)：直连正常 \(Int(Date().timeIntervalSince(start) * 1000))ms")
            } catch {
                lines.append("\(site.name)：直连拦截，走 WebView（预期）")
            }
        }
        networkResult = lines.joined(separator: "\n")
        AppLog.shared.log("App", "网络测试完成")
    }
}

struct AccountSheet: View {
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.dismiss) var dismiss
    @State private var user = ""
    @State private var password = ""
    @State private var isRegister = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                if let current = settings.currentUser {
                    Section("当前账号") {
                        Text(current)
                        Button("退出登录", role: .destructive) {
                            settings.logout(); dismiss()
                        }
                    }
                } else {
                    Section(isRegister ? "离线注册" : "离线登录") {
                        TextField("账号", text: $user)
                            .textInputAutocapitalization(.never)
                        SecureField("密码", text: $password)
                        if let error { Text(error).foregroundStyle(.red) }
                        Button(isRegister ? "注册并登录" : "登录") {
                            error = isRegister
                                ? settings.register(user: user, password: password)
                                : settings.login(user: user, password: password)
                            if error == nil { dismiss() }
                        }
                        Button(isRegister ? "已有账号，去登录" : "没有账号，去注册") {
                            isRegister.toggle(); error = nil
                        }
                    }
                    Section {
                        Text("账号只存本机，密码 PBKDF2 哈希保存，不上传。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("账号")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
            }
        }
    }
}

struct PersonalizeSheet: View {
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.dismiss) var dismiss
    @State private var pickerItem: PhotosPickerItem?

    private let themeColors: [(String, String)] = [
        ("青绿", "#2FBFA5"), ("粉樱", "#F7A8B8"), ("紫", "#8B7CF6"), ("粉红", "#F06292"),
        ("红", "#E53935"), ("绿", "#43A047"), ("青", "#00ACC1"), ("蓝", "#3A7BD5"),
        ("棕", "#8D6E63"), ("紫灰", "#7E7A9B"),
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("自定义主题色（同步图标/进度条）") {
                    FlowLayout(spacing: 10) {
                        ForEach(themeColors, id: \.1) { name, hex in
                            Button {
                                settings.themeHex = hex
                            } label: {
                                VStack(spacing: 4) {
                                    Circle().fill(Color(hex: hex) ?? .gray)
                                        .frame(width: 40, height: 40)
                                        .overlay {
                                            if settings.themeHex == hex {
                                                Image(systemName: "checkmark").foregroundStyle(.white)
                                            }
                                        }
                                    Text(name).font(.caption2)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Section("背景") {
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Label("选择壁纸图片", systemImage: "photo")
                    }
                    if settings.backgroundImageData != nil {
                        Button("清除当前背景图片", role: .destructive) {
                            settings.backgroundImageData = nil
                        }
                        VStack(alignment: .leading) {
                            Text("壁纸模糊 \(Int(settings.backgroundBlur))")
                            Slider(value: $settings.backgroundBlur, in: 0...40)
                        }
                    }
                    Text("无壁纸时使用动态流光背景，颜色跟随主题色。")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Wallhaven") {
                    TextField("API Key（解锁 NSFW，仅存本机）", text: $settings.wallhavenKey)
                        .textInputAutocapitalization(.never)
                }
            }
            .navigationTitle("个性化")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
            .onChange(of: pickerItem) { item in
                Task {
                    if let item, let data = try? await item.loadTransferable(type: Data.self) {
                        settings.backgroundImageData = data
                    }
                }
            }
        }
    }
}

struct WebsitesSheet: View {
    @Environment(\.dismiss) var dismiss
    @State private var loginSite: Site?

    var body: some View {
        NavigationStack {
            List {
                Section("视频站") {
                    ForEach(Sites.video) { site in siteRow(site) }
                }
                Section("写真站") {
                    ForEach(Sites.photo) { site in siteRow(site) }
                }
            }
            .navigationTitle("网站")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
            .sheet(item: $loginSite) { site in
                if let login = site.loginURL, let url = URL(string: login) {
                    NavigationStack {
                        WebPageView(url: url)
                            .navigationTitle("\(site.name) 登录")
                            .toolbar {
                                ToolbarItem(placement: .confirmationAction) {
                                    Button("完成") { loginSite = nil }
                                }
                            }
                    }
                }
            }
        }
    }

    private func siteRow(_ site: Site) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(site.name)
                Text(site.host).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if site.loginURL != nil {
                Button("原站登录") { loginSite = site }
                    .font(.subheadline)
            }
            if let url = URL(string: site.homeURL) {
                Link("打开", destination: url).font(.subheadline)
            }
        }
    }
}

/// 通用网页（原站登录等）：不收集官网密码，登录态存 WebView Cookie 供直连转发
struct WebPageView: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let wv = WKWebView(frame: .zero, configuration: config)
        wv.customUserAgent = DirectEngine.userAgent
        wv.load(URLRequest(url: url, timeoutInterval: 30))
        return wv
    }
    func updateUIView(_ wv: WKWebView, context: Context) {}
}

struct LogsSheet: View {
    @Environment(\.dismiss) var dismiss
    @State private var text = AppLog.shared.all()

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(text.isEmpty ? "暂无日志" : text)
                    .font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .textSelection(.enabled)
            }
            .navigationTitle("运行日志")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("刷新") { text = AppLog.shared.all() }
                        ShareLink(item: text) { Text("导出日志") }
                        Button("清空", role: .destructive) {
                            AppLog.shared.clear(); text = ""
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
    }
}

struct AboutSheet: View {
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section("AV聚合 iOS") {
                    LabeledContent("版本", value: "1.9.1 (191)")
                    LabeledContent("视频站", value: "MissAV / Jable / JavDock / JavRate / XMoreX")
                    LabeledContent("写真站", value: "Cosers爱 / VtaCoser / V2PH / Wallhaven / 秀人网 / Hentai Cosplay")
                }
                Section {
                    Text("直连优先，验证拦截走 WebView；播放失败自动切源，原站页兜底。未签名包需 AltStore/SideStore 自签。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("关于")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
        }
    }
}
