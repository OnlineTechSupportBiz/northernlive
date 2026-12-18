// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

package biz.onlinetechsupport.northernlive

import android.content.Context
import android.view.TextureView
import android.view.View
import io.flutter.plugin.common.MessageCodec
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

/**
 * PlatformView "northernlive/preview" hosts the camera preview TextureView that the native
 * encoder renders into. The streaming pipeline itself lives in NativeEngine, owned by the
 * foreground service, so the preview can come and go without interrupting a live broadcast.
 */
class NativePreviewView(context: Context, viewId: Int) : PlatformView, TextureView.SurfaceTextureListener {
    private val textureView = TextureView(context)

    init {
        textureView.surfaceTextureListener = this
        textureView.isOpaque = false
        // id is part of the PlatformView contract; kept for debugging.
        textureView.tag = "northernlive-preview-$viewId"
    }

    override fun getView(): View = textureView

    override fun onSurfaceTextureAvailable(surface: android.graphics.SurfaceTexture, width: Int, height: Int) {
        NativeEngine.attachPreview(textureView, width, height)
    }

    override fun onSurfaceTextureSizeChanged(surface: android.graphics.SurfaceTexture, width: Int, height: Int) {}

    override fun onSurfaceTextureDestroyed(surface: android.graphics.SurfaceTexture): Boolean {
        NativeEngine.detachPreview(textureView)
        return true
    }

    override fun onSurfaceTextureUpdated(surface: android.graphics.SurfaceTexture) {}

    override fun dispose() {
        NativeEngine.detachPreview(textureView)
    }
}

class NativePreviewFactory : PlatformViewFactory(StandardMessageCodec.INSTANCE as MessageCodec<Any?>) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView =
        NativePreviewView(context, viewId)
}
