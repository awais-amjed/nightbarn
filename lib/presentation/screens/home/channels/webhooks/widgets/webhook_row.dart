import 'package:material_ui/material_ui.dart';

import '../../../../../../data/classes/webhook.dart';
import '../../../../../../data/constants.dart';
import '../../../../../common/app_button.dart';
import '../../../../../common/app_text_field.dart';
import '../../../../../common/item_card.dart';
import '../../../../../common/row_delete_button.dart';
import '../../../../../theme/app_text.dart';
import '../../../../../theme/custom_colors.dart';
import '../../../../../theme/theme_context.dart';

/// One existing webhook in the list: its name, where it posts, when it last
/// did, and the two things that can still be done to it. Renaming edits in
/// place, as a soundboard clip's row does.
///
/// There is no "copy URL" here and there never will be — the URL was shown once
/// when it was minted and the server keeps only a hash of it. A row that
/// offered to copy it would be promising something the schema deliberately
/// cannot do.
class WebhookRow extends StatefulWidget {
  final Webhook webhook;

  /// Named where the list holds more than one channel's.
  final String? channelName;

  /// Null back when it is renamed, or why it is not.
  final Future<String?> Function(String name) onRename;
  final VoidCallback onDelete;

  const WebhookRow({
    super.key,
    required this.webhook,
    required this.onRename,
    required this.onDelete,
    this.channelName,
  });

  @override
  State<WebhookRow> createState() => _WebhookRowState();
}

class _WebhookRowState extends State<WebhookRow> {
  final _nameCtrl = TextEditingController();
  bool _editing = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _startEditing() {
    _nameCtrl.text = widget.webhook.name;
    setState(() => _editing = true);
  }

  void _stopEditing() => setState(() {
    _editing = false;
    _error = null;
  });

  Future<void> _save() async {
    if (_saving) return;
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Give it a name');
      return;
    }
    if (name == widget.webhook.name) return _stopEditing();

    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.onRename(name);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = error;
      _editing = error != null;
    });
  }

  /// "never used" is the interesting state, so it is spelled out rather than
  /// left blank — a credential nothing has used is one worth revoking.
  String get _lastUsed {
    final at = widget.webhook.lastUsedAt;
    if (at == null) return 'Never used';
    final ago = DateTime.now().difference(at);
    if (ago.inMinutes < 1) return 'Used just now';
    if (ago.inHours < 1) return 'Used ${ago.inMinutes}m ago';
    if (ago.inDays < 1) return 'Used ${ago.inHours}h ago';
    return 'Used ${ago.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) => ItemCard(
    selected: _editing,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        _editing ? _editor() : _summary(context),
        if (_error case final error?)
          Text(
            error,
            style: AppText.rowQuiet.copyWith(
              color: context.theme.statusInk(CustomColors.error),
            ),
          ),
      ],
    ),
  );

  Widget _summary(BuildContext context) {
    final themeState = context.theme;
    final channelName = widget.channelName;
    return Row(
      children: [
        Icon(
          Icons.webhook_rounded,
          size: K.iconRow,
          color: themeState.textTertiary,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.webhook.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.row.copyWith(color: themeState.textPrimary),
              ),
              Text(
                [
                  if (channelName != null) '#$channelName',
                  _lastUsed,
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.meta.copyWith(color: themeState.textTertiary),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Rename',
          icon: const Icon(Icons.edit_outlined, size: K.iconButton),
          color: themeState.textTertiary,
          onPressed: _startEditing,
        ),
        RowDeleteButton(tooltip: 'Revoke', onPressed: widget.onDelete),
      ],
    );
  }

  Widget _editor() => AppTextField(
    controller: _nameCtrl,
    hint: 'GitHub',
    maxLength: 80,
    autofocus: true,
    enabled: !_saving,
    onSubmitted: (_) => _save(),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        AppButton(label: 'Save', isLoading: _saving, onPressed: _save),
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.secondary,
          onPressed: _saving ? null : _stopEditing,
        ),
      ],
    ),
  );
}
