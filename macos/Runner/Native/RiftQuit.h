#import <FlutterMacOS/FlutterMacOS.h>

NS_ASSUME_NONNULL_BEGIN

/// macOS quitting Nightbarn (Cmd+Q, the Dock's Quit, logging out, restarting or
/// shutting down) after Nightbarn's own work: the call left and the open chat
/// saved (TrayService in Dart).
///
/// Flutter's own answer to a quit is to cancel it, ask Dart, and quit again
/// once Dart agrees. A logout reads that cancel as Nightbarn refusing and stops
/// ("Nightbarn canceled log out"): a quit sent with osascript was answered
/// "User canceled" (-128), though Nightbarn went a moment later (Dec 5 2026).
/// So the app delegate answers Later instead (RiftShouldTerminate), asks Dart
/// on `rift/quit`, and lets the quit go on once Dart answers, or after a few
/// seconds if it does not. Nightbarn's own quit, its work done, asks on the
/// same channel (`quitNow`).
@interface RiftQuit : NSObject <FlutterPlugin>
@end

NS_ASSUME_NONNULL_END
