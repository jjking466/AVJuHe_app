import SwiftUI
import AVKit
import WebKit

/// 原生播放器：AVPlayer + 带 Referer/Cookie 的流请求；无首帧/纯音频/预览短流自动切源。
struct NativePlayerView: UIViewControllerRepresentable {
    let streamURL: String
    let referer: String
    var expectedDuration: Int = 0
    var onFailure: (String) -> Void

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.allowsPictureInPicturePlayback = true
        controller.player = makePlayer()
        controller.player?.play()
        context.coordinator.watch(controller: controller)
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if context.coordinator.currentURL != streamURL {
            context.coordinator.currentURL = streamURL
            controller.player = makePlayer()
            controller.player?.play()
            context.coordinator.watch(controller: controller)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(onFailure: onFailure, expectedDuration: expectedDuration) }

    private func makePlayer() -> AVPlayer? {
        guard let url = URL(string: streamURL) else { return nil }
        let asset = AVURLAsset(url: url, options: [
            "AVURLAssetHTTPHeaderFieldsKey": [
                "User-Agent": DirectEngine.userAgent,
                "Referer": referer,
            ],
        ])
        let item = AVPlayerItem(asset: asset)
        return AVPlayer(playerItem: item)
    }

    final class Coordinator {
        var currentURL: String = ""
        let onFailure: (String) -> Void
        let expectedDuration: Int
        private var timer: Timer?
        private var reported = false

        init(onFailure: @escaping (String) -> Void, expectedDuration: Int) {
            self.onFailure = onFailure
            self.expectedDuration = expectedDuration
        }

        func watch(controller: AVPlayerViewController) {
            timer?.invalidate()
            reported = false
            let start = Date()
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self, weak controller] _ in
                guard let self, let player = controller?.player, let item = player.currentItem else { return }
                let elapsed = Date().timeIntervalSince(start)
                // 预览短流：时长明显短于正片
                let duration = item.duration.seconds
                if duration.isFinite, duration > 0, duration < 60,
                   self.expectedDuration > 300, !self.reported {
                    self.reported = true
                    AppLog.shared.log("Player", "预览短流 dur=\(Int(duration)) expected=\(self.expectedDuration) 切源")
                    self.onFailure("preview")
                    return
                }
                if item.status == .failed, !self.reported {
                    self.reported = true
                    AppLog.shared.log("Player", "播放失败 \(item.error?.localizedDescription ?? "")")
                    self.onFailure("failed")
                    return
                }
                // 10 秒无首帧（时间不动且无视频尺寸）
                let hasVideo = item.presentationSize.width > 0
                if elapsed > 10, player.currentTime().seconds < 0.5, !hasVideo, !self.reported {
                    self.reported = true
                    AppLog.shared.log("Player", "10秒无首帧切源")
                    self.onFailure("no-frame")
                }
            }
        }
    }
}

/// 原站页播放兜底：加载原详情页，JS 定位播放器铺满、清广告弹窗、点 18+ 确认；
/// 主框架只许本站域，广告跳转拦截保页。
struct OriginalPageView: UIViewRepresentable {
    let url: URL
    let siteHost: String

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let wv = WKWebView(frame: .zero, configuration: config)
        wv.customUserAgent = DirectEngine.userAgent
        wv.navigationDelegate = context.coordinator
        wv.scrollView.isScrollEnabled = false
        wv.load(URLRequest(url: url, timeoutInterval: 30))
        return wv
    }

    func updateUIView(_ wv: WKWebView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(siteHost: siteHost) }

    final class Coordinator: NSObject, WKNavigationDelegate {
        let siteHost: String
        private var timer: Timer?

        init(siteHost: String) { self.siteHost = siteHost }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if navigationAction.targetFrame?.isMainFrame == true,
               let host = navigationAction.request.url?.host {
                let root = siteHost.split(separator: ".").suffix(2).joined(separator: ".")
                if !host.hasSuffix(root) {
                    AppLog.shared.log("Player", "原站页拦截外站跳转 \(host)")
                    decisionHandler(.cancel)
                    return
                }
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            AppLog.shared.log("Player", "原站页加载完成 \(AppLog.safe(webView.url?.absoluteString ?? ""))")
            timer?.invalidate()
            var rounds = 0
            timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self, weak webView] _ in
                rounds += 1
                if rounds > 40 { self?.timer?.invalidate(); return }
                webView?.evaluateJavaScript(Self.fixJS, completionHandler: nil)
            }
            webView.evaluateJavaScript(Self.fixJS, completionHandler: nil)
        }

        /// 不搬节点、不隐藏播放器祖先；显式 px 铺满（不用 vh，安卓版教训）；
        /// 清广告弹窗、点 18+ 确认、暂停时 play()。
        static let fixJS = """
        (() => {
          // 18+ 确认
          document.querySelectorAll('button, a, div').forEach(el => {
            const t = (el.textContent || '').trim();
            if (/^(CONFIRM|Enter|I am 18|确认|进入)$/i.test(t)) el.click();
          });
          // 广告弹窗清理：fixed 高层级且含广告特征/关闭钮的容器
          document.querySelectorAll('div, iframe, ins').forEach(el => {
            const s = getComputedStyle(el);
            const cls = (el.className || '') + ' ' + (el.id || '');
            const isAd = /ad|banner|pop|promo|flipkart/i.test(cls) ||
              (el.tagName === 'IFRAME' && /creative|exoclick|juicyads|tsyndicate|stripchat/i.test(el.src || ''));
            if (isAd && s.position === 'fixed' && parseInt(s.zIndex || '0') > 100) el.remove();
          });
          const video = document.querySelector('video');
          const iframe = document.querySelector('iframe[src*="embed"], iframe[src*="player"], .player-box iframe');
          const target = video || iframe ||
            document.querySelector('.plyr, .video-js, [class*="player-box"], [class*="player"]');
          if (!target) return 'noplayer';
          const w = window.innerWidth, h = window.innerHeight;
          let el = target;
          for (let i = 0; i < 4 && el; i++) {
            el.style.transform = 'none'; el.style.filter = 'none';
            el = el.parentElement;
          }
          target.style.cssText += ';position:fixed!important;left:0!important;top:0!important;' +
            'width:' + w + 'px!important;height:' + h + 'px!important;z-index:9999!important;' +
            'background:#000!important;object-fit:contain!important;';
          document.body.style.overflow = 'hidden';
          if (video) {
            if (video.paused) {
              const p = video.play();
              if (p) p.catch(() => { video.muted = true; video.play(); });
            }
            return 'video rs=' + video.readyState + ' t=' + video.currentTime.toFixed(1) +
                   ' vw=' + video.videoWidth + 'x' + video.videoHeight;
          }
          return 'iframe/container';
        })()
        """
    }
}

/// 网页 embed 源播放
struct EmbedPlayerView: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let wv = WKWebView(frame: .zero, configuration: config)
        wv.customUserAgent = DirectEngine.userAgent
        wv.load(URLRequest(url: url, timeoutInterval: 30))
        return wv
    }
    func updateUIView(_ wv: WKWebView, context: Context) {}
}
