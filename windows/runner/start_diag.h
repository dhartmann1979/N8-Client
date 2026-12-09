#ifndef RUNNER_START_DIAG_H_
#define RUNNER_START_DIAG_H_

#include <windows.h>

#include <string>

// 1.54.0: Startdiagnose für Windows.
//
// Schreibt bei jedem Start ein kurzes Protokoll nach
//   %APPDATA%\Die N8schicht\N8 Client\start.log
// (derselbe Ordner wie crash.log der App): Windows-Version, Prozessor, Programmordner, welche C++-Laufzeit
// (msvcp140/vcruntime140) wirklich geladen wurde, Intelligente App-Steuerung, Download-Sperre und jeder Startschritt.
// Stürzt das Programm ab oder kommt kein erstes Bild, erscheint ein Fenster mit dem Grund statt stiller Beendigung.
namespace start_diag {

// Protokoll anlegen (überschreibt das vorige als start.log.vorher) und Absturzfänger setzen.
void Init();

// Einen Startschritt protokollieren (UTF-16).
void Step(const std::wstring& text);

// Fehler protokollieren und als Fenster anzeigen.
void Fail(const std::wstring& text);

// Pfad des Protokolls (leer, wenn es nicht angelegt werden konnte).
std::wstring LogPath();

// Startet die Wache: Kommt nach |ms| Millisekunden kein erstes Bild, wird das Fenster trotzdem gezeigt und ein
// Hinweis protokolliert. FirstFrame() hebt die Wache auf.
void ArmFirstFrameWatch(HWND window, UINT ms);
void FirstFrame();

}  // namespace start_diag

#endif  // RUNNER_START_DIAG_H_
