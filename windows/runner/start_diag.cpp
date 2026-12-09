#include "start_diag.h"

#include <shlobj.h>
#include <windows.h>

#include <cwchar>
#include <iterator>
#include <string>

// 1.54.0: Startdiagnose – siehe start_diag.h. Bewusst nur Win32 und wenige Standardklassen, damit das Protokoll
// auch dann entsteht, wenn eine fremde oder zu alte C++-Laufzeit geladen wurde.

namespace start_diag {
namespace {

std::wstring g_log;          // Pfad von start.log
HWND g_window = nullptr;     // Hauptfenster für die Erstbild-Wache
bool g_first_frame = false;  // erstes Bild gezeichnet?
constexpr UINT_PTR kWatchTimer = 0x4E38;  // "N8"

std::string Utf8(const std::wstring& s) {
  if (s.empty()) return std::string();
  int n = ::WideCharToMultiByte(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), nullptr, 0, nullptr, nullptr);
  std::string out(n > 0 ? n : 0, '\0');
  if (n > 0) {
    ::WideCharToMultiByte(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), out.data(), n, nullptr, nullptr);
  }
  return out;
}

void Append(const std::wstring& line) {
  if (g_log.empty()) return;
  HANDLE f = ::CreateFileW(g_log.c_str(), FILE_APPEND_DATA, FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr,
                           OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (f == INVALID_HANDLE_VALUE) return;
  SYSTEMTIME t;
  ::GetLocalTime(&t);
  wchar_t stamp[32];
  swprintf_s(stamp, L"%02u:%02u:%02u.%03u ", static_cast<unsigned>(t.wHour), static_cast<unsigned>(t.wMinute),
             static_cast<unsigned>(t.wSecond), static_cast<unsigned>(t.wMilliseconds));
  std::string data = Utf8(std::wstring(stamp) + line + L"\r\n");
  DWORD written = 0;
  ::WriteFile(f, data.data(), static_cast<DWORD>(data.size()), &written, nullptr);
  ::CloseHandle(f);
}

std::wstring ExeDir() {
  wchar_t buf[MAX_PATH * 4];
  DWORD n = ::GetModuleFileNameW(nullptr, buf, static_cast<DWORD>(std::size(buf)));
  std::wstring p(buf, n);
  size_t cut = p.find_last_of(L"\\/");
  return cut == std::wstring::npos ? p : p.substr(0, cut);
}

bool Exists(const std::wstring& path) {
  return ::GetFileAttributesW(path.c_str()) != INVALID_FILE_ATTRIBUTES;
}

std::wstring RegString(HKEY root, const wchar_t* key, const wchar_t* name) {
  wchar_t buf[256];
  DWORD size = sizeof(buf);
  if (::RegGetValueW(root, key, name, RRF_RT_REG_SZ, nullptr, buf, &size) != ERROR_SUCCESS) return L"";
  return buf;
}

bool RegDword(HKEY root, const wchar_t* key, const wchar_t* name, DWORD* out) {
  DWORD size = sizeof(DWORD);
  return ::RegGetValueW(root, key, name, RRF_RT_REG_DWORD, nullptr, out, &size) == ERROR_SUCCESS;
}

std::wstring FileVersion(const std::wstring& path) {
  DWORD dummy = 0;
  DWORD size = ::GetFileVersionInfoSizeW(path.c_str(), &dummy);
  if (size == 0) return L"?";
  std::wstring buf(size / sizeof(wchar_t) + 1, L'\0');
  if (!::GetFileVersionInfoW(path.c_str(), 0, size, buf.data())) return L"?";
  VS_FIXEDFILEINFO* info = nullptr;
  UINT len = 0;
  if (!::VerQueryValueW(buf.data(), L"\\", reinterpret_cast<void**>(&info), &len) || !info) return L"?";
  wchar_t v[64];
  swprintf_s(v, L"%u.%u.%u.%u", static_cast<unsigned>(HIWORD(info->dwFileVersionMS)),
             static_cast<unsigned>(LOWORD(info->dwFileVersionMS)), static_cast<unsigned>(HIWORD(info->dwFileVersionLS)),
             static_cast<unsigned>(LOWORD(info->dwFileVersionLS)));
  return v;
}

// Welche Datei wurde für |dll| tatsächlich geladen (Programmordner oder System32) und in welcher Version?
std::wstring LoadedModule(const wchar_t* dll) {
  HMODULE m = ::GetModuleHandleW(dll);
  if (!m) return std::wstring(dll) + L": nicht geladen";
  wchar_t buf[MAX_PATH * 4];
  DWORD n = ::GetModuleFileNameW(m, buf, static_cast<DWORD>(std::size(buf)));
  std::wstring path(buf, n);
  return std::wstring(dll) + L": " + path + L" (" + FileVersion(path) + L")";
}

std::wstring MachineName(USHORT m) {
  switch (m) {
    case IMAGE_FILE_MACHINE_AMD64: return L"x64";
    case IMAGE_FILE_MACHINE_ARM64: return L"ARM64";
    case IMAGE_FILE_MACHINE_I386: return L"x86";
    default: {
      wchar_t b[16];
      swprintf_s(b, L"0x%04X", static_cast<unsigned>(m));
      return b;
    }
  }
}

void LogSystem() {
  // Windows-Version (RtlGetVersion lügt nicht wie GetVersionEx)
  using RtlGetVersionFn = LONG(WINAPI*)(OSVERSIONINFOW*);
  OSVERSIONINFOW os = {sizeof(os)};
  if (auto fn = reinterpret_cast<RtlGetVersionFn>(
          ::GetProcAddress(::GetModuleHandleW(L"ntdll.dll"), "RtlGetVersion"))) {
    fn(&os);
  }
  const wchar_t* cv = L"SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion";
  DWORD ubr = 0;
  RegDword(HKEY_LOCAL_MACHINE, cv, L"UBR", &ubr);
  wchar_t ver[64];
  swprintf_s(ver, L"%lu.%lu.%lu.%lu", os.dwMajorVersion, os.dwMinorVersion, os.dwBuildNumber, ubr);
  Append(L"Windows: " + RegString(HKEY_LOCAL_MACHINE, cv, L"ProductName") + L" " +
         RegString(HKEY_LOCAL_MACHINE, cv, L"DisplayVersion") + L" (" + ver + L")");

  // Prozessor des Rechners und Bauart des Programms (ARM64-Paket auf Intel/AMD startet nicht)
  std::wstring native = L"?";
  using IsWow64Process2Fn = BOOL(WINAPI*)(HANDLE, USHORT*, USHORT*);
  if (auto fn = reinterpret_cast<IsWow64Process2Fn>(
          ::GetProcAddress(::GetModuleHandleW(L"kernel32.dll"), "IsWow64Process2"))) {
    USHORT proc = 0, host = 0;
    if (fn(::GetCurrentProcess(), &proc, &host)) native = MachineName(host);
  }
#if defined(_M_ARM64)
  const wchar_t* built = L"ARM64";
#else
  const wchar_t* built = L"x64";
#endif
  Append(std::wstring(L"Prozessor: ") + native + L" · Programm gebaut für " + built +
         (native != L"?" && native != built ? L"  ⚠ falsches Paket (Emulation)" : L""));

  // Programmordner und wichtige Dateien
  const std::wstring dir = ExeDir();
  Append(L"Programmordner: " + dir);
  const wchar_t* files[] = {L"flutter_windows.dll", L"data\\app.so", L"data\\icudtl.dat",
                            L"data\\flutter_assets", L"msvcp140.dll", L"vcruntime140.dll", L"vcruntime140_1.dll"};
  std::wstring missing;
  for (const wchar_t* f : files) {
    if (!Exists(dir + L"\\" + f)) missing += std::wstring(missing.empty() ? L"" : L", ") + f;
  }
  Append(L"Dateien im Programmordner: " + (missing.empty() ? std::wstring(L"vollständig") : L"FEHLEN: " + missing));

  // Tatsächlich geladene C++-Laufzeit
  Append(L"C++-Laufzeit: " + LoadedModule(L"msvcp140.dll"));
  Append(L"C++-Laufzeit: " + LoadedModule(L"vcruntime140.dll"));
  Append(L"C++-Laufzeit: " + LoadedModule(L"vcruntime140_1.dll"));
  DWORD redist = 0;
  wchar_t rv[48] = L"nicht installiert";
  if (RegDword(HKEY_LOCAL_MACHINE, L"SOFTWARE\\Microsoft\\VisualStudio\\14.0\\VC\\Runtimes\\x64", L"Installed",
               &redist) && redist) {
    DWORD ma = 0, mi = 0, bld = 0;
    RegDword(HKEY_LOCAL_MACHINE, L"SOFTWARE\\Microsoft\\VisualStudio\\14.0\\VC\\Runtimes\\x64", L"Major", &ma);
    RegDword(HKEY_LOCAL_MACHINE, L"SOFTWARE\\Microsoft\\VisualStudio\\14.0\\VC\\Runtimes\\x64", L"Minor", &mi);
    RegDword(HKEY_LOCAL_MACHINE, L"SOFTWARE\\Microsoft\\VisualStudio\\14.0\\VC\\Runtimes\\x64", L"Bld", &bld);
    swprintf_s(rv, L"%lu.%lu.%lu", ma, mi, bld);
  }
  Append(std::wstring(L"VC++ Redistributable (x64) im System: ") + rv);

  // Intelligente App-Steuerung (Smart App Control) blockiert unsignierte Programme ohne Rückfrage
  DWORD sac = 0xFFFFFFFF;
  const wchar_t* sac_text = L"unbekannt";
  if (RegDword(HKEY_LOCAL_MACHINE, L"SYSTEM\\CurrentControlSet\\Control\\CI\\Policy",
               L"VerifiedAndReputablePolicyState", &sac)) {
    sac_text = sac == 0 ? L"aus" : sac == 1 ? L"EIN (blockiert unsignierte Programme)" : sac == 2 ? L"Auswertung" : L"?";
  }
  Append(std::wstring(L"Intelligente App-Steuerung: ") + sac_text);

  // Download-Sperre (Mark of the Web) an der Programmdatei
  wchar_t exe[MAX_PATH * 4];
  DWORD n = ::GetModuleFileNameW(nullptr, exe, static_cast<DWORD>(std::size(exe)));
  HANDLE zi = ::CreateFileW((std::wstring(exe, n) + L":Zone.Identifier").c_str(), GENERIC_READ, FILE_SHARE_READ,
                            nullptr, OPEN_EXISTING, 0, nullptr);
  if (zi != INVALID_HANDLE_VALUE) {
    ::CloseHandle(zi);
    Append(L"Download-Sperre (Zone.Identifier): vorhanden");
  } else {
    Append(L"Download-Sperre (Zone.Identifier): keine");
  }
}

std::wstring ModuleOf(void* address) {
  HMODULE m = nullptr;
  if (!::GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                            static_cast<LPCWSTR>(address), &m) || !m) {
    return L"unbekannt";
  }
  wchar_t buf[MAX_PATH * 4];
  DWORD n = ::GetModuleFileNameW(m, buf, static_cast<DWORD>(std::size(buf)));
  std::wstring path(buf, n);
  wchar_t off[32];
  swprintf_s(off, L"+0x%llX", static_cast<unsigned long long>(static_cast<BYTE*>(address) -
                                                               reinterpret_cast<BYTE*>(m)));
  return path + off + L" (" + FileVersion(path) + L")";
}

