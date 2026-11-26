#include "my_application.h"

int main(int argc, char** argv) {
  // Programmname = App-ID: so ordnen GNOME und KDE das Fenster (X11 WM_CLASS, Wayland app_id) der Desktop-Datei
  // de.dien8schicht.n8_client.desktop zu und zeigen das richtige Icon in Dock, Taskleiste und Alt+Tab.
  g_set_prgname(APPLICATION_ID);
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
