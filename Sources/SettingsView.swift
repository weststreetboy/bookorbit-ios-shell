import SwiftUI

struct SettingsView: View {
    @Binding var serverURL: String
    @Environment(\.dismiss) private var dismiss
    @State private var draft: String = ""

    var body: some View {
        NavigationView {
            Form {
                Section {
                    TextField("http://192.168.1.10:13813", text: $draft)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                } header: {
                    Text("服务器地址")
                } footer: {
                    Text("填写 NAS 的 IP 与端口，例如 http://192.168.50.4:13813。打不开时请确认手机与 NAS 在同一 Wi-Fi，并在 设置 → 隐私与安全性 → 本地网络 中允许 BookOrbit。")
                }

                Section {
                    Button {
                        save()
                    } label: {
                        Text("保存并连接")
                    }
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .navigationTitle("设置")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onAppear {
            draft = serverURL
        }
    }

    private func save() {
        var value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = value.lowercased()
        if !lower.hasPrefix("http://") && !lower.hasPrefix("https://") {
            value = "http://" + value
        }
        while value.hasSuffix("/") {
            value.removeLast()
        }
        serverURL = value
        dismiss()
    }
}
