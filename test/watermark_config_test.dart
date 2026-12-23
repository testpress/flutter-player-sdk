import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tpstreams_player_sdk/tpstreams_player_sdk.dart';

void main() {
  group('ImageWatermarkConfig', () {
    test('creates URL config with defaults and serializes to Pigeon', () {
      final config = ImageWatermarkConfig(
        imageUrl: 'https://example.com/logo.png',
      );

      expect(config.imageUrl, 'https://example.com/logo.png');
      expect(config.assetPath, isNull);
      expect(config.bytes, isNull);
      expect(config.width, 48);
      expect(config.height, 48);
      expect(config.x, 92);
      expect(config.y, 88);
      expect(config.opacity, 1.0);
      expect(config.showWhenControlsVisible, isFalse);
      expect(config.cornerRadius, 0.0);
      expect(config.animation, isNull);

      final pigeon = config.toPigeon().image!;
      expect(pigeon.imageUrl, 'https://example.com/logo.png');
      expect(pigeon.assetPath, isNull);
      expect(pigeon.bytes, isNull);
      expect(pigeon.showWhenControlsVisible, isFalse);
      expect(pigeon.cornerRadius, 0.0);
      expect(pigeon.animation, isNull);
    });

    test('creates asset config with new options and serializes to Pigeon', () {
      final animation = WatermarkAnimation(
        type: WatermarkAnimationType.random,
        duration: 4000,
      );
      final config = ImageWatermarkConfig.asset(
        'assets/sample-watermark.png',
        width: 50,
        height: 50,
        y: 80,
        opacity: 0.9,
        showWhenControlsVisible: true,
        cornerRadius: 8.0,
        animation: animation,
      );

      expect(config.imageUrl, '');
      expect(config.assetPath, 'assets/sample-watermark.png');
      expect(config.bytes, isNull);

      final pigeon = config.toPigeon().image!;
      expect(pigeon.imageUrl, '');
      expect(pigeon.assetPath, 'assets/sample-watermark.png');
      expect(pigeon.bytes, isNull);
      expect(pigeon.width, 50);
      expect(pigeon.height, 50);
      expect(pigeon.x, 92);
      expect(pigeon.y, 80);
      expect(pigeon.opacity, 0.9);
      expect(pigeon.showWhenControlsVisible, isTrue);
      expect(pigeon.cornerRadius, 8.0);
      expect(pigeon.animation?.type, WatermarkAnimationType.random);
      expect(pigeon.animation?.duration, 4000);
    });

    test('creates bytes config with defensive copy and serializes to Pigeon', () {
      final sourceBytes = Uint8List.fromList([137, 80, 78, 71]);
      final config = ImageWatermarkConfig.bytes(
        sourceBytes,
        cornerRadius: 12.0,
        showWhenControlsVisible: true,
        animation: WatermarkAnimation(
          type: WatermarkAnimationType.pingPong,
          duration: 5000,
        ),
      );
      sourceBytes[0] = 0;

      expect(config.imageUrl, '');
      expect(config.assetPath, isNull);
      expect(config.bytes, Uint8List.fromList([137, 80, 78, 71]));

      final pigeon = config.toPigeon().image!;
      expect(pigeon.bytes, Uint8List.fromList([137, 80, 78, 71]));
      expect(pigeon.cornerRadius, 12.0);
      expect(pigeon.showWhenControlsVisible, isTrue);
      expect(pigeon.animation?.type, WatermarkAnimationType.pingPong);
    });

    test('validates invalid arguments', () {
      expect(() => ImageWatermarkConfig(imageUrl: '   '), throwsArgumentError);
      expect(() => ImageWatermarkConfig.asset('  '), throwsArgumentError);
      expect(() => ImageWatermarkConfig.bytes(Uint8List(0)), throwsArgumentError);
      expect(
        () => ImageWatermarkConfig(imageUrl: 'https://example.com/a.png', width: 0),
        throwsArgumentError,
      );
      expect(
        () => ImageWatermarkConfig(imageUrl: 'https://example.com/a.png', x: 101),
        throwsArgumentError,
      );
      expect(
        () => ImageWatermarkConfig(imageUrl: 'https://example.com/a.png', opacity: 1.5),
        throwsArgumentError,
      );
    });
  });
}
