# Code signing policy / Signier-Richtlinie

Free code signing for Windows is provided by [SignPath.io](https://signpath.io), certificate by
[SignPath Foundation](https://signpath.org) – sobald das Projekt dort aufgenommen ist (siehe [docs/signieren.md](docs/signieren.md)).
Alternativ signiert die CI mit einem Certum-„Open Source Code Signing“-Zertifikat des Projektinhabers.

## Rollen

| Rolle | Person | Aufgabe |
|---|---|---|
| Inhaber, Freigabe (Approver) | [dhartmann1979](https://github.com/dhartmann1979) | gibt Releases frei, verwaltet Zertifikate und Secrets |
| Autoren (Committer) | Mitwirkende mit Schreibrechten am Repository | Änderungen am Quelltext |
| Prüfung (Reviewer) | Inhaber | prüft Änderungen fremder Mitwirkender vor dem Zusammenführen |

## Regeln

- Signiert werden ausschließlich Pakete, die **GitHub Actions aus diesem öffentlichen Repository** baut
  (`.github/workflows/build.yml`, Zweig `main` bzw. Tags `v*`). Pull Requests werden gebaut, aber nie signiert.
- Signiert werden nur eigene Programmdateien des N8 Client und die mitgelieferten Bibliotheken des Builds.
- Alle Personen mit Zugriff auf Repository und Signierdienst nutzen Zwei-Faktor-Anmeldung.
- Das Programm sammelt keine Daten und überträgt nur die für FreeRadioNetwork nötigen Daten an den vom Nutzer gewählten
  FRN-Server; Updates werden ausschließlich von den GitHub-Releases dieses Repositorys geladen.

## Privacy / Datenschutz

This program will not transfer any information to other networked systems unless specifically requested by the user or
the person installing or operating it (FRN server chosen by the user; update check against GitHub releases of this repository).
