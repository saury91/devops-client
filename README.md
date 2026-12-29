# DevOps Client

基于 Flutter Desktop 的原生桌面设备认证代理（macOS / Windows / Linux）。客户端负责设备身份绑定、工作台授权打开与心跳保活，为“仅在当前机器可用”提供本机侧依据。

本版本由原 Tauri 客户端原生重写，旧实现相关文件已移除，仓库只保留 Flutter 工程；本地数据目录保持兼容，老用户升级后无需重新登录或重新审批设备。

## 客户端流程

```
登录 / 自动登录
  → 加密保存本地配置
  → 启动定时心跳
  → 进入已连接面板
```

点击面板“工作台”圆球时：

```
向服务端申请一次性访问票据
  → 在系统默认浏览器中打开工作台
  → 由服务端完成设备证明与会话校验
```

心跳用于保活与状态同步：正常时维持在线；设备被撤销或会话失效时按服务端返回结果退出、静默重建会话或提示重新登录。

---

## 功能特性

- **设备绑定** — Ed25519 设备身份与 SHA-256 设备指纹
- **设备审批** — 新设备首次登录展示审批状态
- **安全打开工作台** — 通过一次性访问票据在系统默认浏览器打开工作台
- **客户端心跳** — 自动续期、撤销检测、异常自动回退登录页
- **凭据加密** — 本地敏感配置加密保存，不落明文
- **应用更新** — 启动时检查版本并提示；设置页确认后下载、校验 SHA-256 并打开下载包
- **国际化** — 中/英双语，自动检测系统语言
- **系统托盘** — 关闭窗口隐藏到后台，托盘菜单可打开面板/退出
- **跨平台** — macOS（Apple Silicon / Intel）、Windows（x64）、Linux（x64）

---

## 环境要求

| 平台 | 依赖 |
|------|------|
| 全部 | Flutter 3.44+（Dart 3.12+）、just |
| macOS | Xcode、CocoaPods（部署目标 macOS 12.0） |
| Windows | Visual Studio 2022（Desktop development with C++） |
| Linux | `clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libayatana-appindicator3-dev`（运行时需安装 `libayatana-appindicator3`） |

> macOS 工程为 CocoaPods-only。`justfile` 与 CI 已导出 `FLUTTER_SWIFT_PACKAGE_MANAGER=false`；若绕过 `just` 直接运行 `flutter build macos`，请同样带上该环境变量，否则 Flutter 会尝试解析 Swift Package 依赖。

---

## 快速开始

```bash
just install    # flutter pub get
just dev        # flutter run -d macos（热重载）
just check      # flutter analyze
just fmt        # dart format 检查（不修改文件）
just test       # flutter test
just ci         # check + fmt + test，与 CI 一致
just debug      # 构建 macOS Debug 包，快速测试
just build      # 构建 macOS Release 包
just package    # 构建 macOS Release 并打包 dmg 到 dist/（当前机器架构）
just run        # 打开构建好的 Release app
just verify     # check + fmt + test + build
just clean      # 清理构建产物
```

本地构建产物：

```
macOS:   build/macos/Build/Products/Release/DevOps Client.app
Windows: build/windows/x64/runner/Release/
Linux:   build/linux/x64/release/bundle/
dist/:   just package 产出的 devops-client-darwin-<arch>.dmg（Apple Silicon 为 darwin-aarch64，Intel 为 darwin-x86_64）
```

> 本地打包只能产出当前机器的架构：Apple Silicon 机器出 `darwin-aarch64`，Intel Mac 出 `darwin-x86_64`，Flutter macOS Release 不支持交叉编译。

---

## 项目结构

```
lib/
├── main.dart                   # 入口：窗口、托盘、退出拦截、页面切换
├── core/                       # 数据模型、配置、设备身份、网络、心跳、更新、i18n、状态机
└── ui/                         # 主题、通用组件、外壳、启动 / 登录 / 面板 / 浮层

macos/  windows/  linux/        # 各平台宿主工程
assets/                         # 应用图标、托盘图标与内置字体
test/                           # 单元测试与界面布局回归测试
```

---

## 数据与配置

本地数据统一保存在用户目录下的 `.devops-client/` 中（与旧版位置一致，可原地升级）；可通过环境变量 `DEVOPS_CLIENT_DIR` 指定其他目录，便于测试或便携使用。

- 本机敏感信息加密保存，不以明文写入磁盘
- 退出登录会清除会话凭据，保留已保存的账号信息以便回填
- 修改密码后会退回登录页并清除旧凭据
- 面板「导出」会打包界面事件日志与本地错误日志
- 文档、日志与提交中不应出现真实账号、密码、密钥或服务器地址

---

## 平台说明

