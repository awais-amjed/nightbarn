import 'package:material_ui/material_ui.dart';

import '../../../../common/list_loading_footer.dart';
import '../../../../common/load_more_retry.dart';
import '../soundboard_browser.dart';
import '../soundboard_listing.dart';

/// The end of a list of clips with more to come: it asks for them as it comes
/// into view, or offers to try again when they did not come.
class SoundboardListEnd extends StatelessWidget {
  final SoundboardListing listing;
  final SoundboardBrowserState browser;

  const SoundboardListEnd({
    super.key,
    required this.listing,
    required this.browser,
  });

  @override
  Widget build(BuildContext context) => listing.moreFailed
      ? LoadMoreRetry(onRetry: () => browser.loadMore(listing, retry: true))
      : ListLoadingFooter(onShown: () => browser.loadMore(listing));
}
