import 'package:material_ui/material_ui.dart';

import '../../../../data/classes/link_preview.dart';
import '../../../../data/constants.dart';
import '../../../../logic/services/open_link.dart';
import '../../../theme/app_text.dart';
import '../../../theme/theme_context.dart';
import '../attachments/attachment_loader.dart';
import 'link_preview_thumbnail.dart';

/// The sender's preview of a link, under their message: site, title, a line
/// or two, and the thumbnail they captured. Tapping opens the link.
///
/// Draws only what arrived inside the message. The thumbnail is one of the
/// message's encrypted blobs, fetched through the same [AttachmentLoader]
/// as a photo; the page itself is never asked for anything.
class LinkPreviewCard extends StatelessWidget {
  final LinkPreview preview;
  final AttachmentLoader? loader;

  const LinkPreviewCard({super.key, required this.preview, this.loader});

  static const double maxWidth = 420;
  static const double thumbnailHeight = 160;

  Future<void> _open() async {
    await openExternalLink(preview.url);
  }

  @override
  Widget build(BuildContext context) {
    final themeState = context.theme;
    final image = preview.image;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: maxWidth),
        child: Material(
          color: themeState.bgSecondary,
          borderRadius: BorderRadius.circular(K.radiusCard),
          child: InkWell(
            mouseCursor: WidgetStateMouseCursor.clickable,
            borderRadius: BorderRadius.circular(K.radiusCard),
            onTap: _open,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(K.radiusCard),
                border: Border.all(color: themeState.borderPrimary),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (image != null && loader != null)
                    LinkPreviewThumbnail(image: image, loader: loader!),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          preview.siteName ?? preview.host,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.meta.copyWith(
                            color: themeState.textTertiary,
                          ),
                        ),
                        if (preview.title case final title?) ...[
                          const SizedBox(height: 2),
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.strong.copyWith(
                              color: themeState.textPrimary,
                            ),
                          ),
                        ],
                        if (preview.description case final description?) ...[
                          const SizedBox(height: 3),
                          Text(
                            description,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.secondary.copyWith(
                              color: themeState.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