- **macOS**：隐藏系统标题栏，保留关闭/最小化按钮并隐藏缩放按钮；窗口固定 360px 宽，高度随页面切换（启动 320 / 登录 408 / 面板 600）；关闭窗口隐藏到托盘，Dock 图标点击重新显示窗口；托盘为模板图标，跟随系统明暗着色。
- **Windows / Linux**：共用同一套 Flutter UI 与托盘逻辑；Windows 圆角 8px、Linux 圆角 12px。由 CI 构建对应产物，目前尚未做本机实机验证。

---

## 自动更新

更新元数据来自 GitHub Releases 的 `latest.json`：

```json
{
  "version": "0.2.0",
  "notes": "",
  "platforms": {
    "darwin-aarch64": { "url": "...", "sha256": "..." },
    "windows-x86_64": { "url": "...", "sha256": "..." },
    "linux-x86_64": { "url": "...", "sha256": "..." }
  }
}
```

1. 启动时检查新版本并提示，不自动下载
2. 设置页「应用更新」→ 确认后下载并校验 SHA-256，随后交给系统打开下载包：
   - macOS：`open` 挂载 `.dmg`，由用户将 `DevOps Client.app` 拖入 `/Applications`
   - Linux：`xdg-open` 打开 `.tar.gz`，解压后覆盖原目录
   - Windows：当前产物为 `.zip`，尚未接入安装器，自动覆盖安装暂不支持，需手动解压替换

> CI 同时产出 macOS Apple Silicon（`darwin-aarch64`）与 Intel（`darwin-x86_64`）两份 dmg，客户端按运行时的 `Abi` 选择对应的 `latest.json` 平台键。

---

## 国际化

| 语言 | 代码 |
|------|------|
| English | `en` |
| 中文 | `zh` |

文案集中在 `lib/core/i18n.dart` 的 `_en` / `_zh` 两张表，新增 key 时两边保持一致。语言默认从系统 locale 检测，回退中文；可在设置页切换并保存。

---

## 测试与 CI

```bash
just ci   # flutter analyze + dart format 检查 + flutter test
```

CI（`.github/workflows/build.yml`）在 PR、`v*` 标签和手动触发时运行：

- `check`（ubuntu-latest）：格式检查、`flutter analyze`、`flutter test`；tag 构建时校验 tag 与 `pubspec.yaml` 的版本一致
- `build`：四平台矩阵构建并上传产物
  - macOS Apple Silicon（`macos-latest`，arm64）：`devops-client-darwin-aarch64.dmg`
  - macOS Intel（`macos-15-intel`，x86_64）：`devops-client-darwin-x86_64.dmg`
  - Linux（`ubuntu-latest`，x64）：`devops-client-linux-x86_64.tar.gz`
  - Windows（`windows-latest`，x64）：`devops-client-windows-x86_64.zip`
- `release`（仅 `v*` 标签）：下载全部产物，生成含 SHA-256 与下载地址的 `latest.json`，创建 GitHub Release 并上传全部文件

### 发布新版本

1. 同步更新版本号：`pubspec.yaml` 的 `version`，以及 `lib/core/machine.dart` 的 `_clientVersion`、`lib/core/identity_service.dart` 的 `buildVersion`
2. 本地验证：`just ci`（macOS 可再执行 `just build`）
3. 提交并推送，然后打标签触发打包与 Release：

```bash
git tag v0.2.0
git push origin main v0.2.0
```

---

## 常见问题

### macOS 更新图标后仍显示旧图标

```bash
rm -rf /private/var/folders/*/*/*/com.apple.dock.iconcache
rm -rf /private/var/folders/*/*/*/com.apple.iconservices.store
killall Dock
killall Finder
```

### macOS 提示应用“已损坏”

```bash
xattr -cr "/Applications/DevOps Client.app"
```

### macOS 默认 `flutter build macos` 报 Swift Package 解析错误

使用 `just build` / `just debug`（已导出 `FLUTTER_SWIFT_PACKAGE_MANAGER=false`），或手动设置该环境变量。

### macOS Release 报 `does not contain architectures "arm64 x86_64"`

Flutter 3.44 的 `release_unpack_macos` 用多个架构参数调用 `lipo -verify_arch`，新版 Xcode 的 lipo 不接受多参数。`macos/Runner/Configs/Release.xcconfig` 已设 `ARCHS = $(NATIVE_ARCH_ACTUAL)`，Release/Profile 只构建当前机器架构（Apple Silicon 机器产出 arm64，Intel 机器产出 x86_64）。

### 应用启动后行为异常

查看本地数据目录中的错误日志；面板的「导出」按钮会一并附带。

---

## License

MIT，见 [LICENSE](LICENSE)。
