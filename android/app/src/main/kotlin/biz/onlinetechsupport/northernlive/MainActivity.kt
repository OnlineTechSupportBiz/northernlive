// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

package biz.onlinetechsupport.northernlive

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.media.projection.MediaProjectionManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val REQUEST_SCREEN_CAPTURE = 9001
    }

    private var pendingScreenCapture: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        NativeController.init(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "northernlive/preview", NativePreviewFactory()
        )
        NativeController.screenCaptureRequester = { result ->
            if (pendingScreenCapture != null) {
                result.error("IN_PROGRESS", "Screen capture request already active", null)
            } else {
                pendingScreenCapture = result
                val manager = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
                try {
                    @Suppress("DEPRECATION")
                    startActivityForResult(manager.createScreenCaptureIntent(), REQUEST_SCREEN_CAPTURE)
                } catch (t: Throwable) {
                    pendingScreenCapture = null
                    result.error("NO_LAUNCH", t.message, null)
                }
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_SCREEN_CAPTURE) return
        val pending = pendingScreenCapture
        pendingScreenCapture = null
        if (resultCode == Activity.RESULT_OK && data != null) {
            val manager = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
            val projection = manager.getMediaProjection(resultCode, data)
            NativeEngine.setMediaProjection(projection)
            pending?.success(projection != null)
        } else {
            pending?.success(false)
        }
    }
}
