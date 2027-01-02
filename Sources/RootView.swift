import SwiftUI
import UIKit

enum ConnectPhase {
    case idle
    case probing
    case ready
    case failed(String)
}

struct RootView: View {
    @AppStorage("serverURL") private var serverURL: String = ""
    @State private var showSettings: Bool = false
    @State private var phase: ConnectPhase = .idle
    @State private var detail: String = ""
    @State private var healthLine: String = ""
    @State private var blankInfo: String? = nil
    @State private var reloadToken = UUID()

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Color(UIColor.systemBackground).ignoresSafeArea()
            content
        }
        .sheet(isPresented: $showSettings, onDismiss: {
            if targetURL != nil {
                Task { await connect(force: true) }
            }
        }) {
            SettingsView(serverURL: $serverURL)
        }
        .onAppear {
            if targetURL == nil {
                showSettings = true
            } else {
                Task { await connect(force: false) }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .ready:
            readyView
        case .probing:
            probeView
        case .failed(let message):
            failView(message)
        case .idle:
            idleView
        }
    }

    @ViewBuilder
    private var readyView: some View {
        if let url = targetURL {
            ZStack(alignment: .bottom) {
                WebViewContainer(
                    url: url,
                    onFail: { message in
                        withAnimation { phase = .failed(message) }
                    },
                    onBlank: { info in
                        withAnimation { blankInfo = info }
                    }
                )
                .id(reloadToken)
                .ignoresSafeArea(edges: .bottom)

                if let info = blankInfo {
                    blankCard(info)
                }

                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        gearButton
                    }
                }
            }
        } else {
            idleView
        }
    }

    private func blankCard(_ info: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "rectangle.on.rectangle.slash")
                    .foregroundColor(.orange)
                Text("页面已加载，但内容为空")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button {
                    withAnimation { blankInfo = nil }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
            }
            Text(info)
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Button("重新加载") { reloadPage() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                Button("复制诊断") { copyDiagnostics() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                if let url = targetURL {
                    Button("Safari") { UIApplication.shared.open(url) }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
        .padding(.horizontal, 14)
        .padding(.bottom, 78)
    }

    private var idleView: some View {
        VStack(spacing: 16) {
            Text("BookOrbit")
                .font(.system(size: 34, weight: .bold))
            Text("还没有设置服务器地址")
                .font(.subheadline)
                .foregroundColor(.secondary)
            Button("设置服务器") { showSettings = true }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var probeView: some View {
        VStack(spacing: 14) {
            ProgressView()
            Text("正在连接服务器…")
                .font(.headline)
            Text(targetURL?.absoluteString ?? "")
                .font(.footnote)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            if !detail.isEmpty {
                Text(detail)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }
            Button("修改地址") { showSettings = true }
                .buttonStyle(.bordered)
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func failView(_ message: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 44))
                .foregroundColor(.orange)
            Text("连不上服务器")
                .font(.headline)
            Text(message)
                .font(.footnote)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            VStack(alignment: .leading, spacing: 6) {
                Text("请依次确认：")
                Text("1. 手机和 NAS 连的是同一个 Wi-Fi（不要走蜂窝或别的网段）")
                Text("2. NAS 上 BookOrbit 套件是「运行中」")
                Text("3. 设置 → 隐私与安全性 → 本地网络 → BookOrbit 已打开")
            }
            .font(.caption)
            .foregroundColor(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 30)

            HStack(spacing: 12) {
                Button("重试") {
                    Task { await connect(force: true) }
                }
                .buttonStyle(.borderedProminent)

                Button("修改地址") { showSettings = true }
                    .buttonStyle(.bordered)

                if let url = targetURL {
                    Button("用 Safari 打开") { UIApplication.shared.open(url) }
                        .buttonStyle(.bordered)
                }
            }
            .padding(.top, 4)

            if !healthLine.isEmpty {
                Text("健康检查：\(healthLine)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var gearButton: some View {
        Button {
            showSettings = true
        } label: {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.secondary)
                .frame(width: 40, height: 40)
                .background(.ultraThinMaterial, in: Circle())
        }
        .padding(.trailing, 14)
        .padding(.bottom, 24)
    }

    private var targetURL: URL? {
        let raw = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, let url = URL(string: raw), url.host != nil else {
            return nil
        }
        return url
    }

    private func reloadPage() {
        blankInfo = nil
        reloadToken = UUID()
        Task { await connect(force: true) }
    }

    private func copyDiagnostics() {
        var lines = ["URL: \(serverURL)", "健康检查: \(healthLine.isEmpty ? "未执行" : healthLine)"]
        if let info = blankInfo, !info.isEmpty {
            lines.append("页面: \(info)")
        }
        UIPasteboard.general.string = lines.joined(separator: "\n")
        withAnimation {
            blankInfo = "诊断信息已复制到剪贴板，直接粘贴发我就行。\n" + (blankInfo ?? "")
        }
    }

    @MainActor
    private func connect(force: Bool) async {
        guard let url = targetURL else {
            phase = .idle
            return
        }
        if !force, case .ready = phase { return }
        phase = .probing
        detail = "正在请求 \(url.absoluteString)/api/v1/health"

        var request = URLRequest(url: URL(string: url.absoluteString + "/api/v1/health") ?? url)
        request.timeoutInterval = 8
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.httpMethod = "GET"

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            let body = String(data: data.prefix(180), encoding: .utf8) ?? ""
            healthLine = "HTTP \(code) \(data.count)B \(body)"
            detail = "HTTP \(code)，收到 \(data.count) 字节"
            withAnimation { phase = .ready }
        } catch {
            healthLine = "失败"
            detail = ""
            withAnimation { phase = .failed(Self.describe(error, url: url)) }
        }
    }

    private static func describe(_ error: Error, url: URL) -> String {
        let ns = error as NSError
        guard ns.domain == NSURLErrorDomain else {
            return "连接失败：\(ns.localizedDescription)"
        }
        switch ns.code {
        case NSURLErrorCannotConnectToHost:
            return "无法连接 \(url.host ?? "服务器")：端口 \(url.port.map { String($0) } ?? "-") 没开，或 NAS 上 BookOrbit 还没启动（-1004）。"
        case NSURLErrorNotConnectedToInternet:
            return "系统报告“没有网络”（-1009）。如果是局域网访问被拒，请到 设置 → 隐私与安全性 → 本地网络 里把 BookOrbit 打开。"
        case NSURLErrorTimedOut:
            return "连接超时（-1001）：手机可能不在同一 Wi-Fi，或路由器开了 AP 隔离。"
        case NSURLErrorCannotFindHost:
            return "找不到主机 \(url.host ?? "")（-1003），请检查 IP 是否写错。"
        case NSURLErrorNetworkConnectionLost:
            return "连接被断开（-1005），请重试。"
        case NSURLErrorDataNotAllowed:
            return "系统不允许这个 App 发数据（-1020）：去 设置 → 蜂窝网络 把 BookOrbit 的「无线数据」改成「无线局域网与蜂窝网络」，并关掉正在运行的 VPN/代理。"
        case NSURLErrorAppTransportSecurityRequiresSecureConnection:
            return "被 iOS 的 ATS 拦截（-1022），该地址需要 https。"
        default:
            return "连接失败：\(ns.localizedDescription)（\(ns.code)）"
        }
    }
}
