import 'package:go_router/go_router.dart';

import '../../routing/app_routes.dart';
import 'widgets/settings_tab.dart';

/// Whether Settings is the page in front, under any dialog over it.
bool get settingsOnTop {
  final context = AppRoutes.navigatorKey.currentContext;
  final router = context == null ? null : GoRouter.maybeOf(context);
  // The last match, not the address: a page pushed leaves the address as it
  // was, and Settings is always pushed.
  return router
          ?.routerDelegate
          .currentConfiguration
          .lastOrNull
          ?.matchedLocation ==
      AppRoutes.settings;
}

/// Opens Settings at [target], for whatever sends somebody to a page of it: a
/// popup's gear, a notice's button, a card saying where to sign in.
///
/// Over what is open rather than instead of it, so closing Settings comes back
/// to the dialog it was opened from. With Settings already in front it moves
/// there, and takes the dialogs over it along, so there is one to close.
///
/// Through the router's own context: a popup closes before it leads anywhere,
/// and a notice sits above the navigator.
void openSettings(SettingsTarget target) {
  final router = GoRouter.of(AppRoutes.context);
  if (settingsOnTop) {
    router.pushReplacement(AppRoutes.settings, extra: target);
  } else {
    router.push(AppRoutes.settings, extra: target);
  }
}
