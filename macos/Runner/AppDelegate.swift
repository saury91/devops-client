import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  private var appChannel: FlutterMethodChannel?
  private var quitting = false

  override func applicationDidFinishLaunching(_ notification: Notification) {
    if let controller = NSApplication.shared.windows
      .compactMap({ $0.contentViewController as? FlutterViewController })
      .first {
      appChannel = FlutterMethodChannel(
        name: "devops/app",
        binaryMessenger: controller.engine.binaryMessenger
      )
    }
    super.applicationDidFinishLaunching(notification)
  }

  override func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    if quitting {
      return .terminateNow
    }
    guard let channel = appChannel else {
      return .terminateNow
    }
    quitting = true
    channel.invokeMethod("quitRequested", arguments: nil) { _ in }
    // The Dart side calls shutdown() (notify device offline) and then exits.
    return .terminateCancel
  }

  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag {
      appChannel?.invokeMethod("reopenRequested", arguments: nil) { _ in }
    }
    return true
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
