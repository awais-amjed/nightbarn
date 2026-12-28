#ifndef RUNNER_SINGLE_INSTANCE_H_
#define RUNNER_SINGLE_INSTANCE_H_

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

// One running copy per profile, as on Windows (windows/runner/single_instance.h).
//
// Closing the window hides Nightbarn in the tray, and GNOME, which knows an app
// by its windows, then takes it for closed: opening Nightbarn from the app grid
// or a search starts a second copy. That copy cannot have the profile the first
// one holds (Hive locks hydrated_box.lock), so it stops before its window is
// shown, and nothing appears. So a second launch hands over to the running
// copy, which shows its window, and exits. A launch that opens an invite link
// (`rift://` or `nightbarn://`, the invite page's "Open in Nightbarn") hands
// the link over too.
//
// The running copy listens on a socket in the user's runtime directory, named
// for the profile Dart resolves (StorageNamespace): RIFT_PROFILE when set,
// then `--rift-profile=<name>`, otherwise `dev` for a debug build and none for
// release. Copies on different profiles still run side by side.
//
// The running copy answers each launch. Once Nightbarn is quitting (Dart says
// so on `rift/single_instance` as TrayService.quit begins, and the window's end
// says so too) it answers that it is, and the launch waits for it to exit and
// then starts: told it was handed over, a launch during a quit exited, and no
// Nightbarn was left.
namespace rift {

// True when this is the only copy on its profile. False when another copy is
// running: it has been asked to show itself, and this one should exit.
// |arguments| are the app's own, for `--rift-profile=` and `--minimized`.
bool AcquireSingleInstance(gchar** arguments);

// Shows |window| each time a later launch asks for it, and hears from Dart
// on |view|'s engine when Nightbarn starts to quit. Call it once the plugins
// are registered: the link this copy was started with goes to app_links here.
void ListenForLaunches(GtkWindow* window, FlView* view, gchar** arguments);

}  // namespace rift

#endif  // RUNNER_SINGLE_INSTANCE_H_
