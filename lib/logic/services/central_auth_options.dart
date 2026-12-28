import 'package:supabase_flutter/supabase_flutter.dart';

/// How the central account's session is kept. Null for the package's own
/// storage.
///
/// Never read from a link. Left on, the package takes any link the app is
/// opened with that carries an `access_token` for a finished sign-in, and any
/// web page can offer one: a click signed the person in to somebody else's
/// account, and their backups went there. Nothing here needs it: an address
/// is confirmed on the website, and a password reset takes a code.
FlutterAuthClientOptions centralAuthOptions({
  LocalStorage? localStorage,
  GotrueAsyncStorage? pkceAsyncStorage,
}) => FlutterAuthClientOptions(
  localStorage: localStorage,
  pkceAsyncStorage: pkceAsyncStorage,
  detectSessionInUri: false,
);
