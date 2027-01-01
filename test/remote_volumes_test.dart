import 'package:flutter_test/flutter_test.dart';
import 'package:rift/logic/services/remote_volumes.dart';

void main() {
  late RemoteVolumes volumes;
  final call = Object();

  setUp(() => volumes = RemoteVolumes());

  test('a new slot already plays at 100%, so that is not set again', () {
    expect(volumes.change(Object(), Object(), 'TR_a', 1.0), isFalse);
  });

  test('a volume is set once, and again only when it changes', () {
    final call = Object(), track = Object();
    expect(volumes.change(call, track, 'TR_a', 0.5), isTrue);
    expect(volumes.change(call, track, 'TR_a', 0.5), isFalse);
    expect(volumes.change(call, track, 'TR_a', 1.0), isTrue);
    expect(volumes.of(track), 1.0);
  });

  test(
    'somebody at 100% in the slot of a person muted here is set to 100%',
    () {
      final muted = Object(), next = Object();
      expect(volumes.change(call, muted, 'TR_a', 0), isTrue);
      expect(volumes.change(call, next, 'TR_a', 1.0), isTrue);
      expect(volumes.change(call, next, 'TR_a', 1.0), isFalse);
    },
  );

  test('a new call starts over: the same slot id is a new receiver', () {
    expect(volumes.change(Object(), Object(), 'TR_a', 0), isTrue);
    expect(volumes.change(Object(), Object(), 'TR_a', 1.0), isFalse);
  });

  test('a volume that could not be set is set again, 100% too', () {
    final call = Object(), track = Object();
    expect(volumes.change(call, track, 'TR_a', 0.5), isTrue);
    volumes.failed(track);
    expect(volumes.change(call, track, 'TR_a', 1.0), isTrue);
  });

  test('a track without an id is always set the first time', () {
    expect(volumes.change(Object(), Object(), null, 1.0), isTrue);
  });
}
