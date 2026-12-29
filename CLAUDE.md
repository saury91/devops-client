# CLAUDE.md

DevOps Client — Flutter Desktop 原生桌面设备认证代理。作为 Web 服务的配套客户端，提供设备身份注册、客户端心跳、安全打开 Web 工作台、系统托盘常驻和国际化（中/英）能力。

本仓库已从 Tauri v2 重写为 Flutter Desktop；旧 Tauri 实现文件（`src/`、`src-tauri/`、`package.json`、`pnpm-lock.yaml` 等）已移除，Flutter 工程是唯一实现。

---

## 技术栈

| 层 | 技术 |
|---|------|
| 壳 / UI | Flutter Desktop（Material，深色自绘主题） |
| 状态 | `ChangeNotifier`（`AppController`） |
| 窗口 / 托盘 | `window_manager`、`tray_manager` |
| HTTP 客户端 | `package:http` |
| 设备身份 | Ed25519（`cryptography`）+ SHA-256 |
| 本地加密 | 本地配置加解密（`crypto_service.dart`，兼容旧版格式） |
| i18n | 自研 map 表（`i18n.dart`） |
| 打包 | `flutter build macos/windows/linux`，CI 产出 dmg / zip / tar.gz |

---

## 项目结构

```
lib/
├── main.dart                   # 入口：窗口、托盘、退出拦截、页面切换
├── core/
│   ├── models.dart             # AppConfig 等数据模型
│   ├── paths.dart              # 本地数据目录解析（DEVOPS_CLIENT_DIR 可覆盖）
│   ├── crypto_service.dart     # 本地配置加解密（兼容旧版格式）
│   ├── config_service.dart     # 配置读写、错误日志滚动
│   ├── identity_service.dart   # 设备身份、指纹、密钥导入导出
│   ├── machine.dart            # 机器标识 / 系统 / 硬件信息
│   ├── api_client.dart         # 平台 HTTP 接口封装
│   ├── heartbeat_service.dart  # 心跳与状态处理
│   ├── updater_service.dart    # 更新检查、下载、校验、启动安装包
│   ├── i18n.dart               # zh/en 文案表
│   └── app_controller.dart     # 业务编排与界面状态
└── ui/
    ├── theme.dart / widgets.dart
    ├── shell.dart              # 外壳、浮层宿主、toast、入场动画
    ├── splash_view.dart / login_view.dart / panel_view.dart
    └── dialogs.dart            # 设置、修改密码、设备信息、诊断
macos/  windows/  linux/        # 平台宿主工程
test/core_test.dart             # 单元测试
test/ui_overlay_test.dart       # 浮层布局回归测试
```

---

## 命令