LONG WINAPI OnCrash(EXCEPTION_POINTERS* info) {
  static volatile LONG once = 0;
  if (::InterlockedExchange(&once, 1) != 0) return EXCEPTION_CONTINUE_SEARCH;
  wchar_t code[32];
  swprintf_s(code, L"0x%08lX", info->ExceptionRecord->ExceptionCode);
  std::wstring where = ModuleOf(info->ExceptionRecord->ExceptionAddress);
  Append(std::wstring(L"ABSTURZ: Ausnahme ") + code + L" in " + where);
  Append(L"C++-Laufzeit beim Absturz: " + LoadedModule(L"msvcp140.dll"));
  std::wstring msg = std::wstring(L"Der N8 Client ist beim Start abgestürzt.\n\nAusnahme ") + code + L" in\n" + where +
                     L"\n\nDas Startprotokoll liegt hier:\n" + g_log +
                     L"\n\nBitte diese Datei an die N8schicht schicken.";
  ::MessageBoxW(nullptr, msg.c_str(), L"N8 Client – Startfehler", MB_OK | MB_ICONERROR | MB_TOPMOST);
  return EXCEPTION_EXECUTE_HANDLER;
}

void CALLBACK OnWatch(HWND window, UINT, UINT_PTR id, DWORD) {
  ::KillTimer(window, id);
  if (g_first_frame) return;
  Append(L"WARNUNG: nach 20 s noch kein erstes Bild – Fenster wird trotzdem gezeigt (Grafik oder App-Start hängt)");
  ::ShowWindow(window, SW_SHOWNORMAL);
}

}  // namespace

