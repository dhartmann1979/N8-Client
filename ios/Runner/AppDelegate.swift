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
        let address = (call.arguments as? [String: Any])?["address"] as? String ?? ""
        result(self.setBluetoothRoute(on, media: media, address: address))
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
      case "hwInfo": result(self.hwInfo())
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
    // Verbundene Bluetooth-Geräte: aktuelle Route plus alle verfügbaren Bluetooth-Mikrofone (Freisprechen/LE) –
    // je Gerät (Name) einmal, mit Profilen und ob Ton bzw. Mikrofon gerade darüber laufen.
    let isVoicePort: (AVAudioSession.Port) -> Bool = { $0 == .bluetoothHFP || $0 == .bluetoothLE }
    let voicePorts = (s.availableInputs ?? []).filter { isVoicePort($0.portType) }
    var devs: [String: [String: Any]] = [:]
    var order: [String] = []
    func add(_ d: AVAudioSessionPortDescription, profile: String, media: Bool, voice: Bool) {
      var e = devs[d.portName] ?? ["name": d.portName, "address": d.uid, "battery": -1, "profiles": [String](), "media": false, "voice": false]
      if devs[d.portName] == nil { order.append(d.portName) }
      var pr = e["profiles"] as? [String] ?? []
      if !pr.contains(profile) { pr.append(profile) }
      e["profiles"] = pr
      if media { e["media"] = true }
      if voice { e["voice"] = true; e["address"] = d.uid }
      if isVoicePort(d.portType) { e["address"] = d.uid }
      devs[d.portName] = e
    }
    for d in voicePorts { add(d, profile: d.portType == .bluetoothLE ? "le" : "hfp", media: false, voice: false) }
    for d in s.currentRoute.outputs where portType(d.portType).1 {
      add(d, profile: d.portType == .bluetoothA2DP ? "a2dp" : (d.portType == .bluetoothLE ? "le" : "hfp"), media: true, voice: false)
    }
    for d in s.currentRoute.inputs where portType(d.portType).1 { add(d, profile: d.portType == .bluetoothLE ? "le" : "hfp", media: false, voice: true) }
    let btDev = order.compactMap { devs[$0] }
    let voice: [[String: Any]] = voicePorts.map { ["name": $0.portName, "address": $0.uid, "type": portType($0.portType).0] }
    let cur = s.currentRoute.inputs.first { isVoicePort($0.portType) }
    let commBt = cur != nil
    return ["outputs": outs, "inputs": ins, "bt": btDev, "voice": voice, "commAddress": cur?.uid ?? "",
            "communication": s.currentRoute.inputs.first?.portName as Any, "commBt": commBt, "mode": 0]
  }

  /// Bluetooth-Route: Headset-Modus = Sprachmodus mit Freisprechprofil (Ton und Mikrofon über das Headset);
  /// sonst nur A2DP erlauben – Ton in voller Qualität über das Headset, Mikrofon am Gerät.
  private func setBluetoothRoute(_ on: Bool, media: Bool, address: String = "") -> Bool {
    let s = AVAudioSession.sharedInstance()
    do {
      if on {
        try s.setCategory(.playAndRecord, mode: .voiceChat, options: [.allowBluetooth, .defaultToSpeaker, .mixWithOthers])
        try s.setActive(true)
        // gewähltes Headset (uid), sonst das erste Bluetooth-Mikrofon – der Ton folgt dem Mikrofon auf dasselbe Gerät
        let ports = s.availableInputs?.filter { $0.portType == .bluetoothHFP || $0.portType == .bluetoothLE } ?? []
        guard let hfp = ports.first(where: { !address.isEmpty && $0.uid == address }) ?? ports.first else { return false }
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

  /// Hardware-Angaben für „Update & Version“: Gerätekennung (z. B. iPhone15,2), iOS-Version, Arbeitsspeicher, Kerne.
  private func hwInfo() -> [String: Any] {
    var u = utsname()
    uname(&u)
    let machine = withUnsafePointer(to: &u.machine) {
      $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
    }
    let d = UIDevice.current
    return [
      "model": machine,
      "name": d.model,
      "system": "\(d.systemName) \(d.systemVersion)",
      "ramTotal": ProcessInfo.processInfo.physicalMemory,
      "cores": ProcessInfo.processInfo.activeProcessorCount,
      "thermal": ProcessInfo.processInfo.thermalState.rawValue,
      "lowPower": ProcessInfo.processInfo.isLowPowerModeEnabled,
    ]
  }
}
