import SwiftUI
import CommonCrypto

/// 全局设置：主题色、背景、收藏、下载记录、离线账号、Wallhaven Key。
/// 收藏按账号隔离；离线账号 PBKDF2-HmacSHA256（10 万次 + 16 字节盐），不存明文。
@MainActor
final class SettingsStore: ObservableObject {
    @Published var themeHex: String {
        didSet { UserDefaults.standard.set(themeHex, forKey: "themeHex") }
    }
    @Published var backgroundImageData: Data? {
        didSet {
            if let d = backgroundImageData {
                try? d.write(to: Self.backgroundURL)
            } else {
                try? FileManager.default.removeItem(at: Self.backgroundURL)
            }
        }
    }
    @Published var backgroundBlur: Double {
        didSet { UserDefaults.standard.set(backgroundBlur, forKey: "bgBlur") }
    }
    @Published var flowColorHex: String {
        didSet { UserDefaults.standard.set(flowColorHex, forKey: "flowHex") }
    }
    @Published var wallhavenKey: String {
        didSet { UserDefaults.standard.set(wallhavenKey, forKey: "wallhavenKey") }
    }
    @Published private(set) var currentUser: String?
    @Published private(set) var favorites: [VideoItem] = []
    @Published private(set) var downloads: [DownloadRecord] = []

    struct DownloadRecord: Identifiable, Codable {
        var id: String { url + "|" + "\(date.timeIntervalSince1970)" }
        var title: String
        var url: String
        var isPhoto: Bool
        var date: Date
    }

    static var backgroundURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("custom-background.jpg")
    }

    init() {
        let d = UserDefaults.standard
        themeHex = d.string(forKey: "themeHex") ?? "#2FBFA5"
        backgroundBlur = d.object(forKey: "bgBlur") as? Double ?? 18
        flowColorHex = d.string(forKey: "flowHex") ?? "#3A7BD5"
        wallhavenKey = d.string(forKey: "wallhavenKey") ?? ""
        backgroundImageData = try? Data(contentsOf: Self.backgroundURL)
        currentUser = d.string(forKey: "currentUser")
        loadFavorites(); loadDownloads()
    }

    var themeColor: Color { Color(hex: themeHex) ?? .teal }
    var flowColor: Color { Color(hex: flowColorHex) ?? .blue }

    // MARK: 离线账号

    private func accountKey(_ user: String) -> String { "account.\(user.lowercased())" }

    func register(user: String, password: String) -> String? {
        let name = user.trimmingCharacters(in: .whitespaces)
        guard name.count >= 2, password.count >= 4 else { return "账号至少 2 位、密码至少 4 位" }
        guard UserDefaults.standard.data(forKey: accountKey(name)) == nil else { return "账号已存在" }
        var salt = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, salt.count, &salt)
        let hash = Self.pbkdf2(password: password, salt: Data(salt))
        let record = Data(salt) + hash
        UserDefaults.standard.set(record, forKey: accountKey(name))
        setCurrentUser(name)
        return nil
    }

    func login(user: String, password: String) -> String? {
        let name = user.trimmingCharacters(in: .whitespaces)
        guard let record = UserDefaults.standard.data(forKey: accountKey(name)), record.count > 16 else {
            return "账号不存在"
        }
        let salt = record.prefix(16)
        let expected = record.suffix(from: 16)
        let actual = Self.pbkdf2(password: password, salt: Data(salt))
        guard actual == Data(expected) else { return "密码错误" }
        setCurrentUser(name)
        return nil
    }

    func logout() { setCurrentUser(nil) }

    private func setCurrentUser(_ name: String?) {
        currentUser = name
        UserDefaults.standard.set(name, forKey: "currentUser")
        loadFavorites()
    }

    static func pbkdf2(password: String, salt: Data) -> Data {
        var derived = [UInt8](repeating: 0, count: 32)
        let passwordBytes = Array(password.utf8)
        salt.withUnsafeBytes { saltPtr in
            _ = CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2),
                passwordBytes, passwordBytes.count,
                saltPtr.bindMemory(to: UInt8.self).baseAddress, salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                100_000, &derived, derived.count)
        }
        return Data(derived)
    }

    // MARK: 收藏（按账号隔离，存详情地址，打开时重新解析播放源）

    private var favoritesKey: String { "favorites.\(currentUser ?? "guest")" }

    func isFavorite(_ item: VideoItem) -> Bool { favorites.contains { $0.id == item.id } }

    func toggleFavorite(_ item: VideoItem) {
        if isFavorite(item) {
            favorites.removeAll { $0.id == item.id }
        } else {
            favorites.insert(item, at: 0)
        }
        saveFavorites()
    }

    func removeFavorite(_ item: VideoItem) {
        favorites.removeAll { $0.id == item.id }
        saveFavorites()
    }

    private func loadFavorites() {
        guard let data = UserDefaults.standard.data(forKey: favoritesKey),
              let list = try? JSONDecoder().decode([VideoItem].self, from: data) else {
            favorites = []; return
        }
        favorites = list
    }

    private func saveFavorites() {
        if let data = try? JSONEncoder().encode(favorites) {
            UserDefaults.standard.set(data, forKey: favoritesKey)
        }
    }

    // MARK: 下载记录

    func addDownload(title: String, url: String, isPhoto: Bool) {
        downloads.insert(DownloadRecord(title: title, url: url, isPhoto: isPhoto, date: Date()), at: 0)
        if let data = try? JSONEncoder().encode(downloads) {
            UserDefaults.standard.set(data, forKey: "downloads")
        }
    }

    private func loadDownloads() {
        guard let data = UserDefaults.standard.data(forKey: "downloads"),
              let list = try? JSONDecoder().decode([DownloadRecord].self, from: data) else { return }
        downloads = list
    }
}

extension Color {
    init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt64(s, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xFF) / 255,
                  green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255)
    }
}
