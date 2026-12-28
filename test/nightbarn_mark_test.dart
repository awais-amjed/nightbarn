import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rift/presentation/common/nightbarn_mark_path.dart';

void main() {
  group('nightbarnMarkVariantFor', () {
    test('takes the small drawing at 24px and under', () {
      expect(nightbarnMarkVariantFor(64), NightbarnMarkVariant.standard);
      expect(nightbarnMarkVariantFor(25), NightbarnMarkVariant.standard);
      expect(nightbarnMarkVariantFor(24), NightbarnMarkVariant.small);
      expect(nightbarnMarkVariantFor(16), NightbarnMarkVariant.small);
    });
  });

  group('nightbarnMarkPath', () {
    test('draws the N and the moon, and leaves the space between them', () {
      for (final variant in NightbarnMarkVariant.values) {
        final path = nightbarnMarkPath(100, variant: variant);
        for (final (point, filled, what) in const [
          (Offset(20, 50), true, 'the long stem'),
          (Offset(50, 55), true, 'the slope'),
          (Offset(78, 75), true, 'the short stem'),
          (Offset(65, 30), true, 'the moon'),
          (Offset(86, 18), false, "the moon's bite"),
          (Offset(45, 80), false, 'under the slope'),
          (Offset(50, 12), false, 'between the stem and the moon'),
          (Offset(98, 98), false, 'outside'),
        ]) {
          expect(path.contains(point), filled, reason: '$variant: $what');
        }
      }
    });

    test('is the drawing in the brand masters, number for number', () {
      final code = File(
        'lib/presentation/common/nightbarn_mark_path.dart',
      ).readAsStringSync();
      for (final (start, file) in const [
        ('void _standard(_Pen pen)', 'nightbarn-mark.svg'),
        ('void _small(_Pen pen)', 'nightbarn-mark-small.svg'),
      ]) {
        final body = code.substring(code.indexOf(start)).split('\n}\n').first;
        final drawn = [
          for (final call in RegExp(r'pen\.\w+\(([-\d., ]+)').allMatches(body))
            ...RegExp(
              r'-?[\d.]+',
            ).allMatches(call.group(1)!).map((m) => double.parse(m.group(0)!)),
        ];
        final d = RegExp(
          r' d="([^"]+)"',
        ).firstMatch(File('assets/brand/$file').readAsStringSync())!.group(1)!;
        // An SVG arc is rx ry rotation large sweep x y; the code keeps rx x y.
        final master = [
          for (final m in RegExp(r'([MLA])([-\d. ]+)').allMatches(d))
            ...() {
              final n = m
                  .group(2)!
                  .trim()
                  .split(RegExp(' +'))
                  .map(double.parse);
              return m.group(1) == 'A' ? [n.first, ...n.skip(5)] : n.toList();
            }(),
        ];
        expect(drawn, master, reason: file);
      }
    });

    test('scales with the size', () {
      final full = nightbarnMarkPath(100, variant: NightbarnMarkVariant.small);
      expect(
        nightbarnMarkPath(16).getBounds().bottom,
        closeTo(full.getBounds().bottom * 0.16, 0.01),
      );
    });
  });
}
