// ⚖️ Impressum und Datenschutzerklärung der App (N8 Legal für Apps – gleiche Angaben wie in allen N8schicht-Systemen).
//
// Die App selbst kommt von Die N8schicht; die Angaben hier gelten für die App. Für jeden Server, mit dem sie sich verbindet,
// ist dessen Betreiber verantwortlich – N8-Systeme zeigen ihre eigenen Angaben unter https://<server>/impressum und /datenschutz.

const String legalName = 'Dennis Prohl';
const String legalEmail = 'info(at)auf-der-nachtschicht.de';

String legalImpressum(String app) => '''
# Impressum

## Angaben gemäß § 5 DDG
$legalName

## Kontakt
E-Mail: $legalEmail

## Verantwortlich für den Inhalt nach § 18 Abs. 2 MStV
$legalName

## Hinweis
$app ist ein privates, nicht-kommerzielles Projekt von Die N8schicht aus dem Bereich Funk und Amateurfunk. Für die Server, mit denen sich die App verbindet, ist der jeweilige Betreiber verantwortlich – N8-Systeme zeigen dessen Angaben unter **/impressum** und **/datenschutz**.

Eine Verbraucherstreitbeilegung vor einer Verbraucherschlichtungsstelle findet nicht statt (§ 36 VSBG).
''';

/// [extra]: weitere Abschnitte (Markdown) für die Besonderheiten der App, z. B. Avatare oder Updates.
String legalDatenschutz(String app, {List<String> extra = const []}) {
  final parts = <String>[
    '# Datenschutzerklärung',
    '## Verantwortlicher\n$legalName – E-Mail: $legalEmail',
    '## Grundsätze\n$app speichert Zugangsdaten, Einstellungen und Zwischenspeicher **nur auf deinem Gerät**. Es gibt **keine Werbung, kein Tracking und keine Analyse-Dienste**; Nutzungsdaten werden nicht an den Entwickler übertragen.',
    '## Verbindungen\nDie App verbindet sich nur mit den Servern, die du selbst einträgst. Dabei erhält der jeweilige Server deine IP-Adresse und die Angaben deiner Anmeldung (z. B. Rufzeichen, Name, Ort, Gerät) – für die Verarbeitung dort ist sein Betreiber verantwortlich. Im Funkbetrieb sind Rufzeichen und Sprechzeiten für andere Teilnehmer sichtbar.',
    ...extra,
    '## Berechtigungen\nMikrofon und Bluetooth werden nur für Sprechen, Hören und Sprechtasten genutzt. Sprache wird nicht aufgezeichnet oder gespeichert.',
    '## Deine Rechte\nDu hast das Recht auf Auskunft, Berichtigung, Löschung, Einschränkung, Datenübertragbarkeit und Widerspruch (Art. 15–21 DSGVO) sowie auf Beschwerde bei einer Datenschutz-Aufsichtsbehörde (Art. 77 DSGVO). Da die App keine Daten an den Entwickler sendet, kannst du die gespeicherten Daten jederzeit selbst löschen, indem du die App-Daten löschst oder die App entfernst.',
  ];
  return parts.join('\n\n');
}
