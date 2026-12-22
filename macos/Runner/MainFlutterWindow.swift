import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    self.title = "Djoutik TV"
    self.appearance = NSAppearance(named: .darkAqua)
    self.titlebarAppearsTransparent = true
    self.titleVisibility = .hidden
    self.backgroundColor = .black
    self.contentMinSize = NSSize(width: 900, height: 640)
    self.collectionBehavior.insert(.fullScreenPrimary)
    self.setContentSize(NSSize(width: 1280, height: 800))
    self.center()
    self.setFrameAutosaveName("DjoutikMain")

    RegisterGeneratedPlugins(registry: flutterViewController)

    let channel = FlutterMethodChannel(
      name: "tv.djoutik/platform",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return result(false) }
      let full = self.styleMask.contains(.fullScreen)
      switch call.method {
      case "toggleFullScreen":
        self.toggleFullScreen(nil)
        result(!full)
      case "leaveFullScreen":
        if full { self.toggleFullScreen(nil) }
        result(full)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    super.awakeFromNib()
  }
}
