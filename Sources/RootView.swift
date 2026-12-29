import SwiftUI

struct RootView: View {
    @AppStorage("serverURL") private var serverURL: String = ""
    @State private var showSettings: Bool = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            placeholder
            if let url = targetURL {
                WebViewContainer(url: url)
                    .id(url.absoluteString)
                    .ignoresSafeArea(edges: .bottom)
                gearButton
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(serverURL: $serverURL)
        }
        .onAppear {
            if targetURL == nil {
                showSettings = true
            }
        }
    }

    @ViewBuilder
    private var placeholder: some View {
        if targetURL == nil {
            VStack(spacing: 16) {
                Text("BookOrbit")
                    .font(.system(size: 34, weight: .bold))
                Text("还没有设置服务器地址")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Button("设置服务器") {
                    showSettings = true
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(UIColor.systemBackground))
            .ignoresSafeArea()
        }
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
}
