package com.example.cinema_clone

import android.content.pm.PackageManager
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "cinemana/device"
        ).setMethodCallHandler { call, result ->
            if (call.method == "isAndroidTv") {
                result.success(
                    packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK)
                )
            } else {
                result.notImplemented()
            }
        }
    }
}
