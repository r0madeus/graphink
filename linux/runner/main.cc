#include "my_application.h"

int main(int argc, char** argv) {
  // GTK3's GtkFileChooserNative only delegates to the XDG desktop portal when
  // GTK_USE_PORTAL is enabled. Flatpak sets it in the manifest; set it here
  // too so local builds and AppImages use the modern desktop file picker
  // instead of the legacy GTK3 chooser. Respect an explicit user override.
  g_setenv("GTK_USE_PORTAL", "1", FALSE);
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
