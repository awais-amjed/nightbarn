import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/classes/attachment.dart';
import '../../../../data/enums/sensitive_content_mode.dart';
import '../../../../logic/cubits/app/app_cubit.dart';
import '../../../../logic/cubits/media/media_cubit.dart';
import '../../../../logic/services/image_safety.dart';
import '../../../../logic/services/image_safety_classifier.dart';
import '../attachments/attachment_loader.dart';
import '../attachments/sensitive_image_cover.dart';
import 'link_preview_card.dart';

/// The captured picture, once its bytes are decrypted and looked at;
/// nothing while they are on the way, so the card does not jump.
///
/// Looked at by the same on-device model as a picture sent in a message, and
/// covered the same way: the sender chose this picture as surely as one they
/// attached, and a page's own picture went past the setting uncovered
/// (review, Nov 22).
///
/// Stateful to ask [MediaCubit] once, when it appears, and to run the model
/// once for the bytes; those are read from there, so a failed download is
/// retried like any other picture.
class LinkPreviewThumbnail extends StatefulWidget {
  final Attachment image;
  final AttachmentLoader loader;

  const LinkPreviewThumbnail({
    super.key,
    required this.image,
    required this.loader,
  });

  @override
  State<LinkPreviewThumbnail> createState() => _LinkPreviewThumbnailState();
}

class _LinkPreviewThumbnailState extends State<LinkPreviewThumbnail> {
  /// Read once, as a message picture's thumbnail reads it.
  late SensitiveContentMode _mode;
  Future<ImageSafetyVerdict?>? _verdict;
  Uint8List? _verdictFor;

  String get _key => widget.loader.keyOf(widget.image);

  @override
  void initState() {
    super.initState();
    _mode = context.read<AppCubit>().state.sensitiveContentMode;
    _want();
  }

  @override
  void didUpdateWidget(LinkPreviewThumbnail old) {
    super.didUpdateWidget(old);
    if (old.loader.keyOf(old.image) != _key) _want();
  }

  void _want() {
    final image = widget.image;
    final loader = widget.loader;
    context.read<MediaCubit>().want(
      MediaKind.attachment,
      _key,
      () => loader(image),
    );
  }

  Future<ImageSafetyVerdict?> _verdictOf(Uint8List bytes) {
    if (!identical(bytes, _verdictFor) || _verdict == null) {
      _verdictFor = bytes;
      _verdict = ImageSafetyClassifier.instance.classify(_key, bytes);
    }
    return _verdict!;
  }

  @override
  Widget build(BuildContext context) {
    return BlocSelector<MediaCubit, MediaState, Uint8List?>(
      selector: (state) => state.bytes(MediaKind.attachment, _key),
      builder: (context, bytes) {
        if (bytes == null) return const SizedBox.shrink();
        if (_mode == SensitiveContentMode.off) return _picture(bytes, null);
        final known = ImageSafetyClassifier.instance.cached(_key);
        if (known != null) return _picture(bytes, known);
        return FutureBuilder<ImageSafetyVerdict?>(
          future: _verdictOf(bytes),
          builder: (context, verdict) =>
              verdict.connectionState == ConnectionState.done
              ? _picture(bytes, verdict.data)
              : const SizedBox.shrink(),
        );
      },
    );
  }

  Widget _picture(Uint8List bytes, ImageSafetyVerdict? verdict) {
    final image = Image.memory(bytes, fit: BoxFit.cover);
    return SizedBox(
      height: LinkPreviewCard.thumbnailHeight,
      width: double.infinity,
      child: (verdict?.isSensitive ?? false)
          ? SensitiveImageCover(attachmentId: _key, mode: _mode, child: image)
          : image,
    );
  }
}
