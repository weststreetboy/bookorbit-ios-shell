import SwiftUI
import WebKit

struct WebViewContainer: UIViewRepresentable {
    let url: URL
    var onFail: (String) -> Void = { _ in }

    func makeCoordinator() -> Coordinator {
        Coordinator(url: url, onFail: onFail)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.websiteDataStore = .default()

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.scrollView.bounces = true

        let refresh = UIRefreshControl()
        refresh.addTarget(context.coordinator, action: #selector(Coordinator.refresh(_:)), for: .valueChanged)
        webView.scrollView.refreshControl = refresh

        context.coordinator.webView = webView
        context.coordinator.loadWithWatchdog()
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if webView.url == nil {
            context.coordinator.loadWithWatchdog()
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        weak var webView: WKWebView?
        private let url: URL
        private let onFail: (String) -> Void
        private var watchdog: DispatchWorkItem?
        private var reported = false

        init(url: URL, onFail: @escaping (String) -> Void) {
            self.url = url
            self.onFail = onFail
        }

        func loadWithWatchdog() {
            reported = false
            webView?.load(URLRequest(url: url))

            watchdog?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self = self, !self.reported else { return }
                self.reported = true
                self.onFail("服务器能连通，但页面 10 秒内没有渲染完成。可以先用 Safari 打开同一地址对比一次。")
            }
            watchdog = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: work)
        }

        @objc func refresh(_ control: UIRefreshControl) {
            loadWithWatchdog()
            control.endRefreshing()
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            watchdog?.cancel()
            webView.scrollView.refreshControl?.endRefreshing()
            let script = "(function(){var b=document.body;if(!b){return 'empty';}var t=(b.innerText||'').trim();if(t.length>0){return 'ok';}var n=b.querySelectorAll('canvas,video,img,svg,input').length;return n>0?'ok':'empty';})()"
            webView.evaluateJavaScript(script) { [weak self] value, _ in
                guard let self = self, !self.reported else { return }
                if let text = value as? String, text == "empty" {
                    self.reported = true
                    self.onFail("页面已加载，但内容为空：多半是前端 JavaScript 执行失败，可以先用 Safari 打开同一地址对比。")
                }
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            report(error)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            report(error)
        }

        private func report(_ error: Error) {
            watchdog?.cancel()
            webView?.scrollView.refreshControl?.endRefreshing()
            guard !reported else { return }
            reported = true
            let ns = error as NSError
            onFail("页面加载失败：\(ns.localizedDescription)（\(ns.code)）")
        }
    }
}
