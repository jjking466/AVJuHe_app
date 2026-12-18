import SwiftUI

/// 底栏：首页/标签/写真/我的，悬浮液态玻璃、只显示图标。
/// 单层切换（key 区分），无页面残影。
struct ContentView: View {
    @State private var tab = 0
    private let icons = ["house.fill", "tag.fill", "photo.stack.fill", "person.fill"]

    var body: some View {
        ZStack(alignment: .bottom) {
            AppBackground()
            Group {
                switch tab {
                case 0: HomeView()
                case 1: TagsView()
                case 2: PhotosView()
                default: MineView()
                }
            }
            .id(tab)

            HStack(spacing: 8) {
                ForEach(icons.indices, id: \.self) { i in
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { tab = i }
                    } label: {
                        Image(systemName: icons[i])
                            .font(.system(size: 20, weight: .semibold))
                            .frame(width: 58, height: 46)
                            .background {
                                if tab == i {
                                    RoundedRectangle(cornerRadius: 23, style: .continuous)
                                        .fill(.white.opacity(0.28))
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(6)
            .liquidGlass(cornerRadius: 30)
            .padding(.bottom, 10)
        }
    }
}
