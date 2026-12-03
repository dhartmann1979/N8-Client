// Prozessor-Architektur einer Programmdatei aus ihrem Dateikopf lesen (ELF unter Linux, PE unter Windows).
// Das Selbst-Update prüft damit, ob das geladene Paket auf diesem Rechner überhaupt laufen kann – bevor es die
// installierte Version ersetzt. Hintergrund: Bis 1.29 nahm das Selbst-Update das erste Linux- bzw. Windows-Paket im
// Release; seit es ARM64-Pakete gibt, war das auf x64-Rechnern das ARM64-Paket – der Client startete danach nicht mehr.

import 'dart:io';
import 'dart:typed_data';

/// Architektur aus den ersten Bytes einer Programmdatei: `x64`, `arm64`, `x86`, `arm` oder null (unbekannt/kein Programm).
String? binaryArchFromHeader(List<int> b) {
  final d = ByteData.sublistView(Uint8List.fromList(b));
  // ELF: 7F 'E' 'L' 'F', e_machine (16 Bit) an Stelle 18, Byte-Reihenfolge laut Byte 5 (1 = little endian)
  if (b.length >= 20 && b[0] == 0x7f && b[1] == 0x45 && b[2] == 0x4c && b[3] == 0x46) {
    final m = d.getUint16(18, b[5] == 2 ? Endian.big : Endian.little);
    return switch (m) { 0x3e => 'x64', 0xb7 => 'arm64', 0x03 => 'x86', 0x28 => 'arm', _ => null };
  }
  // PE: 'MZ', Verweis auf den PE-Kopf an Stelle 0x3C, dort 'PE\0\0' und die Maschinenkennung
  if (b.length >= 0x40 && b[0] == 0x4d && b[1] == 0x5a) {
    final pe = d.getUint32(0x3c, Endian.little);
    if (pe + 6 > b.length || b[pe] != 0x50 || b[pe + 1] != 0x45 || b[pe + 2] != 0 || b[pe + 3] != 0) return null;
    final m = d.getUint16(pe + 4, Endian.little);
    return switch (m) { 0x8664 => 'x64', 0xaa64 => 'arm64', 0x014c => 'x86', 0x01c4 => 'arm', _ => null };
  }
  return null;
}

/// Architektur einer Programmdatei auf der Platte (liest nur den Dateikopf).
Future<String?> binaryArch(String path) async {
  try {
    final f = await File(path).open();
    try {
      return binaryArchFromHeader(await f.read(4096));
    } finally {
      await f.close();
    }
  } catch (_) {
    return null;
  }
}

/// Läuft ein Programm der Architektur [bin] auf einem Rechner mit [host]? Windows auf ARM64 führt x64 in der
/// Emulation aus; sonst muss die Architektur genau passen.
bool archRunsOn(String? bin, String host, {bool windows = false}) {
  if (bin == null) return false;
  if (bin == host) return true;
  return windows && host == 'arm64' && (bin == 'x64' || bin == 'x86');
}
