// Zurücksetzen auf Standardwerte: welche Einstellungen gehören zu welchem Block bzw. welcher Seite.
// Geräte-Zuordnungen (angelernte Tasten, gekoppelte Headsets), Konto, Passwort und Server-Profile bleiben bewusst erhalten.

/// Block (SettingsSection-ID) → Einstellungen, die „Zurücksetzen“ auf den Standard setzt.
const Map<String, List<String>> resetSections = {
  // Konto & Server
  'server': ['autoConnect', 'useBackup', 'roomCountsFromDashboard', 'n8Hello', 'n8Portal'],
  'sysman': ['sysmanHost', 'sysmanPort'],
  'aprs': [
    'aprsOn', 'aprsCall', 'aprsLocMode', 'aprsAutoLoc', 'aprsServer', 'aprsPort', 'aprsSsid', 'aprsPasscode', 'aprsSymbol', 'aprsComment', 'aprsRoom', 'aprsOnlyOnline', //
    'aprsAmbiguity', 'aprsMaxAccM', 'aprsSlowMin', 'aprsFastSec', 'aprsLowKmh', 'aprsHighKmh', 'aprsTurnDeg', 'aprsTurnSlope', 'aprsTurnSec',
  ],
  // Audio
  'output': ['rxVolume', 'grantBeep', 'rogerBeep'],
  'input': ['txGainDb', 'agc', 'noiseGate', 'noiseGateDb', 'micCompat'],
  'btaudio': ['btOnDemand', 'btHangMs'],
  // PTT & Tasten
  'pttmode': ['pttMode', 'txTimeoutSec'],
  'vox': ['vox', 'voxDb', 'voxAttackMs', 'voxHangMs'],
  'ble': ['blePttMode', 'hidePttWithBle'],
  'leds': ['bleLedOff', 'bleLedRx', 'bleLedTx'],
  'devled': ['ledMode', 'ledOnlyPoc', 'ledTx', 'ledRx', 'ledIdle', 'ledConnect', 'ledOffline', 'ledIntents', 'ledMap'],
  'busylight': ['busylight', 'blBright', 'blSound', 'blVolume', 'blTx', 'blRx', 'blIdle', 'blUnread', 'blConnect', 'blOffline', 'blSndPm', 'blSndChat', 'blSndRx', 'blSndLost', 'blSndOnline'],
  'keys': ['keyboardPtt', 'keyId', 'keyLabel', 'pocDown', 'pocUp', 'pocMode', 'hidePttOnPoc', 'pocPttBar', 'pocKeys', 'pttFront', 'pttWake', 'bootStart'],
  // Gateway
  'gwif': [
    'gwIf', 'gwPort', 'gwPttLine', 'gwPttInvert', 'gwCosLine', 'gwCosInvert', //
    'gwHid', 'gwHidName', 'gwGpio', 'gwGpioInvert', 'gwCmCos', 'gwCmCosInvert',
  ],
  'gwvox': ['gwVox', 'gwVoxDb', 'gwVoxAttackMs', 'gwVoxHangMs'],
  'gwtimes': ['gwSqlHangMs', 'gwTailMs', 'gwLockoutMs', 'gwRadioTimeoutSec'],
  // Darstellung
  'styles': ['preset', 'font', 'radioSkin', 'vizStyle'],
  'arrange': ['layouts', 'layoutGap'],
  'colors': ['preset', 'font'],
  'radiocontent': ['rcLeds', 'rcLast', 'rcBt', 'rcStats', 'rcLevel', 'radioStats'],
  'display': ['uiScale', 'reduceEffects', 'cpsTab', 'screenOn', 'chatNotify', 'infoLevel', 'miniView', 'miniLayout', 'fullscreen'],
};

/// Seiten ohne eigene Blöcke → Einstellungen.
const Map<String, List<String>> _resetPagesOnly = {
  'mode': ['opMode', 'gwFreq', 'gwMod', 'gwTone', 'gwToneVal'],
  'update': ['updateCheck', 'autoUpdate', 'updateWifiOnly', 'autoShortcut', 'resumeAfterUpdate'],
  'cache': ['cacheDays', 'cacheChat', 'fridLookup', 'fridAvatars'],
  'background': ['backgroundMode', 'preventSleep'],
  'auto': ['carAuto'], // 1.83.0: Android Auto
};

const Map<String, List<String>> _pageSections = {
  'account': ['server', 'sysman', 'aprs'],
  'audio': ['output', 'input', 'btaudio'],
  'ptt': ['pttmode', 'vox', 'ble', 'leds', 'devled', 'busylight', 'keys'],
  'gateway': ['gwif', 'gwvox', 'gwtimes'],
  'look': ['styles', 'arrange', 'colors', 'radiocontent', 'display'],
};

/// Alle Einstellungen einer Einstellungsseite (leer: Seite hat nichts zum Zurücksetzen).
List<String> resetPage(String page) => {
      ...?_resetPagesOnly[page],
      for (final s in _pageSections[page] ?? const <String>[]) ...?resetSections[s],
    }.toList();
