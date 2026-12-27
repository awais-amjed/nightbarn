import '../../../../logic/helper_methods.dart';
import '../../../../logic/services/forwarding/forward_service.dart';

/// Says what happened per destination, because they fail independently:
/// "[done] to #general", or what went wrong.
///
/// One failure is named; several are counted. A toast listing five server
/// names is one nobody reads, and the count is the part that decides whether
/// to try again.
void reportSends(
  List<ForwardResult> results, {
  required String done,
  required String verb,
}) {
  final failed = results.where((r) => !r.sent).toList();
  if (failed.isEmpty) {
    HelperMethods.showSuccess(
      message: results.length == 1
          ? '$done to ${results.first.target.label}'
          : '$done to ${results.length} conversations',
    );
    return;
  }
  HelperMethods.showError(
    error: failed.length == 1
        ? '${failed.first.target.label}: ${failed.first.error}'
        : 'Could not $verb to ${failed.length} of ${results.length}',
  );
}
