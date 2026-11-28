import AVFoundation
import CoreBluetooth
import Flutter
import UIKit

// N8 Client – iOS-Anbindung: Audio-Sitzung für Funkbetrieb im Hintergrund (Hintergrundmodus „audio“),
// Bluetooth-Headsets (Freisprechprofil für das Mikrofon, A2DP für den Ton) und Anzeige der Audio-Route.
@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, FlutterStreamHandler {
  private var sink: FlutterEventSink?
  /// hält den CBCentralManager, der die Bluetooth-Freigabe anfragt
  private var btManager: CBCentralManager?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    configureSession()
    NotificationCenter.default.addObserver(
      self, selector: #selector(routeChanged), name: AVAudioSession.routeChangeNotification, object: nil)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let reg = engineBridge.pluginRegistry.registrar(forPlugin: "N8System") else { return }
    let ch = FlutterMethodChannel(name: "de.dien8schicht.n8/system", binaryMessenger: reg.messenger())
    ch.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      switch call.method {
      case "audioRoute": result(self.audioRoute())
      case "configureSession": self.configureSession(); result(true)
      case "setBluetoothRoute":
        let on = (call.arguments as? [String: Any])?["on"] as? Bool ?? false
        let media = (call.arguments as? [String: Any])?["media"] as? Bool ?? false
        result(self.setBluetoothRoute(on, media: media))
        self.routeChanged()
      // Freigaben direkt über iOS – permission_handler meldet ohne Podfile-Schalter immer „abgelehnt“
      case "micStatus": result(self.micStatus())
      case "requestMic":
        if #available(iOS 17.0, *) {
          AVAudioApplication.requestRecordPermission { ok in DispatchQueue.main.async { result(ok) } }
        } else {
          AVAudioSession.sharedInstance().requestRecordPermission { ok in DispatchQueue.main.async { result(ok) } }
        }
      case "btStatus": result(self.btStatus())
      case "requestBt":
        if self.btManager == nil { self.btManager = CBCentralManager(delegate: nil, queue: nil) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { result(self.btStatus()) }
      case "openPrivacy", "openSettings":
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        result(true)
      case "backgroundModes":
        result(Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String] ?? [])
      case "moveToBack", "setPttActions", "btLink": result(false)
      default: result(FlutterMethodNotImplemented)
      }
    }
    FlutterEventChannel(name: "de.dien8schicht.n8/events", binaryMessenger: reg.messenger()).setStreamHandler(self)
  }

  func micStatus() -> String {
    if #available(iOS 17.0, *) {
      switch AVAudioApplication.shared.recordPermission {
      case .granted: return "granted"
      case .denied: return "denied"
      case .undetermined: return "notDetermined"
      @unknown default: return "unknown"
      }
    }
    switch AVAudioSession.sharedInstance().recordPermission {
    case .granted: return "granted"
    case .denied: return "denied"
    case .undetermined: return "notDetermined"
    @unknown default: return "unknown"
    }
  }

  func btStatus() -> String {
    switch CBManager.authorization {
    case .allowedAlways: return "granted"
    case .denied: return "denied"
    case .restricted: return "restricted"
    case .notDetermined: return "notDetermined"
    @unknown default: return "unknown"
    }
  }

  /// Wiedergabe und Aufnahme gleichzeitig, Bluetooth erlaubt, Lautsprecher statt Hörmuschel, läuft im Hintergrund weiter.
  func configureSession() {
    let s = AVAudioSession.sharedInstance()
    do {
      try s.setCategory(.playAndRecord, mode: .default,
                        options: [.allowBluetooth, .allowBluetoothA2DP, .defaultToSpeaker, .mixWithOthers])
      try s.setActive(true)
    } catch {
      NSLog("N8 Client: Audio-Sitzung: \(error)")
    }
  }

  private func portType(_ t: AVAudioSession.Port) -> (String, Bool) {
    switch t {
    case .bluetoothHFP: return ("Bluetooth (Headset)", true)
    case .bluetoothA2DP: return ("Bluetooth (A2DP)", true)
    case .bluetoothLE: return ("Bluetooth LE", true)
    case .builtInSpeaker: return ("Lautsprecher", false)
    case .builtInReceiver: return ("Hörmuschel", false)
    case .builtInMic: return ("Mikrofon (intern)", false)
    case .headphones: return ("Kopfhörer", false)
    case .headsetMic: return ("Kabel-Headset", false)
    case .usbAudio: return ("USB-Audio", false)
    case .carAudio: return ("CarPlay", true)
    default: return (t.rawValue, false)
    }
  }

  private func audioRoute() -> [String: Any] {
    let s = AVAudioSession.sharedInstance()
    func map(_ p: [AVAudioSessionPortDescription]) -> [[String: Any]] {
      p.enumerated().map { i, d in
        let (t, bt) = portType(d.portType)
        return ["id": i, "name": d.portName, "type": t, "bt": bt]
      }
    }
    let outs = map(s.currentRoute.outputs)
    let ins = map(s.currentRoute.inputs)
    let bt = (s.currentRoute.outputs + s.currentRoute.inputs).filter { portType($0.portType).1 }
    var seen = Set<String>()
    let btDev: [[String: Any]] = bt.compactMap { d in
      if seen.contains(d.portName) { return nil }
      seen.insert(d.portName)
      return ["name": d.portName, "address": d.uid, "battery": -1]
    }
    let commBt = s.currentRoute.inputs.contains { portType($0.portType).1 }
    return ["outputs": outs, "inputs": ins, "bt": btDev, "communication": s.currentRoute.inputs.first?.portName as Any,
            "commBt": commBt, "mode": 0]
  }

  /// Bluetooth-Route: Headset-Modus = Sprachmodus mit Freisprechprofil (Ton und Mikrofon über das Headset);
  /// sonst nur A2DP erlauben – Ton in voller Qualität über das Headset, Mikrofon am Gerät.
  private func setBluetoothRoute(_ on: Bool, media: Bool) -> Bool {
    let s = AVAudioSession.sharedInstance()
    do {
      if on {
        try s.setCategory(.playAndRecord, mode: .voiceChat, options: [.allowBluetooth, .defaultToSpeaker, .mixWithOthers])
        try s.setActive(true)
        guard let hfp = s.availableInputs?.first(where: { $0.portType == .bluetoothHFP || $0.portType == .bluetoothLE }) else { return false }
        try s.setPreferredInput(hfp)
      } else if media {
        try s.setCategory(.playAndRecord, mode: .default, options: [.allowBluetoothA2DP, .defaultToSpeaker, .mixWithOthers])
        try s.setPreferredInput(nil)
        try s.setActive(true)
      } else {
        try s.setPreferredInput(nil)
        configureSession()
      }
      return true
    } catch {
      NSLog("N8 Client: Bluetooth-Route: \(error)")
      return false
    }
  }

  @objc private func routeChanged() {
    DispatchQueue.main.async { self.sink?(["type": "audio"]) }
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }
}
