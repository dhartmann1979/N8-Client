import AVFoundation
import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    registerSystemChannel(flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }

  /// macOS-Anbindung: Mikrofon-Freigabe (TCC). permission_handler kann das auf macOS nicht – ohne diese Abfrage
  /// zeigt macOS den Freigabe-Dialog nie an und der Client bekommt kein Mikrofon.
  private func registerSystemChannel(_ messenger: FlutterBinaryMessenger) {
    let ch = FlutterMethodChannel(name: "de.dien8schicht.n8/system", binaryMessenger: messenger)
    ch.setMethodCallHandler { call, result in
      switch call.method {
      case "micStatus":
        result(Self.micStatus())
      case "requestMic":
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
          result(true)
        case .notDetermined:
          // zeigt den System-Dialog „… möchte auf das Mikrofon zugreifen“
          AVCaptureDevice.requestAccess(for: .audio) { ok in
            DispatchQueue.main.async { result(ok) }
          }
        default:
          result(false)
        }
      case "openPrivacy":
        let kind = (call.arguments as? [String: Any])?["kind"] as? String ?? "mic"
        let pane = kind == "bt" ? "Privacy_Bluetooth" : "Privacy_Microphone"
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
          NSWorkspace.shared.open(url)
        }
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  static func micStatus() -> String {
    switch AVCaptureDevice.authorizationStatus(for: .audio) {
    case .authorized: return "granted"
    case .denied: return "denied"
    case .restricted: return "restricted"
    case .notDetermined: return "notDetermined"
    @unknown default: return "unknown"
    }
  }
}
