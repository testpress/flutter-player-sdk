package com.tpstreams.tpstreams_player_sdk

import android.app.Activity
import android.content.Context
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory


class PlayerViewFactory(
    private val messenger: BinaryMessenger,
    private val activity: Activity,
    private val flutterAssets: FlutterPlugin.FlutterAssets,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, id: Int, args: Any?): PlatformView {
        val creationParams = args as Map<String, Any>
        return NativePlayerView(context, messenger, id, creationParams, activity, flutterAssets)
    }
}
