// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

package biz.onlinetechsupport.northernlive

import android.content.ContentValues
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.media.projection.MediaProjection
import android.os.BatteryManager
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.provider.MediaStore
import android.util.Log
import android.view.MotionEvent
import android.view.Surface
import android.view.TextureView
import com.pedro.common.AudioCodec
import com.pedro.common.ConnectChecker
import com.pedro.common.VideoCodec
import com.pedro.encoder.input.gl.render.filters.`object`.BaseObjectFilterRender
import com.pedro.encoder.input.gl.render.filters.`object`.ImageFilterRender
import com.pedro.encoder.input.gl.render.filters.`object`.TextFilterRender
import com.pedro.encoder.input.sources.audio.AudioSource
import com.pedro.encoder.input.sources.audio.InternalAudioSource
import com.pedro.encoder.input.sources.audio.MicrophoneSource
import com.pedro.encoder.input.sources.video.Camera2Source
import com.pedro.encoder.input.sources.video.ScreenSource
import com.pedro.encoder.input.sources.video.VideoSource
import com.pedro.extrasources.CameraUvcSource
import com.pedro.library.base.StreamBase
import com.pedro.library.base.recording.RecordController
import com.pedro.library.multiple.MultiStream
import com.pedro.library.multiple.MultiType
import com.pedro.library.rtmp.RtmpStream
import com.pedro.library.util.streamclient.StreamBaseClient
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.math.max
import kotlin.math.min

/**
 * Owns the RootEncoder pipeline for the whole process. The foreground service keeps the process
 * alive while live; the platform view only borrows a preview surface from here.
 */
object NativeEngine {
    private const val TAG = "NorthernLiveEngine"

    data class Destination(val id: String, val name: String, val endpoint: String)

    data class Config(
        val width: Int,
        val height: Int,
        val fps: Int,
        val videoBitrate: Int,
        val audioBitrate: Int,
        val portrait: Boolean,
        val keyframeIntervalSec: Int,
        val adaptiveBitrate: Boolean,
        val source: String,
        val audioSource: String,
        val muted: Boolean,
    )

    data class OverlaySpec(
        val id: String,
        val type: String,
        val text: String,
        val image: ByteArray?,
        val x: Float,
        val y: Float,
        val width: Float,
        val height: Float,
        val opacity: Float,
    )

    private class OverlayHandle(val spec: OverlaySpec, val renderer: BaseObjectFilterRender, var bitmap: Bitmap?)

    private val handler = Handler(Looper.getMainLooper())

    var eventSink: ((Map<String, Any?>) -> Unit)? = null

    private var context: Context? = null
    private var config: Config? = null
    private var stream: StreamBase? = null
    private var cameraSource: Camera2Source? = null
    private var audioSource: AudioSource? = null
    private var previewView: TextureView? = null
    private var attachedPreviewView: TextureView? = null
    private var mediaProjection: MediaProjection? = null

    private var destinations: List<Destination> = emptyList()
    private var preparedDestinationIds: List<String> = emptyList()
    private val connStates = mutableListOf<Map<String, Any?>>()
    private val retryAttempts = mutableListOf<Int>()
    private val overlayHandles = mutableListOf<OverlayHandle>()
    private var pendingOverlays: List<OverlaySpec> = emptyList()

    private var isPrepared = false
    private var isLive = false
    private var stopRequested = false
    private var startTimeMs = 0L
    private var recordStartMs = 0L
    private var recordPath: String? = null
    private var recordWanted = false
    private var recordingActive = false
    private var currentFps = 0
    private var currentVideoBitrate = 0
    private var currentAudioBitrate = 0
    private var lastBytesSent = 0L
    private var lastDropped = 0L
    private var lastWarnAt = 0L
    private var muted = false
    private var wakeLock: PowerManager.WakeLock? = null

    private val statsRunnable = object : Runnable {
        override fun run() {
            if (!isLive) return
            tickStats()
            handler.postDelayed(this, 1000L)
        }
    }

    private val clockRunnable = object : Runnable {
        override fun run() {
            updateTimestampOverlays()
            handler.postDelayed(this, 1000L)
        }
    }

