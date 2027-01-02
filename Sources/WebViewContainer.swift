import SwiftUI
import WebKit

/// WKWebView 壳：
/// - 注入 ES2023 小 polyfill（iOS 16.3 没有 findLast / toSorted / groupBy 等）
/// - 注入诊断脚本，收集 JS 错误与被拦截的资源
/// - 页面加载完成后在 0.3s / 1.5s / 3.5s 三次检查 body 是否真的有内容
/// - 判定空白后不销毁 WebView，只是回调给上层做浮层提示
struct WebViewContainer: UIViewRepresentable {
    let url: URL
    var onFail: (String) -> Void = { _ in }
    var onBlank: (String) -> Void = { _ in }

    func makeCoordinator() -> Coordinator {
        Coordinator(url: url, onFail: onFail, onBlank: onBlank)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.websiteDataStore = .default()
        configuration.userContentController.addUserScript(
            WKUserScript(source: WebViewContainer.polyfillJS, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        )
        configuration.userContentController.addUserScript(
            WKUserScript(source: WebViewContainer.collectorJS, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        )

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.scrollView.bounces = true

        let refresh = UIRefreshControl()
        refresh.addTarget(context.coordinator, action: #selector(Coordinator.refresh(_:)), for: .valueChanged)
        webView.scrollView.refreshControl = refresh

        context.coordinator.webView = webView
        context.coordinator.start()
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if webView.url == nil {
            context.coordinator.start()
        }
    }

    static let polyfillJS = """
    (function(){
      try{
        var A = Array.prototype, T = Object.prototype;
        if (!A.findLast) A.findLast = function(fn, t){ for (var i=this.length-1;i>=0;i--){ if (fn.call(t,this[i],i,this)) return this[i]; } return void 0; };
        if (!A.findLastIndex) A.findLastIndex = function(fn, t){ for (var i=this.length-1;i>=0;i--){ if (fn.call(t,this[i],i,this)) return i; } return -1; };
        if (!A.toSorted) A.toSorted = function(cmp){ var a = A.slice.call(this); return a.sort(cmp); };
        if (!A.toReversed) A.toReversed = function(){ var a = A.slice.call(this); return a.reverse(); };
        if (!A.toSpliced) A.toSpliced = function(start, del){ var a = A.slice.call(this); var rest = A.slice.call(arguments, 2); a.splice.apply(a, [start, del].concat(rest)); return a; };
        if (!A.with) A.with = function(i, v){ var a = A.slice.call(this); var k = i < 0 ? a.length + i : i; a[k] = v; return a; };
        if (!Object.groupBy) Object.groupBy = function(items, fn){ var r = Object.create(null), i = 0; for (var it of items){ var k = String(fn(it, i++)); (r[k] || (r[k] = [])).push(it); } return r; };
        if (!Map.groupBy) Map.groupBy = function(items, fn){ var r = new Map(), i = 0; for (var it of items){ var k = fn(it, i++); if (!r.has(k)) r.set(k, []); r.get(k).push(it); } return r; };
        if (!Promise.withResolvers) Promise.withResolvers = function(){ var res, rej; var p = new Promise(function(a, b){ res = a; rej = b; }); return { promise: p, resolve: res, reject: rej }; };
        if (!Object.hasOwn) Object.hasOwn = function(o, k){ return T.hasOwnProperty.call(o, k); };
      }catch(_){}
    })();
    """

    static let collectorJS = """
    (function(){
      window.__boDiag = { errs: [], res: [] };
      function rec(e){
        try{
          var t = e && e.target;
          if (t && t !== window && t.tagName && (t.src || t.href)) {
            window.__boDiag.res.push(String(t.tagName).toLowerCase() + ' ' + (t.src || t.href));
          } else if (e && e.message) {
            window.__boDiag.errs.push(String(e.message));
          }
        }catch(_){}
      }
      window.addEventListener('error', rec, true);
      window.addEventListener('unhandledrejection', function(e){
        try{
          var r = e && e.reason;
          window.__boDiag.errs.push('promise: ' + (r && r.message ? r.message : String(r)));
        }catch(_){}
      });
    })();
    """

    static let probeJS = """
    (function(){try{
      var d = window.__boDiag || { errs: [], res: [] };
      var b = document.body;
      var t = b ? (b.innerText || '').trim() : '';
      var n = b ? b.querySelectorAll('canvas,video,img,svg,input,iframe,button,a').length : 0;
      var k = b ? b.children.length : 0;
      return JSON.stringify({ ok: (t.length > 0 || n > 0), textLen: t.length, kids: k, errs: d.errs.slice(0,3), res: d.res.slice(0,3) });
    }catch(_){ return '{}'; }})()
    """

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        weak var webView: WKWebView?
        private let url: URL
        private let onFail: (String) -> Void
        private let onBlank: (String) -> Void
        private var watchdog: DispatchWorkItem?
        private var checks: [DispatchWorkItem] = []
        private var finished = false

        init(url: URL, onFail: @escaping (String) -> Void, onBlank: @escaping (String) -> Void) {
            self.url = url
            self.onFail = onFail
            self.onBlank = onBlank
        }

        func start() {
            finished = false
            cancelAll()
            webView?.load(URLRequest(url: url))

            let work = DispatchWorkItem { [weak self] in
                guard let self = self, !self.finished else { return }
                self.finished = true
                self.onFail("服务器 12 秒内没有返回页面。可以先用 Safari 打开同一地址确认服务是否在跑。")
            }
            watchdog = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: work)
        }

        @objc func refresh(_ control: UIRefreshControl) {
            start()
            control.endRefreshing()
        }

        private func cancelAll() {
            watchdog?.cancel()
            checks.forEach { $0.cancel() }
            checks.removeAll()
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            finished = true
            watchdog?.cancel()
            webView.scrollView.refreshControl?.endRefreshing()
            scheduleChecks(delays: [0.3, 1.5, 3.5])
        }

        private func scheduleChecks(delays: [Double]) {
            checks.forEach { $0.cancel() }
            checks.removeAll()
            for (index, delay) in delays.enumerated() {
                let isLast = index == delays.count - 1
                let work = DispatchWorkItem { [weak self] in
                    self?.probe(isLast: isLast)
                }
                checks.append(work)
                DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
            }
        }

        private func probe(isLast: Bool) {
            guard let webView = webView else { return }
            webView.evaluateJavaScript(WebViewContainer.probeJS) { [weak self] value, _ in
                guard let self = self else { return }
                let json = (value as? String) ?? "{}"
                let dict = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any] ?? [:]
                let ok = (dict["ok"] as? Bool) ?? false
                if ok {
                    self.checks.forEach { $0.cancel() }
                    self.checks.removeAll()
                    return
                }
                guard isLast else { return }
                let textLen = (dict["textLen"] as? Int) ?? 0
                let kids = (dict["kids"] as? Int) ?? 0
                let errs = (dict["errs"] as? [String]) ?? []
                let res = (dict["res"] as? [String]) ?? []

                var lines: [String] = ["正文 \(textLen) 字 / body 子节点 \(kids) 个"]
                if !errs.isEmpty {
                    lines.append("JS 错误：" + errs.prefix(2).joined(separator: " | "))
                }
                if !res.isEmpty {
                    lines.append("资源失败：" + res.prefix(2).joined(separator: " | "))
                }
                self.onBlank(lines.joined(separator: "\n"))
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            report(error)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            report(error)
        }

        private func report(_ error: Error) {
            finished = true
            cancelAll()
            webView?.scrollView.refreshControl?.endRefreshing()
            let ns = error as NSError
            onFail("页面加载失败：\(ns.localizedDescription)（\(ns.code)）")
        }
    }
}
