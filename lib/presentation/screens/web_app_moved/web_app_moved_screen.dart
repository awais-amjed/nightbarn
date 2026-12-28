import 'package:material_ui/material_ui.dart';

import '../../../logic/services/browser_apis.dart';
import '../../common/canvas_backdrop.dart';
import '../../common/centered_scroll_view.dart';
import '../../common/external_link.dart';
import '../../common/feature_header.dart';

/// In onboarding's place at one of the web app's old addresses.
///
/// A browser with nothing saved here has nothing to take along, so it goes
/// straight to the new one, rather than starting an identity it would have to
/// move later. What is drawn is only seen while the new page loads, or if the
/// browser stays put.
class WebAppMovedScreen extends StatefulWidget {
  final Uri movedTo;

  const WebAppMovedScreen({super.key, required this.movedTo});

  @override
  State<WebAppMovedScreen> createState() => _WebAppMovedScreenState();
}

class _WebAppMovedScreenState extends State<WebAppMovedScreen> {
  @override
  void initState() {
    super.initState();
    leavePageFor(widget.movedTo);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: CanvasBackdrop(
        glowCenter: const Alignment(0, -0.6),
        glowRadius: 0.9,
        glowOpacity: 0.13,
        child: SafeArea(
          child: CenteredScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            maxWidth: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const FeatureHeader(
                  icon: Icons.arrow_forward_rounded,
                  title: 'The web app has moved',
                  subtitle: 'Taking you to its new address.',
                ),
                const SizedBox(height: 16),
                ExternalLink(
                  label: 'Open ${widget.movedTo.host}',
                  url: widget.movedTo.toString(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
