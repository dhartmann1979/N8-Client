import AVFoundation
import Cocoa
import CoreBluetooth
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  /// hält den CBCentralManager, der die Bluetooth-Freigabe anfragt
  private static var btManager: CBCentralManager?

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
      case "btStatus":
        result(Self.btStatus())
      case "requestBt":
        // Beim ersten Zugriff fragt macOS „… möchte Bluetooth verwenden“
        if Self.btManager == nil { Self.btManager = CBCentralManager(delegate: nil, queue: nil) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { result(Self.btStatus()) }
      case "bundleInfo":
        result(Self.bundleInfo())
      case "fixBundle":
        // Download-Sperre (Quarantäne) entfernen und Rechte im App-Paket korrigieren – ohne Administrator, wenn möglich
        let path = Bundle.main.bundlePath
        let p = Process()
        p.launchPath = "/bin/sh"
        p.arguments = ["-c", "xattr -dr com.apple.quarantine \"\(path)\" 2>/dev/null; chmod -R u+rwX,go+rX \"\(path)\" 2>/dev/null; chmod 755 \"\(path)\"/Contents/MacOS/* 2>/dev/null; true"]
        try? p.run()
        p.waitUntilExit()
        result(Self.bundleInfo())
      case "fixBundleAdmin":
        // Ordner nicht beschreibbar (z. B. /Programme als Standardbenutzer): mit Administratorrechten korrigieren
        let path = Bundle.main.bundlePath.replacingOccurrences(of: "'", with: "")
        let user = NSUserName()
        let cmd = "xattr -dr com.apple.quarantine '\(path)'; chown -R \(user) '\(path)'; chmod -R u+rwX,go+rX '\(path)'"
        let src = "do shell script \"\(cmd)\" with administrator privileges"
        var err: NSDictionary?
        NSAppleScript(source: src)?.executeAndReturnError(&err)
        result(err == nil)
      case "revealBundle":
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: Bundle.main.bundlePath)])
        result(true)
      case "openPrivacy":
        let kind = (call.arguments as? [String: Any])?["kind"] as? String ?? "mic"
        let pane = kind == "bt" ? "Privacy_Bluetooth" : (kind == "net" ? "Privacy_LocalNetwork" : "Privacy_Microphone")
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
          NSWorkspace.shared.open(url)
        }
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  static func btStatus() -> String {
    if #available(macOS 10.15, *) {
      switch CBManager.authorization {
      case .allowedAlways: return "granted"
      case .denied: return "denied"
      case .restricted: return "restricted"
      case .notDetermined: return "notDetermined"
      @unknown default: return "unknown"
      }
    }
    return "granted"
  }

  /// Wo läuft die App? Translokation (aus dem Download-Ordner gestartet), Quarantäne, Schreibrechte für Updates.
  static func bundleInfo() -> [String: Any] {
    let path = Bundle.main.bundlePath
    let parent = (path as NSString).deletingLastPathComponent
    let q = getxattr(path, "com.apple.quarantine", nil, 0, 0, 0) >= 0
    return [
      "path": path,
      "translocated": path.contains("/AppTranslocation/"),
      "quarantined": q,
      "writable": FileManager.default.isWritableFile(atPath: parent) && FileManager.default.isWritableFile(atPath: path),
      "inApplications": path.hasPrefix("/Applications/") || path.hasPrefix(NSHomeDirectory() + "/Applications/"),
    ]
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
