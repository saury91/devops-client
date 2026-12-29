# devops-client build commands (Flutter desktop)

set positional-arguments := true
set shell := ["bash", "-euo", "pipefail", "-c"]

# 本机 sandbox-exec 不可用，SPM 解析会失败；工程已转为 CocoaPods-only，始终关闭 SPM
export FLUTTER_SWIFT_PACKAGE_MANAGER := "false"

# Install dependencies
install:
    flutter pub get

# Run on macOS in debug mode (hot reload)
dev:
    flutter run -d macos

# Build a debug app for macOS — quick launch for testing
debug:
    flutter build macos --debug

# Build a release app for macOS
build:
    flutter build macos --release

# Static analysis + lints
check:
    flutter analyze

# Formatter verification (does not rewrite files)
fmt:
    dart format --output=none --set-exit-if-changed lib test

# Run Dart tests
test:
    flutter test

# Everything CI will check, in CI order
ci: check fmt test

# Clean build artifacts
clean:
    rm -rf build .dart_tool macos/Pods macos/Flutter/ephemeral \
        windows/flutter/ephemeral linux/flutter/ephemeral

# Full build flow: check, test, then build
verify: check fmt test build

# Package a release dmg for the current Mac architecture into dist/
package: build
    #!/usr/bin/env bash
    set -euo pipefail
    arch="$(uname -m)"
    case "$arch" in
    arm64) key="darwin-aarch64" ;;
    x86_64) key="darwin-x86_64" ;;
    *) echo "unsupported macOS architecture: $arch" >&2; exit 1 ;;
    esac
    mkdir -p dist
    rm -rf dist/dmg-root
    mkdir -p dist/dmg-root
    cp -R "build/macos/Build/Products/Release/DevOps Client.app" dist/dmg-root/
    ln -s /Applications dist/dmg-root/Applications
    hdiutil create -volname "DevOps Client" \
        -srcfolder dist/dmg-root \
        -ov -format UDZO "dist/devops-client-$key.dmg"
    rm -rf dist/dmg-root
    echo "dist/devops-client-$key.dmg"

# Open the built macOS app
run:
    open "build/macos/Build/Products/Release/DevOps Client.app"
