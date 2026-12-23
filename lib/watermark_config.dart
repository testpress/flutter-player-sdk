import 'dart:typed_data';

import 'generated/native_player_api.g.dart' as pigeon;

export 'generated/native_player_api.g.dart'
    show FlutterWatermarkAnimation, FlutterWatermarkAnimationType;

typedef WatermarkAnimation = pigeon.FlutterWatermarkAnimation;
typedef WatermarkAnimationType = pigeon.FlutterWatermarkAnimationType;

abstract class BaseWatermarkConfig {
  final int x;
  final int y;
  final double opacity;

  BaseWatermarkConfig({
    this.x = 0,
    this.y = 0,
    this.opacity = 1.0,
  });

  pigeon.FlutterBaseWatermarkConfig toPigeon();
}

class TextWatermarkConfig extends BaseWatermarkConfig {
  final String text;
  final int color;
  final double textSize;
  final pigeon.FlutterWatermarkAnimation? animation;

  TextWatermarkConfig({
    required this.text,
    super.x = 0,
    super.y = 0,
    this.color = 0xFFFFFFFF,
    this.textSize = 14.0,
    super.opacity = 0.3,
    this.animation,
  });

  @override
  pigeon.FlutterBaseWatermarkConfig toPigeon() => pigeon.FlutterBaseWatermarkConfig(
        text: pigeon.FlutterTextWatermarkConfig(
          text: text,
          x: x,
          y: y,
          color: color,
          textSize: textSize,
          opacity: opacity,
          animation: animation,
        ),
      );
}

typedef WatermarkConfig = TextWatermarkConfig;

class ImageWatermarkConfig extends BaseWatermarkConfig {
  final String imageUrl;
  final String? assetPath;
  final Uint8List? bytes;
  final int width;
  final int height;
  final bool showWhenControlsVisible;
  final double cornerRadius;
  final pigeon.FlutterWatermarkAnimation? animation;

  /// Creates an image watermark loaded from a remote [imageUrl].
  ImageWatermarkConfig({
    required this.imageUrl,
    this.width = 48,
    this.height = 48,
    super.x = 92,
    super.y = 88,
    super.opacity = 1.0,
    this.showWhenControlsVisible = false,
    this.cornerRadius = 0.0,
    this.animation,
  })  : assetPath = null,
        bytes = null {
    if (imageUrl.trim().isEmpty) {
      throw ArgumentError.value(imageUrl, 'imageUrl', 'must not be blank');
    }
    _validateCommon();
  }

  /// Creates an image watermark loaded from a bundled Flutter asset.
  ImageWatermarkConfig.asset(
    String this.assetPath, {
    this.width = 48,
    this.height = 48,
    super.x = 92,
    super.y = 88,
    super.opacity = 1.0,
    this.showWhenControlsVisible = false,
    this.cornerRadius = 0.0,
    this.animation,
  })  : imageUrl = '',
        bytes = null {
    if (assetPath!.trim().isEmpty) {
      throw ArgumentError.value(assetPath, 'assetPath', 'must not be blank');
    }
    _validateCommon();
  }

  /// Creates an image watermark from encoded image [bytes] (e.g. PNG, JPEG, GIF).
  ImageWatermarkConfig.bytes(
    Uint8List bytes, {
    this.width = 48,
    this.height = 48,
    super.x = 92,
    super.y = 88,
    super.opacity = 1.0,
    this.showWhenControlsVisible = false,
    this.cornerRadius = 0.0,
    this.animation,
  })  : imageUrl = '',
        assetPath = null,
        bytes = Uint8List.fromList(bytes) {
    if (bytes.isEmpty) {
      throw ArgumentError.value(bytes, 'bytes', 'must not be empty');
    }
    _validateCommon();
  }

  void _validateCommon() {
    if (width <= 0) {
      throw ArgumentError.value(width, 'width', 'must be positive');
    }
    if (height <= 0) {
      throw ArgumentError.value(height, 'height', 'must be positive');
    }
    if (x < 0 || x > 100) {
      throw ArgumentError.value(x, 'x', 'must be 0-100');
    }
    if (y < 0 || y > 100) {
      throw ArgumentError.value(y, 'y', 'must be 0-100');
    }
    if (opacity < 0.0 || opacity > 1.0) {
      throw ArgumentError.value(opacity, 'opacity', 'must be 0.0-1.0');
    }
  }

  @override
  pigeon.FlutterBaseWatermarkConfig toPigeon() => pigeon.FlutterBaseWatermarkConfig(
        image: pigeon.FlutterImageWatermarkConfig(
          imageUrl: imageUrl,
          assetPath: assetPath,
          bytes: bytes,
          width: width,
          height: height,
          x: x,
          y: y,
          opacity: opacity,
          showWhenControlsVisible: showWhenControlsVisible,
          cornerRadius: cornerRadius,
          animation: animation,
        ),
      );
}
