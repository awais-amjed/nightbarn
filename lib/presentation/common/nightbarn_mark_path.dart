import 'dart:ui';

/// Which drawing of the mark suits a size. See [nightbarnMarkPath].
enum NightbarnMarkVariant {
  /// Over 24px: as `assets/brand/nightbarn-mark.svg` draws it.
  standard,

  /// 24px and under: heavier strokes, a wider gap and a fatter moon
  /// (`nightbarn-mark-small.svg`). The standard crescent is a pixel or two
  /// there, and reads as a smudge over the N.
  small,
}

/// The mark's floor. Below it even the small variant closes up.
const double nightbarnMarkMinimumSize = 16;

NightbarnMarkVariant nightbarnMarkVariantFor(double size) =>
    size > 24 ? NightbarnMarkVariant.standard : NightbarnMarkVariant.small;

/// Nightbarn's mark: an N whose short stem has a crescent moon over it.
///
/// Drawn on a 100-unit box and scaled to [size], from the same numbers as the
/// brand masters; change both together. Nothing is drawn between the N and
/// the moon, so the mark sits on any ground, which is why there is no tile
/// around it inside the app.
Path nightbarnMarkPath(double size, {NightbarnMarkVariant? variant}) {
  final pen = _Pen(size / 100);
  switch (variant ?? nightbarnMarkVariantFor(size)) {
    case NightbarnMarkVariant.standard:
      _standard(pen);
    case NightbarnMarkVariant.small:
      _small(pen);
  }
  return pen.path;
}

void _standard(_Pen pen) {
  pen.move(11, 19);
  pen.arc(7, 18, 12);
  pen.line(31.33, 12);
  pen.arc(7, 37.09, 15.02);
  pen.line(60.49, 48.92);
  pen.arc(2.5, 62.55, 50, clockwise: false);
  pen.line(82, 50);
  pen.arc(7, 89, 57);
  pen.line(89, 82);
  pen.arc(7, 82, 89);
  pen.line(68.67, 89);
  pen.arc(7, 62.91, 85.98);
  pen.line(39.65, 52.28);
  pen.arc(2, 36, 53.42, clockwise: false);
  pen.line(36, 82);
  pen.arc(7, 29, 89);
  pen.line(18, 89);
  pen.arc(7, 11, 82);
  pen.close();
  pen.move(77.66, 7.12);
  pen.arc(19, 94.13, 29.73, clockwise: false, large: true);
  pen.arc(14.06, 77.66, 7.12);
  pen.close();
}

void _small(_Pen pen) {
  pen.move(6, 13);
  pen.arc(5, 11, 8);
  pen.line(27.37, 8);
  pen.arc(5, 31.49, 10.16);
  pen.line(65.27, 59.14);
  pen.arc(2, 66.91, 60, clockwise: false);
  pen.line(89, 60);
  pen.arc(5, 94, 65);
  pen.line(94, 89);
  pen.arc(5, 89, 94);
  pen.line(72.63, 94);
  pen.arc(5, 68.51, 91.84);
  pen.line(31.82, 38.64);
  pen.arc(1, 30, 39.21, clockwise: false);
  pen.line(30, 89);
  pen.arc(5, 25, 94);
  pen.line(11, 94);
  pen.arc(5, 6, 89);
  pen.close();
  pen.move(79.66, 4.31);
  pen.arc(22, 97.77, 29.17, clockwise: false, large: true);
  pen.arc(15.4, 79.66, 4.31);
  pen.close();
}

/// Draws in the brand masters' units.
class _Pen {
  final double scale;
  final Path path = Path();

  _Pen(this.scale);

  void move(double x, double y) => path.moveTo(x * scale, y * scale);

  void line(double x, double y) => path.lineTo(x * scale, y * scale);

  void arc(
    double radius,
    double x,
    double y, {
    bool clockwise = true,
    bool large = false,
  }) => path.arcToPoint(
    Offset(x * scale, y * scale),
    radius: Radius.circular(radius * scale),
    clockwise: clockwise,
    largeArc: large,
  );

  void close() => path.close();
}
