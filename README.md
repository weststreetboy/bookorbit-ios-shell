# BookOrbit iOS Shell

BookOrbit 官方只提供 Web 端（PWA），没有 iOS 原生 App。本仓库是一个极简 **WKWebView 壳**：装到 iPhone / iPad 上后，输入 NAS 上的 BookOrbit 地址（如 `http://192.168.50.4:13813`）即可全屏使用，支持下拉刷新、手势返回、长期登录态（Cookie / localStorage 持久化）。

IPA 由 GitHub Actions 在 macOS runner 上编译，**不签名**（仅 ldid ad-hoc），可直接用 **TrollStore（巨魔）** 安装。

## 目录

- `project.yml`：XcodeGen 工程描述（Bundle ID `site.angelstudio.bookorbit`，支持 iPhone + iPad，最低 iOS 15）
- `Sources/`：SwiftUI 源码（RootView / WebViewContainer / SettingsView）
- `Support/Info.plist`：允许 HTTP 明文访问局域网（ATS 例外）、后台音频
- `.github/workflows/build-ipa.yml`：CI 构建脚本，产物挂在 Release

## 安装（TrollStore）

1. 下载 Release 里的 `BookOrbit.ipa`
2. TrollStore → 右上角 `+` → 选择该 IPA → Install
3. 打开 App，首次启动会要求填服务器地址

## 本地构建（需要 macOS + Xcode）

```bash
brew install xcodegen ldid
xcodegen generate
xcodebuild -project BookOrbit.xcodeproj -scheme BookOrbit -sdk iphoneos -configuration Release -derivedDataPath build CODE_SIGNING_ALLOWED=NO
mkdir -p Payload && cp -R build/Build/Products/Release-iphoneos/BookOrbit.app Payload/
ldid -S Payload/BookOrbit.app/BookOrbit
zip -qry BookOrbit.ipa Payload
```
