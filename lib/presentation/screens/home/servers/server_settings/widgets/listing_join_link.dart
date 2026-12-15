import 'package:material_ui/material_ui.dart';

import '../../../../../theme/app_text.dart';
import '../../../../../theme/theme_context.dart';
import '../listing_draft.dart';

/// The listing's current join link, or a note that Save will replace it.
class ListingJoinLink extends StatelessWidget {
  final ListingDraft draft;
  const ListingJoinLink({super.key, required this.draft});

  @override
  Widget build(BuildContext context) {
    final themeState = context.theme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'JOIN LINK',
          style: AppText.sectionLabel.copyWith(color: themeState.textTertiary),
        ),
        const SizedBox(height: 7),
        Text(
          draft.resetLink
              ? 'A new link is created when you save.'
              : draft.listing!.inviteLink,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppText.meta.copyWith(
            color: draft.resetLink
                ? themeState.textTertiary
                : themeState.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'An ordinary unlimited invite on this server, carrying no '
          'permissions. Resetting it locks out anyone holding the old one; '
          'revoking it under Invite people quietly kills the listing.',
          style: AppText.secondary.copyWith(color: themeState.textTertiary),
        ),
      ],
    );
  }
}
