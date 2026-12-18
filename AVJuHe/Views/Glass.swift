import SwiftUI

/// iOS 26 液态玻璃近似：半透明材质 + 高光描边 + 柔和阴影（iOS 16 可用 API）。
struct LiquidGlass: ViewModifier {
    var cornerRadius: CGFloat = 20
    var tint: Color? = nil
    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill((tint ?? .white).opacity(tint == nil ? 0.08 : 0.35))
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                LinearGradient(colors: [.white.opacity(0.65), .white.opacity(0.12)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                lineWidth: 1)
                    }
                    .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
            }
    }
}

extension View {
    func liquidGlass(cornerRadius: CGFloat = 20, tint: Color? = nil) -> some View {
        modifier(LiquidGlass(cornerRadius: cornerRadius, tint: tint))
    }
}

/// 全局背景：自定义壁纸（可调模糊）或动态流光色；详情/播放页同步。
struct AppBackground: View {
    @EnvironmentObject var settings: SettingsStore
    @State private var phase: CGFloat = 0

    var body: some View {
        ZStack {
            if let data = settings.backgroundImageData, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: settings.backgroundBlur)
                    .overlay(Color.black.opacity(0.12))
            } else {
                LinearGradient(
                    colors: [settings.flowColor, settings.flowColor.opacity(0.55),
                             settings.themeColor.opacity(0.7), settings.flowColor.opacity(0.85)],
                    startPoint: UnitPoint(x: phase, y: 0),
                    endPoint: UnitPoint(x: 1 - phase, y: 1))
                .onAppear {
                    withAnimation(.easeInOut(duration: 9).repeatForever(autoreverses: true)) {
                        phase = 1
                    }
                }
            }
        }
        .ignoresSafeArea()
    }
}

/// 带 Referer 的远程图（头像/封面防盗链）
struct RemoteImage: View {
    let urlString: String
    var referer: String = ""
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    Color.white.opacity(0.18)
                    Image(systemName: "photo").foregroundStyle(.white.opacity(0.6))
                }
            }
        }
        .task(id: urlString) { await load() }
    }

    private func load() async {
        guard let url = URL(string: urlString), !urlString.isEmpty else { return }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue(DirectEngine.userAgent, forHTTPHeaderField: "User-Agent")
        if !referer.isEmpty { request.setValue(referer, forHTTPHeaderField: "Referer") }
        if let (data, _) = try? await URLSession.shared.data(for: request) {
            image = UIImage(data: data)
        }
    }
}

struct CircularGlassButton: View {
    let systemImage: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44)
                .liquidGlass(cornerRadius: 22)
        }
        .buttonStyle(.plain)
    }
}
