// FRN-Registrierung beim System Manager: das Passwort kommt per E-Mail (wie frn-register von SvxLink
// bzw. „Passwort anfordern“ im N8 Crosslink).

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/settings.dart';

final _bcRe = RegExp(r'^(PC Only|Crosslink|[0-9]+\.[0-9]+(AM|FM|DIG)( (CTC[0-9.]+|DSC[0-9]+|CID[0-9]+|NONE))?)$');
final _mailRe = RegExp(r'^[^@\s<>]+@[^@\s<>]+\.[^@\s<>]+$');

/// Prüft die Angaben so wie das SvxLink-Skript frn-register.
List<String> validateRegistration(FrnAccount a) {
  final errs = <String>[];
  if (a.callsign.trim().isEmpty || a.opName.trim().isEmpty) {
    errs.add('Rufzeichen und Name müssen ausgefüllt sein (FRN: „Rufzeichen, Name“)');
  }
  if (!_mailRe.hasMatch(a.email.trim())) errs.add('E-Mail-Adresse ist ungültig');
  if (!_bcRe.hasMatch(a.band.trim())) {
    errs.add('Band/Kanal muss „PC Only“, „Crosslink“ oder z. B. „446.03125FM CTC131.8“ sein');
  }
  if (a.country.trim().isEmpty) errs.add('Land fehlt');
  if (!RegExp(r'^.+ - .+$').hasMatch(a.city.trim())) {
    errs.add('Ort muss die Form „Ort - Ortsteil“ haben (z. B. „Minden - JO42“)');
  }
  for (final v in [a.callsign, a.opName, a.email, a.band, a.description, a.country, a.city]) {
    if (v.contains('<') || v.contains('>')) {
      errs.add('Spitze Klammern < > sind in den Angaben nicht erlaubt');
      break;
    }
  }
  return errs;
}

class SysmanResult {
  final bool ok;
  final String title, message;
  const SysmanResult(this.ok, this.title, this.message);
}

Future<SysmanResult> requestPassword(FrnAccount a, {String host = 'sysman.freeradionetwork.eu', int port = 10025}) async {
  final errs = validateRegistration(a);
  if (errs.isNotEmpty) return SysmanResult(false, 'Eingaben prüfen', errs.join('\n'));
  final on = a.onField;
  final cmd = 'IG:<ON>$on</ON><EA>${a.email.trim()}</EA><BC>${a.band.trim()}</BC><DS>${a.description.trim()}</DS>'
      '<NN>${a.country.trim()}</NN><CT>${a.city.trim()}</CT>';
  Socket s;
  try {
    s = await Socket.connect(host, port, timeout: const Duration(seconds: 15));
  } catch (e) {
    return SysmanResult(false, 'Keine Verbindung', 'System Manager $host:$port nicht erreichbar ($e)');
  }
  try {
    s.add(latin1.encode(cmd.replaceAll(RegExp(r'[^\x00-\xff]'), '?')) + const [10]);
    await s.flush();
    final ans = await s
        .cast<List<int>>()
        .transform(const Latin1Decoder(allowInvalid: true))
        .transform(const LineSplitter())
        .first
        .timeout(const Duration(seconds: 30));
    final r = ans.trim();
    if (r == 'OK') {
      return SysmanResult(true, 'Passwort angefordert',
          'Die Registrierung für „$on“ wurde angenommen. Das Passwort wird an ${a.email.trim()} geschickt – bitte auch im '
              'Spam-Ordner nachsehen. Danach das Passwort hier eintragen und speichern.');
    }
    if (r == 'NU') {
      return SysmanResult(false, 'Bereits registriert',
          '„$on“ bzw. die E-Mail ist beim FRN schon vergeben. Das vorhandene Passwort verwenden (steht in der damaligen E-Mail) '
              'oder den FRN-Admin fragen.');
    }
    return SysmanResult(false, 'Abgelehnt', 'Der System Manager hat die Daten abgelehnt (Antwort: „${r.isEmpty ? 'leer' : r}“).');
  } on TimeoutException {
    return SysmanResult(false, 'Keine Antwort', 'Der System Manager $host:$port hat nicht geantwortet.');
  } catch (e) {
    return SysmanResult(false, 'Fehler', '$e');
  } finally {
    s.destroy();
  }
}
