import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    // Match the app's dark surface so resizing / first paint never flashes white.
    self.backgroundColor = NSColor(calibratedRed: 11.0 / 255.0,
                                   green: 17.0 / 255.0,
                                   blue: 32.0 / 255.0,
                                   alpha: 1.0)

    // The window is fixed-size; hide the disabled zoom button (public AppKit API).
    self.standardWindowButton(.zoomButton)?.isHidden = true

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }

  // window_manager's show()/focus() call makeKeyAndOrderFront after applying
  // the title bar style, which un-hides the zoom button. Re-hide it every time
  // the window is ordered front so only close/minimize remain (matches old UI).
  override func makeKeyAndOrderFront(_ sender: Any?) {
    super.makeKeyAndOrderFront(sender)
    self.standardWindowButton(.zoomButton)?.isHidden = true
  }
}
