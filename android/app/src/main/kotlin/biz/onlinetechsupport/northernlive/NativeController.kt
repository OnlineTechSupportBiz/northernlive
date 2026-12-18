// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

package biz.onlinetechsupport.northernlive

import android.content.Context
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Channel API between Flutter and the native streaming module.
 *
 * MethodChannel "biz.onlinetechsupport.northernlive/stream":
 *   prepare(config, destinations) -> true
 *   startStream(destinations, record) -> true
 *   stopStream() -> true
 *   release() -> true
 *   switchCamera() -> bool (true when now front-facing)
 *   setTorch(enabled) -> void
 *   setMuted(muted) -> void
 *   getZoomRange() -> {min, max}
 *   setZoom(level) -> void
 *   tapToFocus(x, y) -> void             (normalized 0..1 preview coordinates)
 *   setOverlays(overlays) -> void        ([{id,type,text,bytes,x,y,width,height,opacity}])
 *   requestScreenCapture() -> bool       (handled by MainActivity)
 *
 * EventChannel "biz.onlinetechsupport.northernlive/events" emits maps:
 *   {event: prepared|liveStarted|liveStopped|connection|stats|recording|recordingSaved|warning|error|muted|torch|cameraSwitched|bitrateAdjusted}
 */
object NativeController {
    const val METHOD_CHANNEL = "biz.onlinetechsupport.northernlive/stream"
    const val EVENT_CHANNEL = "biz.onlinetechsupport.northernlive/events"

    var screenCaptureRequester: ((MethodChannel.Result) -> Unit)? = null

    fun init(appContext: Context, messenger: io.flutter.plugin.common.BinaryMessenger) {
        NativeEngine.setContext(appContext)
        val channel = MethodChannel(messenger, METHOD_CHANNEL)
        channel.setMethodCallHandler { call, result ->
            try {
                handle(appContext, call, result)
            } catch (t: Throwable) {
                result.error("NATIVE_ERROR", t.message ?: t.javaClass.simpleName, null)
            }
        }
        EventChannel(messenger, EVENT_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    NativeEngine.eventSink = { map -> events.success(map) }
                    events.success(mapOf("event" to "listening"))
                }

                override fun onCancel(arguments: Any?) {
                    NativeEngine.eventSink = null
                }
            }
        )
    }

    private fun handle(appContext: Context, call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "prepare" -> {
                val config = call.argument<Map<String, Any?>>("config") ?: emptyMap()
                val destinations = call.argument<List<Map<String, Any?>>>("destinations") ?: emptyList()
                NativeEngine.prepare(appContext, config, destinations)
                result.success(true)
            }
            "startStream" -> {
                val destinations = call.argument<List<Map<String, Any?>>>("destinations") ?: emptyList()
                val record = call.argument<Boolean>("record") ?: false
                NativeEngine.startStream(appContext, destinations, record)
                result.success(true)
            }
            "stopStream" -> {
                NativeEngine.stopStream()
                result.success(true)
            }
            "release" -> {
                NativeEngine.release()
                result.success(true)
            }
            "switchCamera" -> {
                NativeEngine.switchCamera()
                result.success(true)
            }
            "setTorch" -> {
                NativeEngine.setTorch(call.argument<Boolean>("enabled") ?: false)
                result.success(true)
            }
            "setMuted" -> {
                NativeEngine.setMuted(call.argument<Boolean>("muted") ?: false)
                result.success(true)
            }
            "getZoomRange" -> {
                result.success(NativeEngine.getZoomRange())
            }
            "setZoom" -> {
                NativeEngine.setZoom((call.argument<Number>("level") ?: 1f).toFloat())
                result.success(true)
            }
            "tapToFocus" -> {
                NativeEngine.tapToFocus(
                    (call.argument<Number>("x") ?: 0.5f).toFloat(),
                    (call.argument<Number>("y") ?: 0.5f).toFloat(),
                )
                result.success(true)
            }
            "setOverlays" -> {
                val raw = call.argument<List<Map<String, Any?>>>("overlays") ?: emptyList()
                val specs = raw.mapNotNull { m ->
                    val type = m["type"] as? String ?: return@mapNotNull null
                    NativeEngine.OverlaySpec(
                        id = m["id"] as? String ?: "",
                        type = type,
                        text = m["text"] as? String ?: "",
                        image = m["bytes"] as? ByteArray,
                        x = (m["x"] as? Number)?.toFloat() ?: 0f,
                        y = (m["y"] as? Number)?.toFloat() ?: 0f,
                        width = (m["width"] as? Number)?.toFloat() ?: 30f,
                        height = (m["height"] as? Number)?.toFloat() ?: 10f,
                        opacity = (m["opacity"] as? Number)?.toFloat() ?: 1f,
                    )
                }
                NativeEngine.setOverlays(specs)
                result.success(true)
            }
            "requestScreenCapture" -> {
                val requester = screenCaptureRequester
                if (requester == null) {
                    result.error("NO_ACTIVITY", "Activity is not available", null)
                } else {
                    requester.invoke(result)
                }
            }
            "hasScreenCapture" -> result.success(NativeEngine.hasMediaProjection())
            else -> result.notImplemented()
        }
    }
}
