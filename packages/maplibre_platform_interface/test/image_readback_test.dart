import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_platform_interface/maplibre_platform_interface.dart';

class _FakeImage extends Fake implements ui.Image {
  _FakeImage(this._responses);

  final List<ByteData?> _responses;
  final List<ui.ImageByteFormat> requestedFormats = [];

  @override
  Future<ByteData?> toByteData({
    ui.ImageByteFormat format = ui.ImageByteFormat.rawRgba,
  }) async {
    requestedFormats.add(format);
    return _responses[requestedFormats.length - 1];
  }
}

class _RecordingStyle extends StyleController with Fake {
  final calls = <(String id, int width, int height, double pixelRatio)>[];

  @override
  Future<void> addImageFromUiImage({
    required String id,
    required ui.Image image,
    double pixelRatio = 1,
    StyleImageOptions options = const StyleImageOptions(),
  }) async {
    calls.add((id, image.width, image.height, pixelRatio));
  }
}

ByteData _bytes(List<int> values) =>
    ByteData.sublistView(Uint8List.fromList(values));

void main() {
  group('readImageByteData', () {
    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });

    test('discards the first rawRgba read on Android', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final stale = _bytes([0, 0, 0, 0]);
      final expected = _bytes([1, 2, 3, 4]);
      final image = _FakeImage([stale, expected]);

      final result = await readImageByteData(image);

      expect(result, same(expected));
      expect(image.requestedFormats, [
        ui.ImageByteFormat.rawRgba,
        ui.ImageByteFormat.rawRgba,
      ]);
    });

    test('warms up with rawRgba before reading PNG on Android', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final warmup = _bytes([0, 0, 0, 0]);
      final png = _bytes([137, 80, 78, 71]);
      final image = _FakeImage([warmup, png]);

      final result = await readImageByteData(
        image,
        format: ui.ImageByteFormat.png,
      );

      expect(result, same(png));
      expect(image.requestedFormats, [
        ui.ImageByteFormat.rawRgba,
        ui.ImageByteFormat.png,
      ]);
    });

    test('reads only once on non-Android platforms', () async {
      for (final platform in [TargetPlatform.iOS, TargetPlatform.linux]) {
        debugDefaultTargetPlatformOverride = platform;
        final expected = _bytes([9, 8, 7, 6]);
        final image = _FakeImage([expected]);

        final result = await readImageByteData(
          image,
          format: ui.ImageByteFormat.png,
        );

        expect(result, same(expected));
        expect(image.requestedFormats, [ui.ImageByteFormat.png]);
      }
    });
  });

  group('StyleController canvas and icon image helpers', () {
    testWidgets('addImageFromCanvas clears surface and forwards image', (
      tester,
    ) async {
      final style = _RecordingStyle();
      await tester.runAsync(() async {
        await style.addImageFromCanvas(
          id: 'dot',
          width: 12,
          height: 8,
          painter: (canvas) {
            canvas.drawCircle(
              const ui.Offset(6, 4),
              3,
              ui.Paint()..color = const ui.Color(0xFF00AAFF),
            );
          },
        );
      });

      expect(style.calls, hasLength(1));
      final (id, width, height, pixelRatio) = style.calls.single;
      expect(id, 'dot');
      expect(width, (12 * pixelRatio).ceil());
      expect(height, (8 * pixelRatio).ceil());
    });

    testWidgets('addImageFromIconData renders icon image cleanly', (
      tester,
    ) async {
      final style = _RecordingStyle();
      await tester.runAsync(() async {
        await style.addImageFromIconData(
          id: 'bus',
          iconData: const IconData(0xe1d5, fontFamily: 'MaterialIcons'),
          size: 24,
        );
      });

      expect(style.calls, hasLength(1));
      final (id, width, height, pixelRatio) = style.calls.single;
      expect(id, 'bus');
      expect(width, (24 * pixelRatio).ceil());
      expect(height, (24 * pixelRatio).ceil());
    });
  });
}