void Init() {
  PWSTR roaming = nullptr;
  if (SUCCEEDED(::SHGetKnownFolderPath(FOLDERID_RoamingAppData, 0, nullptr, &roaming)) && roaming) {
    std::wstring dir = std::wstring(roaming) + L"\\Die N8schicht";
    ::CreateDirectoryW(dir.c_str(), nullptr);
    dir += L"\\N8 Client";
    ::CreateDirectoryW(dir.c_str(), nullptr);
    g_log = dir + L"\\start.log";
    ::MoveFileExW(g_log.c_str(), (g_log + L".vorher").c_str(), MOVEFILE_REPLACE_EXISTING);
  }
  if (roaming) ::CoTaskMemFree(roaming);
  ::SetUnhandledExceptionFilter(OnCrash);
#ifdef FLUTTER_VERSION
  Append(L"N8 Client " FLUTTER_VERSION L" startet");
#else
  Append(L"N8 Client startet");
#endif
  LogSystem();
}

void Step(const std::wstring& text) { Append(text); }

void Fail(const std::wstring& text) {
  Append(L"FEHLER: " + text);
  std::wstring msg = L"Der N8 Client konnte nicht starten.\n\n" + text + L"\n\nDas Startprotokoll liegt hier:\n" +
                     g_log + L"\n\nBitte diese Datei an die N8schicht schicken.";
  ::MessageBoxW(nullptr, msg.c_str(), L"N8 Client – Startfehler", MB_OK | MB_ICONERROR | MB_TOPMOST);
}

std::wstring LogPath() { return g_log; }

void ArmFirstFrameWatch(HWND window, UINT ms) {
  g_window = window;
  if (window) ::SetTimer(window, kWatchTimer, ms, OnWatch);
}

void FirstFrame() {
  if (g_first_frame) return;
  g_first_frame = true;
  Append(L"Erstes Bild gezeichnet – Fenster sichtbar");
  if (g_window) ::KillTimer(g_window, kWatchTimer);
}

}  // namespace start_diag