    fun setContext(ctx: Context) {
        context = ctx.applicationContext
    }

    fun setMediaProjection(projection: MediaProjection?) {
        mediaProjection = projection
    }

    fun hasMediaProjection(): Boolean = mediaProjection != null

    fun attachPreview(view: TextureView, width: Int = 0, height: Int = 0) {
        previewView = view
        val w = if (width > 0) width else view.width
        val h = if (height > 0) height else view.height
        startPreviewInternal(view, w, h)
    }

    fun detachPreview(view: TextureView) {
        if (previewView === view) {
            previewView = null
        }
        if (attachedPreviewView === view) {
            attachedPreviewView = null
        }
    }

    private fun startPreviewIfPossible() {
        val view = previewView ?: return
        if (!view.isAvailable) return
        startPreviewInternal(view, view.width, view.height)
    }

    private fun startPreviewInternal(view: TextureView, width: Int, height: Int) {
        val s = stream ?: return
        if (!isPrepared) return
        if (config?.source == "screen") return
        if (!view.isAvailable || width <= 0 || height <= 0) return
        if (s.isOnPreview && attachedPreviewView === view) return
        try {
            // Re-attach to a new TextureView (rotation, fold/unfold, tab switches).
            if (s.isOnPreview) {
                s.stopPreview(true)
            }
            val texture = view.surfaceTexture
                ?: return
            s.startPreview(Surface(texture), width, height)
            attachedPreviewView = view
        } catch (t: Throwable) {
            Log.e(TAG, "startPreview failed", t)
            emit(mapOf("event" to "error", "message" to "Could not start camera preview: ${t.message}"))
        }
    }

    /** Creates sources, prepares encoders and starts the preview. */
    fun prepare(ctx: Context, configMap: Map<String, Any?>, destinationMaps: List<Map<String, Any?>>) {
        context = ctx.applicationContext
        releaseInternal(stopService = false)
        val cfg = parseConfig(configMap)
        config = cfg
        muted = cfg.muted
        destinations = destinationMaps.map {
            Destination(
                id = it["id"] as? String ?: "",
                name = it["name"] as? String ?: "",
                endpoint = it["endpoint"] as? String ?: "",
            )
        }
        preparedDestinationIds = destinations.map { it.id }
        stopRequested = false

        val appCtx = context!!
        val video: VideoSource = when (cfg.source) {
            "screen" -> {
                val projection = mediaProjection
                    ?: throw IllegalStateException("Screen capture permission is required")
                ScreenSource(appCtx, projection)
            }
            "usb" -> CameraUvcSource()
            "front" -> Camera2Source(appCtx).also { it.switchCamera(); cameraSource = it }
            else -> Camera2Source(appCtx).also { cameraSource = it }
        }

        val audio: AudioSource = if (cfg.audioSource == "system" && cfg.source == "screen") {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                throw IllegalStateException("System audio capture needs Android 10 or newer")
            }
            val projection = mediaProjection
                ?: throw IllegalStateException("Screen capture permission is required")
            InternalAudioSource(projection)
        } else {
            MicrophoneSource()
        }
        audioSource = audio

        val checkerCount = max(1, destinations.size)
        val checkers: Array<ConnectChecker> = Array(checkerCount) { index -> makeChecker(index) }
        val created: StreamBase = if (destinations.size > 1) {
            MultiStream(appCtx, checkers, null, null, null, video, audio)
        } else {
            RtmpStream(appCtx, checkers[0], video, audio)
        }
        stream = created

        // Keep retrying indefinitely; the engine supervises the backoff delay.
        for (i in 0 until checkerCount) {
            runCatching { clientFor(i)?.setReTries(100000) }
        }

        val rotation = if (cfg.portrait) 90 else 0
        val videoOk = created.prepareVideo(
            cfg.width, cfg.height, cfg.videoBitrate, cfg.fps,
            cfg.keyframeIntervalSec, rotation
        )
        if (!videoOk) {
            releaseInternal(stopService = false)
            throw IllegalStateException("Video encoder could not be prepared for ${cfg.width}x${cfg.height}")
        }
        val audioOk = runCatching {
            created.prepareAudio(44100, true, cfg.audioBitrate, false, false)
        }.getOrDefault(false)
        if (!audioOk) {
            Log.w(TAG, "Audio encoder could not be prepared; continuing video only")
        }

