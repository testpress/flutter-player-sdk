import 'package:pigeon/pigeon.dart';


@ConfigurePigeon(PigeonOptions(
  dartOut: 'lib/generated/native_player_api.g.dart',
  dartOptions: DartOptions(),
  kotlinOut: 'android/src/main/kotlin/com/tpstreams/tpstreams_player_sdk/generated/NativePlayerApi.g.kt',
  kotlinOptions: KotlinOptions(
    package: 'com.tpstreams.tpstreams_player_sdk',
    includeErrorClass: false,
  ),
  swiftOut: 'ios/tpstreams_player_sdk/Sources/tpstreams_player_sdk/generated/NativePlayerApi.g.swift',
  swiftOptions: SwiftOptions(
    includeErrorClass: false
  ),
))

enum FlutterWatermarkAnimationType {
  pingPong,
  random,
}

class FlutterWatermarkAnimation {
  FlutterWatermarkAnimation({
    required this.type,
    this.duration = 10000,
  });

  final FlutterWatermarkAnimationType type;

  /// Duration in milliseconds. Minimum 100ms.
  final int duration;
}

class FlutterTextWatermarkConfig {
  FlutterTextWatermarkConfig({
    required this.text,
    this.x = 0,
    this.y = 0,
    this.color = 0xFFFFFFFF,
    this.textSize = 14.0,
    this.opacity = 0.3,
    this.animation,
  });

  final String text;
  final int x;
  final int y;
  final int color;
  final double textSize;
  final double opacity;
  final FlutterWatermarkAnimation? animation;
}

class FlutterImageWatermarkConfig {
  FlutterImageWatermarkConfig({
    this.imageUrl = '',
    this.assetPath,
    this.bytes,
    this.width = 48,
    this.height = 48,
    this.x = 92,
    this.y = 88,
    this.opacity = 1.0,
    this.showWhenControlsVisible = false,
    this.cornerRadius = 0.0,
    this.animation,
  });

  final String imageUrl;
  final String? assetPath;
  final Uint8List? bytes;
  final int width;
  final int height;
  final int x;
  final int y;
  final double opacity;
  final bool showWhenControlsVisible;
  final double cornerRadius;
  final FlutterWatermarkAnimation? animation;
}

class FlutterBaseWatermarkConfig {
  FlutterBaseWatermarkConfig({
    this.text,
    this.image,
  });

  final FlutterTextWatermarkConfig? text;
  final FlutterImageWatermarkConfig? image;
}

@HostApi()
abstract class NativePlayerApi {
  void play();
  void pause();
  void seek(int position);
  void setPlaybackSpeed(double speed);
  int getDuration();
  int getCurrentTime();
  void dispose();
  void resolveAccessToken(String newAccessToken);
  void setMaxResolution(int resolution);
  void setVideoResolution(int resolution);
  void enterFullScreen();
  void exitFullScreen();
  void enableAutoFullscreenOnRotate();
  void disableAutoFullscreenOnRotate();
  void setWatermarks(List<FlutterBaseWatermarkConfig> watermarks);
  void clearWatermarks();
}