使用 [just](https://github.com/casey/just)（见 `justfile`）：

```bash
just install    # flutter pub get
just dev        # flutter run -d macos（热重载）
just debug      # flutter build macos --debug
just build      # flutter build macos --release
just package    # 构建并打包当前架构 dmg 到 dist/（仅本机架构，不能交叉编译）
just check      # flutter analyze
just fmt        # dart format --output=none --set-exit-if-changed lib test
just test       # flutter test
just ci         # check + fmt + test（与 CI 一致）
just verify     # check + fmt + test + build
just clean      # 清理 Flutter 构建产物
just run        # 打开构建好的 Release app
```

`justfile` 已导出 `FLUTTER_SWIFT_PACKAGE_MANAGER=false`：本机/CI 的 macOS 工程均为 CocoaPods-only，直接运行 `flutter build macos` 前也要设置该变量。

---

## 架构

### 模块职责

| 模块 | 职责 |
|------|------|
| `main.dart` | 窗口创建/尺寸/居中、托盘初始化、关闭隐藏到托盘、退出拦截、按页面切换视图 |
| `app_controller.dart` | 启动初始化、登录/自动登录、心跳回调、工作台打开、设置/改密/设备信息/诊断/更新状态 |
| `config_service.dart` | 读写加密配置、记录并滚动错误日志 |
| `identity_service.dart` | 读取/生成设备密钥文件，计算指纹，导入导出密钥 |
| `crypto_service.dart` | 与旧版客户端二进制兼容的本地配置加解密 |
| `heartbeat_service.dart` | 心跳循环、会话静默重建、连续失败回调 |
| `api_client.dart` | 服务端接口封装 |
| `updater_service.dart` | 读取 GitHub Releases `latest.json`，下载并校验 SHA-256 后启动安装包 |
| `i18n.dart` | 中英双语字符串与系统语言检测 |

### 启动流程

```
main()
  → windowManager 初始化 + 初始窗口 360×320
  → runApp
  → initState: 注册窗口/托盘监听
  → 首帧后: 初始化托盘 + controller.init()
  → init: 读取版本、本地配置、语言与设备指纹
  → 有可用会话则尝试自动登录，否则显示登录页
  → 3 秒兜底显示窗口，避免异常时窗口永不出现
```

### 心跳与离线策略

- 心跳按服务端返回状态处理：正常则维持在线；设备被撤销时提示并退出；会话失效时尝试静默重建；设备身份不匹配时停止心跳并提示重新登录；连续失败达到阈值后回到登录页
- 退出前通知服务端下线；崩溃或断网由心跳超时兜底
- 具体接口路径、字段与状态值以 `api_client.dart` / `heartbeat_service.dart` 为准，不在文档中展开

### 设备身份

设备身份与指纹算法需与旧版客户端保持一致，实现位于 `identity_service.dart`；持久化在本地数据目录中，不要修改算法或格式。

---

## 数据与配置

本地数据位于用户目录下的 `.devops-client/`（`DEVOPS_CLIENT_DIR` 可覆盖，用于测试隔离），包含设备密钥、加密配置与错误日志。

- 所有本机敏感信息加密保存，禁止明文落盘
- 必须与旧版实现保持兼容，老用户升级无需重新登录/审批
- 新增配置字段时保持兼容旧版本序列化格式
- 禁止在代码、文档、日志或提交中写入真实账号、密码、密钥、token、服务器地址、内网 IP 等隐私信息

---

## i18n

- 文案集中在 `lib/core/i18n.dart` 的 `_zh` / `_en` 表，新增 key 两边同步
- 设置页切换语言会写入本地配置，并立即更新界面与托盘菜单

---

## 平台与打包

- macOS 宿主：`PRODUCT_NAME = DevOps Client`、部署目标 12.0、App Sandbox 关闭（需读写本地数据目录）
- `macos/Runner/AppDelegate.swift`：
  - `applicationShouldTerminate` 首次拦截并通知 Dart 侧完成离线通知/清理后退出
  - `applicationShouldHandleReopen` 在无可见窗口时恢复显示窗口
- 窗口固定宽度 360，内容高度按页面 320（启动/自动登录）/ 408（登录）/ 600（面板）；macOS 隐藏系统标题栏，保留关闭/最小化按钮并隐藏缩放按钮
- 关闭窗口为隐藏到托盘，只有托盘菜单「退出」或面板退出才真正退出
- 图标资源：`assets/app-icon.png`、`assets/tray-template.png`（macOS 模板图，纯黑 + alpha）；平台工程中的图标已就位

### 关于 Swift Package Manager

macOS 工程为 CocoaPods-only（已移除 swiftpm 集成产物，`Podfile` 固定 macOS 12.0）。本机 `sandbox-exec` 不可用导致 Flutter 自动添加 SPM 集成失败，因此所有 `flutter build macos` 命令都必须带 `FLUTTER_SWIFT_PACKAGE_MANAGER=false`（justfile 已处理）。

另外 `Release.xcconfig` 设置了 `ARCHS = $(NATIVE_ARCH_ACTUAL)`：Flutter 3.44 的 `release_unpack_macos` 对多架构 fat framework 调用多参数 `lipo -verify_arch`，新版 Xcode lipo 不接受，Release/Profile 只能构建当前机器架构。

---

## 注意事项

- Public repo — 文档与代码中**禁止**包含公司、服务器、内网地址、测试账号、密码、密钥等任何内部/隐私信息
- 服务器地址由用户手动输入，仅保存在本地加密配置中
- 心跳必须在登录成功后启动，登出/连接丢失时务必停止
- 退出前通知服务端下线
- 修改 `AppConfig`、`crypto_service.dart` 或 `identity_service.dart` 后必须跑 `just test`，并确认旧本地数据仍可读取
- 发版时版本号需同步三处：`pubspec.yaml` 的 `version`、`lib/core/machine.dart` 的 `_clientVersion`、`lib/core/identity_service.dart` 的 `buildVersion`；CI 会校验 `v*` tag 与 `pubspec.yaml` 一致
- `.github/workflows/build.yml`：tag 触发三平台构建并生成 `latest.json` 创建 Release；产物为 dmg（darwin-aarch64 / darwin-x86_64）/ tar.gz（linux-x86_64）/ zip（windows-x86_64）
- 本机 `.claude/`、`.workbuddy/`、`logs/` 等包含个人环境信息的目录已被 `.gitignore` 忽略，禁止强制加入版本库
- 单实例锁尚未实现；Windows/Linux 尚未做本机实机验证