        currentVideoBitrate = cfg.videoBitrate
        currentAudioBitrate = cfg.audioBitrate
        currentFps = 0
        created.setFpsListener { fps -> currentFps = fps }
        setMutedInternal(cfg.muted)

        isPrepared = true
        connStates.clear()
        retryAttempts.clear()
        destinations.forEach {
            connStates.add(mapOf("id" to it.id, "state" to "idle", "reason" to null))
            retryAttempts.add(0)
        }

        // Apply overlays that were configured before the encoders existed.
        overlayHandles.forEach { h ->
            runCatching { created.getGlInterface().removeFilter(h.renderer) }
        }
        overlayHandles.clear()
        applyOverlaysInternal(pendingOverlays)

        startPreviewIfPossible()
        handler.removeCallbacks(clockRunnable)
        handler.post(clockRunnable)
        emit(mapOf("event" to "prepared", "source" to cfg.source))
    }

    fun startStream(ctx: Context, destinationMaps: List<Map<String, Any?>>, record: Boolean) {
        val s = stream ?: throw IllegalStateException("Not prepared")
        if (isLive) return
        if (!isPrepared) throw IllegalStateException("Not prepared")
        context = ctx.applicationContext
        if (destinationMaps.isEmpty()) {
            throw IllegalArgumentException("Add at least one destination before going live")
        }
        val ids = destinationMaps.map { it["id"] as? String ?: "" }
        // Destination order must match the ConnectCheckers created in prepare().
        if (ids != preparedDestinationIds) {
            throw IllegalStateException("Destinations changed; prepare again before going live")
        }
        destinations = destinationMaps.map {
            Destination(
                id = it["id"] as? String ?: "",
                name = it["name"] as? String ?: "",
                endpoint = it["endpoint"] as? String ?: "",
            )
        }
        destinations.forEach { d ->
            if (d.endpoint.isBlank()) throw IllegalArgumentException("Destination ${d.name} has no endpoint")
        }
        stopRequested = false
        recordWanted = record
        startTimeMs = SystemClock.elapsedRealtime()
        lastBytesSent = 0L
        lastDropped = 0L
        isLive = true

        val appCtx = context!!
        StreamService.start(appCtx, screen = config?.source == "screen")
        acquireWakeLock(appCtx)

        // Start each destination. MultiStream starts the encoder on the first call.
        for (i in destinations.indices) {
            updateConnState(i, "connecting", null)
        }
        if (s is MultiStream) {
            destinations.forEachIndexed { index, d ->
                try {
                    s.startStream(MultiType.RTMP, index, d.endpoint)
                } catch (t: Throwable) {
                    updateConnState(index, "failed", t.message ?: "Could not start stream")
                }
            }
        } else {
            try {
                s.startStream(destinations[0].endpoint)
            } catch (t: Throwable) {
                updateConnState(0, "failed", t.message ?: "Could not start stream")
            }
        }
        if (record) {
            try {
                val dir = appCtx.getExternalFilesDir(Environment.DIRECTORY_MOVIES) ?: appCtx.filesDir
                if (!dir.exists()) dir.mkdirs()
                val file = File(dir, "northernlive_${System.currentTimeMillis()}.mp4")
                recordPath = file.absolutePath
                recordStartMs = SystemClock.elapsedRealtime()
                recordingActive = true
                s.startRecord(file.absolutePath, null, recordListener)
            } catch (t: Throwable) {
                recordingActive = false
                emit(mapOf("event" to "error", "message" to "Recording failed to start: ${t.message}"))
            }
        }

        emit(mapOf("event" to "liveStarted", "destinations" to connStates))
        handler.removeCallbacks(statsRunnable)
        handler.postDelayed(statsRunnable, 1000L)
    }

    fun stopStream() {
        val s = stream
        stopRequested = true
        if (recordingActive && s != null) {
            runCatching { s.stopRecord() }
        }
        if (s != null) {
            runCatching {
                if (s is MultiStream) {
                    for (i in destinations.indices) {
                        s.stopStream(MultiType.RTMP, i)
                    }
                    // The multi client stops the encoder asynchronously; make sure sources stop now.
                    if (s.isStreaming) {
                        s.stopStream()
                    }
                } else if (s.isStreaming) {
                    s.stopStream()
                }
            }
        }
        isLive = false
        handler.removeCallbacks(statsRunnable)
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
        connStates.indices.forEach { i -> updateConnState(i, "disconnected", null) }
        context?.let { StreamService.stop(it) }
        emit(mapOf("event" to "liveStopped"))
        // Return to a live preview for the next broadcast.
        handler.postDelayed({
            if (!isLive && isPrepared) startPreviewIfPossible()
        }, 250L)
    }

    fun release() {
        releaseInternal(stopService = true)
    }

    private fun releaseInternal(stopService: Boolean) {
        handler.removeCallbacks(statsRunnable)
        handler.removeCallbacks(clockRunnable)
        val s = stream
        if (s != null) {
            runCatching { if (s.isRecording) s.stopRecord() }
            runCatching { if (s.isStreaming) s.stopStream() }
            runCatching { s.release() }
        }
        overlayHandles.forEach { h -> h.bitmap?.recycle() }
        overlayHandles.clear()
        stream = null
        cameraSource = null
        audioSource = null
        attachedPreviewView = null
        isPrepared = false
        isLive = false
        if (stopService) {
            wakeLock?.let { if (it.isHeld) it.release() }
            wakeLock = null
            context?.let { StreamService.stop(it) }
        }
    }

    fun setMuted(value: Boolean) {
        muted = value
        setMutedInternal(value)
        emit(mapOf("event" to "muted", "muted" to value))
    }

    private fun setMutedInternal(value: Boolean) {
        val a = audioSource ?: return
        runCatching {
            if (value) {
                when (a) {
                    is MicrophoneSource -> a.mute()
                    is InternalAudioSource -> a.mute()
                }
            } else {
                when (a) {
                    is MicrophoneSource -> a.unMute()
                    is InternalAudioSource -> a.unMute()
                }
            }
        }
    }

    fun switchCamera() {
        val cam = cameraSource ?: return
        if (isLive) {
            // Switching while streaming restarts the camera on the fly.
        }
        try {
            cam.switchCamera()
            emit(mapOf("event" to "cameraSwitched", "front" to (cam.getCameraFacing().name == "FRONT")))
        } catch (t: Throwable) {
            Log.e(TAG, "switchCamera failed", t)
            emit(mapOf("event" to "error", "message" to "Could not switch camera: ${t.message}"))
        }
    }

    fun setTorch(enabled: Boolean) {
        val cam = cameraSource ?: return
        runCatching {
            if (enabled) cam.enableLantern() else cam.disableLantern()
            emit(mapOf("event" to "torch", "enabled" to cam.isLanternEnabled()))
        }.onFailure {
            emit(mapOf("event" to "error", "message" to "Torch is not available"))
        }
    }

    fun getZoomRange(): Map<String, Float> {
        val cam = cameraSource
        if (cam == null || !isPrepared) return mapOf("min" to 1f, "max" to 1f)
        return runCatching {
            val range = cam.getZoomRange()
            mapOf("min" to range.lower, "max" to range.upper)
        }.getOrDefault(mapOf("min" to 1f, "max" to 1f))
    }

    fun setZoom(level: Float) {
        val cam = cameraSource ?: return
        runCatching {
            val range = cam.getZoomRange()
            cam.setZoom(level.coerceIn(range.lower, range.upper))
        }
    }

    fun tapToFocus(normX: Float, normY: Float) {
        val cam = cameraSource ?: return
        val view = previewView ?: return
        if (view.width == 0 || view.height == 0) return
        val x = normX.coerceIn(0f, 1f) * view.width
        val y = normY.coerceIn(0f, 1f) * view.height
        val now = SystemClock.uptimeMillis()
        val down = MotionEvent.obtain(now, now, MotionEvent.ACTION_DOWN, x, y, 0)
        val up = MotionEvent.obtain(now, now + 10, MotionEvent.ACTION_UP, x, y, 0)
        runCatching {
            cam.tapToFocus(view, down)
            cam.tapToFocus(view, up)
        }
        down.recycle()
        up.recycle()
    }

    fun setOverlays(specs: List<OverlaySpec>) {
        pendingOverlays = specs
        if (stream != null && isPrepared) {
            applyOverlaysInternal(specs)
        }
    }

    private fun applyOverlaysInternal(specs: List<OverlaySpec>) {
        val s = stream ?: return
        val gl = s.getGlInterface()
        overlayHandles.forEach { h ->
            runCatching { gl.removeFilter(h.renderer) }
        }
        overlayHandles.clear()
        specs.forEach { spec ->
            try {
                when (spec.type) {
                    "image" -> {
                        val bytes = spec.image ?: return@forEach
                        val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: return@forEach
                        val renderer = ImageFilterRender()
                        renderer.setImage(bitmap)
                        configureRenderer(renderer, spec)
                        gl.addFilter(renderer)
                        overlayHandles.add(OverlayHandle(spec, renderer, bitmap))
                    }
                    "timestamp" -> {
                        val renderer = TextFilterRender()
                        renderer.setText(formatTimestamp(), 28f, Color.WHITE, Color.argb(140, 0, 0, 0))
                        configureRenderer(renderer, spec)
                        gl.addFilter(renderer)
                        overlayHandles.add(OverlayHandle(spec, renderer, null))
                    }
                    else -> {
                        val renderer = TextFilterRender()
                        renderer.setText(spec.text, 28f, Color.WHITE, Color.argb(140, 0, 0, 0))
                        configureRenderer(renderer, spec)
                        gl.addFilter(renderer)
                        overlayHandles.add(OverlayHandle(spec, renderer, null))
                    }
                }
            } catch (t: Throwable) {
                Log.e(TAG, "overlay ${spec.id} failed", t)
            }
        }
    }

    private fun configureRenderer(renderer: BaseObjectFilterRender, spec: OverlaySpec) {
        when (renderer) {
            is TextFilterRender -> {
                renderer.setScale(spec.width, spec.height)
                renderer.setPosition(spec.x, spec.y)
                renderer.alpha = spec.opacity.coerceIn(0f, 1f)
            }
            is ImageFilterRender -> {
                renderer.setScale(spec.width, spec.height)
                renderer.setPosition(spec.x, spec.y)
                renderer.alpha = spec.opacity.coerceIn(0f, 1f)
            }
        }
    }

    private fun updateTimestampOverlays() {
        overlayHandles.forEach { h ->
            if (h.spec.type == "timestamp") {
                (h.renderer as? TextFilterRender)?.setText(
                    formatTimestamp(), 28f, Color.WHITE, Color.argb(140, 0, 0, 0)
                )
            }
        }
    }

    private fun formatTimestamp(): String =
        SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US).format(Date())

    private fun parseConfig(map: Map<String, Any?>): Config = Config(
        width = (map["width"] as? Number)?.toInt() ?: 1280,
        height = (map["height"] as? Number)?.toInt() ?: 720,
        fps = (map["fps"] as? Number)?.toInt() ?: 30,
        videoBitrate = (map["videoBitrate"] as? Number)?.toInt() ?: 2_500_000,
        audioBitrate = (map["audioBitrate"] as? Number)?.toInt() ?: 128_000,
        portrait = (map["orientation"] as? String ?: "portrait") == "portrait",
        keyframeIntervalSec = (map["keyframeInterval"] as? Number)?.toInt() ?: 2,
        adaptiveBitrate = map["adaptiveBitrate"] as? Boolean ?: true,
        source = map["source"] as? String ?: "back",
        audioSource = map["audioSource"] as? String ?: "mic",
        muted = map["muted"] as? Boolean ?: false,
    )

    private fun clientFor(index: Int): StreamBaseClient? {
        val s = stream ?: return null
        return if (s is MultiStream) {
            s.getStreamClient(MultiType.RTMP, index)
        } else {
            s.getStreamClient()
        }
    }

    private fun makeChecker(index: Int): ConnectChecker = object : ConnectChecker {
        override fun onConnectionStarted(url: String) {
            if (stopRequested) return
            updateConnState(index, "connecting", null)
        }

        override fun onConnectionSuccess() {
            if (stopRequested) return
            retryAttempts[index] = 0
            updateConnState(index, "connected", null)
        }

        override fun onConnectionFailed(reason: String) {
            if (stopRequested) return
            val client = clientFor(index)
            val attempt = retryAttempts[index]
            val delayMs = min(30_000L, 1_000L shl min(attempt, 5))
            retryAttempts[index] = attempt + 1
            val willRetry = client?.reTry(delayMs, reason) ?: false
            if (willRetry) {
                updateConnState(index, "reconnecting", reason, delayMs)
            } else {
                updateConnState(index, "failed", reason)
            }
        }

        override fun onDisconnect() {
            if (stopRequested) return
            updateConnState(index, "disconnected", null)
        }

        override fun onAuthError() {
            if (stopRequested) return
            updateConnState(index, "failed", "Authentication failed. Check the stream key.")
        }

        override fun onAuthSuccess() {
            // no-op
        }
    }

    private fun updateConnState(index: Int, state: String, reason: String?, retryInMs: Long? = null) {
        if (index !in destinations.indices) return
        connStates[index] = mapOf(
            "id" to destinations[index].id,
            "name" to destinations[index].name,
            "state" to state,
            "reason" to reason,
            "retryInMs" to retryInMs,
        )
        emit(mapOf("event" to "connection", "destination" to connStates[index], "destinations" to connStates))
        StreamService.updateNotification(context, state, destinations[index].name)
    }

    private val recordListener = RecordController.Listener { status ->
        when (status) {
            RecordController.Status.STOPPED -> {
                if (recordingActive) {
                    recordingActive = false
                    val durationMs = SystemClock.elapsedRealtime() - recordStartMs
                    val path = recordPath
                    recordPath = null
                    if (path != null) publishRecording(path, durationMs)
                }
            }
            RecordController.Status.STARTED, RecordController.Status.RECORDING -> {
                emit(mapOf("event" to "recording", "active" to true))
            }
            else -> Unit
        }
    }

    private fun publishRecording(path: String, durationMs: Long) {
        val file = File(path)
        if (!file.exists() || file.length() == 0L) {
            emit(mapOf("event" to "error", "message" to "Recording file was empty"))
            return
        }
        val ctx = context ?: return
        val name = "NorthernLive_${SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(Date())}.mp4"
        runCatching {
            val values = ContentValues().apply {
                put(MediaStore.Video.Media.DISPLAY_NAME, name)
                put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
                put(MediaStore.Video.Media.RELATIVE_PATH, "${Environment.DIRECTORY_MOVIES}/NorthernLive")
                put(MediaStore.Video.Media.IS_PENDING, 1)
                if (durationMs > 0) put(MediaStore.Video.Media.DURATION, durationMs.toInt())
            }
            val resolver = ctx.contentResolver
            val uri = resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("MediaStore insert failed")
            resolver.openOutputStream(uri)?.use { out ->
                file.inputStream().use { input -> input.copyTo(out) }
            } ?: throw IllegalStateException("MediaStore stream unavailable")
            values.clear()
            values.put(MediaStore.Video.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            val size = file.length()
            file.delete()
            emit(
                mapOf(
                    "event" to "recordingSaved",
                    "uri" to uri.toString(),
                    "name" to name,
                    "durationMs" to durationMs,
                    "sizeBytes" to size,
                )
            )
        }.onFailure { t ->
            Log.e(TAG, "publishRecording failed", t)
            emit(
                mapOf(
                    "event" to "recordingSaved",
                    "uri" to null,
                    "name" to file.name,
                    "path" to file.absolutePath,
                    "durationMs" to durationMs,
                    "sizeBytes" to file.length(),
                    "error" to t.message,
                )
            )
        }
        emit(mapOf("event" to "recording", "active" to false))
    }

    private fun tickStats() {
        val dt = 1.0
        var bytes = 0L
        var dropped = 0L
        var audioFrames = 0L
        for (i in destinations.indices) {
            val c = clientFor(i) ?: continue
            runCatching {
                bytes += c.getBytesSend()
                dropped += c.getDroppedVideoFrames()
                audioFrames += c.getSentAudioFrames()
            }
        }
        val deltaBytes = max(0L, bytes - lastBytesSent)
        val deltaDropped = max(0L, dropped - lastDropped)
        lastBytesSent = bytes
        lastDropped = dropped
        val measuredKbps = ((deltaBytes * 8.0) / 1000.0 / dt).toInt()

        // Adaptive bitrate: back off when the RTMP send queue is congested.
        val s = stream
        val cfg = config
        if (cfg != null && cfg.adaptiveBitrate && s != null && isLive) {
            val congested = runCatching { clientFor(0)?.hasCongestion(90f) ?: false }.getOrDefault(false)
            if (congested && currentVideoBitrate > (cfg.videoBitrate * 0.4).toInt()) {
                currentVideoBitrate = max((cfg.videoBitrate * 0.4).toInt(), (currentVideoBitrate * 0.85).toInt())
                runCatching { s.setVideoBitrateOnFly(currentVideoBitrate) }
                emit(mapOf("event" to "bitrateAdjusted", "videoBitrate" to currentVideoBitrate))
            } else if (!congested && currentVideoBitrate < cfg.videoBitrate) {
                val next = min(cfg.videoBitrate, (currentVideoBitrate * 1.1).toInt() + 1)
                if (next != currentVideoBitrate) {
                    currentVideoBitrate = next
                    runCatching { s.setVideoBitrateOnFly(currentVideoBitrate) }
                }
            }
        }

        val now = SystemClock.elapsedRealtime()
        emit(
            mapOf(
                "event" to "stats",
                "durationMs" to (now - startTimeMs),
                "bitrateKbps" to measuredKbps,
                "videoBitrateKbps" to currentVideoBitrate / 1000,
                "audioBitrateKbps" to currentAudioBitrate / 1000,
                "fps" to currentFps,
                "droppedFrames" to deltaDropped,
                "totalDroppedFrames" to dropped,
                "bytesSent" to bytes,
                "recording" to recordingActive,
                "destinations" to connStates,
            )
        )

        // Health warnings every few seconds.
        if (now - lastWarnAt > 5000L) {
            lastWarnAt = now
            checkWarnings()
        }
    }

    private fun checkWarnings() {
        val ctx = context ?: return
        runCatching {
            val bm = ctx.getSystemService(Context.BATTERY_SERVICE) as BatteryManager
            val level = bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
            if (level in 0..15) {
                emit(
                    mapOf(
                        "event" to "warning",
                        "kind" to "battery",
                        "message" to "Battery is at $level%. Streaming may stop soon.",
                    )
                )
            }
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            runCatching {
                val pm = ctx.getSystemService(Context.POWER_SERVICE) as PowerManager
                val thermal = pm.currentThermalStatus
                if (thermal >= PowerManager.THERMAL_STATUS_MODERATE) {
                    val label = when {
                        thermal >= PowerManager.THERMAL_STATUS_SEVERE -> "severe"
                        thermal >= PowerManager.THERMAL_STATUS_MODERATE -> "moderate"
                        else -> "light"
                    }
                    emit(
                        mapOf(
                            "event" to "warning",
                            "kind" to "thermal",
                            "message" to "Device is getting warm (thermal status: $label). Video quality may drop.",
                        )
                    )
                }
            }
        }
    }

    private fun acquireWakeLock(ctx: Context) {
        runCatching {
            val pm = ctx.getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock?.let { if (it.isHeld) it.release() }
            val wl = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "NorthernLive:stream")
            wl.setReferenceCounted(false)
            wl.acquire(6 * 60 * 60 * 1000L)
            wakeLock = wl
        }
    }

    fun isLiveNow(): Boolean = isLive

    private fun emit(map: Map<String, Any?>) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            eventSink?.invoke(map)
        } else {
            handler.post { eventSink?.invoke(map) }
        }
    }

    /** Used by the notification stop action. */
    fun stopFromNotification(ctx: Context) {
        handler.post {
            stopStream()
            StreamService.stop(ctx)
        }
    }
}
