import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/presentation/common/app_button.dart';
import 'package:rift/presentation/screens/home/call_clip/widgets/clip_actions.dart';
import 'package:rift/presentation/screens/home/call_clip/widgets/clip_delete_button.dart';

import 'support/geist_font.dart';
import 'support/memory_storage.dart';

/// The trim view's buttons: one short line, the sizes in the tooltips.
void main() {
  setUpAll(loadGeist);
  setUp(() => HydratedBloc.storage = MemoryStorage());

  testWidgets(
    'the bin, Soundboard, Save and Send share a line, sizes on hover',
    (tester) async {
      final cubit = ThemeCubit();
      addTearDown(cubit.close);
      await tester.pumpWidget(
        BlocProvider.value(
          value: cubit,
          child: MaterialApp(
            theme: ThemeData(fontFamily: 'Geist'),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  // What the 620 dialog leaves beside Play.
                  width: 470,
                  child: ClipActions(
                    wavBytes: 4900000,
                    mp3Bytes: 630000,
                    saving: false,
                    adding: false,
                    sending: false,
                    onDelete: () {},
                    onSave: () {},
                    onAdd: () {},
                    onSend: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      final tops = [
        tester.getTopLeft(find.byType(ClipDeleteButton)).dy,
        for (final label in ['Soundboard', 'Save', 'Send'])
          tester.getTopLeft(find.widgetWithText(AppButton, label)).dy,
      ];
      expect(tops.toSet(), hasLength(1));
      expect(
        find.byTooltip(RegExp(r'^Add to soundboard · .*KB$')),
        findsOneWidget,
      );
      expect(
        find.byTooltip(RegExp(r'^Save as a WAV file · .*MB$')),
        findsOneWidget,
      );
    },
  );
}
