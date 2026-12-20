package PKG

import android.app.Activity
import android.content.Context
import android.graphics.Color
import android.graphics.Rect
import android.media.MediaFormat
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.SurfaceView
import android.view.View
import android.view.ViewOutlineProvider
import android.widget.FrameLayout
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.common.Tracks
import androidx.media3.common.VideoSize
import androidx.media3.common.text.CueGroup
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.DecoderReuseEvaluation
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.video.VideoFrameMetadataListener
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.exoplayer.trackselection.DefaultTrackSelector
import androidx.media3.extractor.DefaultExtractorsFactory
import androidx.media3.extractor.ts.DefaultTsPayloadReaderFactory
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

// TIVIMATE_NATIVE_FIT_V2
// Saf Android FrameLayout + SurfaceView (ek Gradle bagimliligi yok, media3-ui gerekmez)
// - Donanim SurfaceView, HDR, AFR ve tunneling korunur
// - cover ve zoom olcegi scaleX/scaleY + clipBounds ile uygulanir
//   (SurfaceView yeniden boyutlandirilmadigi icin tunneled oynatmada siyah kare olusmaz)
class ExoAspectFrame(ctx: Context) : FrameLayout(ctx) {
    val sv = SurfaceView(ctx)
    private val cover = View(ctx)
    private var videoW = 0
    private var videoH = 0
    private var mode = "fit" // fit | cover | fill
    private var zoom = 1.0f
    private var forcedAr = 0.0f // 0 = dogal oran

    init {
        setBackgroundColor(Color.BLACK)
        clipChildren = true
        clipToPadding = true
        outlineProvider = ViewOutlineProvider.BACKGROUND
        clipToOutline = true
        addView(
            sv,
            LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT, Gravity.CENTER)
        )
        cover.setBackgroundColor(Color.BLACK)
        addView(
            cover,
            LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT)
        )
    }

    fun setHasFrame(has: Boolean) {
        cover.visibility = if (has) View.GONE else View.VISIBLE
    }

    fun setVideoSize(w: Int, h: Int) {
        if (w > 0 && h > 0 && (w != videoW || h != videoH)) {
            videoW = w
            videoH = h
            requestLayout()
            applyScale()
        }
    }

    fun setDisplay(m: String, z: Float, ar: Float) {
        val nm = if (m == "cover" || m == "fill") m else "fit"
        val nz = z.coerceIn(0.5f, 3.0f)
        val na = if (ar > 0f) ar else 0f
        if (nm == mode && nz == zoom && na == forcedAr) return
        val needLayout = (nm == "fill") != (mode == "fill") || na != forcedAr
        mode = nm
        zoom = nz
        forcedAr = na
        if (needLayout) requestLayout()
        applyScale()
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val cw = MeasureSpec.getSize(widthMeasureSpec)
        val ch = MeasureSpec.getSize(heightMeasureSpec)
        setMeasuredDimension(cw, ch)
        if (cw <= 0 || ch <= 0) {
            sv.measure(
                MeasureSpec.makeMeasureSpec(0, MeasureSpec.EXACTLY),
                MeasureSpec.makeMeasureSpec(0, MeasureSpec.EXACTLY)
            )
            return
        }
        var vw = cw
        var vh = ch
        if (mode != "fill") {
            val targetAr = when {
                forcedAr > 0f -> forcedAr
                videoW > 0 && videoH > 0 -> videoW.toFloat() / videoH.toFloat()
                else -> cw.toFloat() / ch.toFloat()
            }
            val containerAr = cw.toFloat() / ch.toFloat()
            // fit ve cover icin SurfaceView konteyner icinde tam orantili tutulur;
            // cover carpani applyScale() icinde scaleX/scaleY + clipBounds ile uygulanir.
            if (containerAr > targetAr) {
                vh = ch
                vw = Math.round(ch * targetAr)
            } else {
                vw = cw
                vh = Math.round(cw / targetAr)
            }
        }
        sv.measure(
            MeasureSpec.makeMeasureSpec(vw.coerceAtLeast(1), MeasureSpec.EXACTLY),
            MeasureSpec.makeMeasureSpec(vh.coerceAtLeast(1), MeasureSpec.EXACTLY)
        )
    }

    override fun onLayout(changed: Boolean, left: Int, top: Int, right: Int, bottom: Int) {
        val cw = right - left
        val ch = bottom - top
        val vw = sv.measuredWidth
        val vh = sv.measuredHeight
        val l = (cw - vw) / 2
        val t = (ch - vh) / 2
        sv.layout(l, t, l + vw, t + vh)
        applyScale()
    }

    private fun applyScale() {
        val cw = width
        val ch = height
        val vw = sv.width
        val vh = sv.height
        if (cw <= 0 || ch <= 0 || vw <= 0 || vh <= 0) return

        val coverScale = if (mode == "cover") {
            Math.max(cw.toFloat() / vw.toFloat(), ch.toFloat() / vh.toFloat())
        } else {
            1.0f
        }
        val totalScale = (coverScale * zoom).coerceIn(0.5f, 4.0f)
        sv.pivotX = vw / 2f
        sv.pivotY = vh / 2f
        sv.scaleX = totalScale
        sv.scaleY = totalScale

        if (totalScale > 1.001f || vw > cw || vh > ch) {
            val halfW = cw / (2.0 * totalScale)
            val halfH = ch / (2.0 * totalScale)
            val cl = Math.max(0, Math.ceil(vw / 2.0 - halfW).toInt())
            val ct = Math.max(0, Math.ceil(vh / 2.0 - halfH).toInt())
            val cr = Math.min(vw, Math.floor(vw / 2.0 + halfW).toInt())
            val cb = Math.min(vh, Math.floor(vh / 2.0 + halfH).toInt())
            if (cl == 0 && ct == 0 && cr == vw && cb == vh) {
                sv.clipBounds = null
            } else if (cr > cl && cb > ct) {
                sv.clipBounds = Rect(cl, ct, cr, cb)
            }
        } else {
            sv.clipBounds = null
        }
    }
}

@androidx.annotation.OptIn(androidx.media3.common.util.UnstableApi::class)
class ExoHolder(
    val id: Int,
    ctx: Context,
    val live: Boolean,
    tunnel: Boolean,
    val sink: (Map<String, Any?>) -> Unit
) {
    private val h = Handler(Looper.getMainLooper())
    private val views = ArrayList<ExoPlatformView>()
    private val audioGroups = ArrayList<Tracks.Group>()
    private val textGroups = ArrayList<Tracks.Group>()
    private val ts = DefaultTrackSelector(ctx)
    val p: ExoPlayer
    private var released = false
    private var wantPlay = false
    private var retryRun: Runnable? = null
    private var retries = 0
    private var lastUrl: String? = null
    private var videoW = 0
    private var videoH = 0
    private var mode = "fit"
    private var zoom = 1.0f
    private var forcedAr = 0.0f

    private val tick = object : Runnable {
        override fun run() {
            if (released) return
            if (!ExoPlugin.appPaused) sendPos()
            h.postDelayed(this, 300)
        }
    }

    @Volatile private var lastFps = 0f
    @Volatile private var fpsGen = 0
    private val vfm = object : VideoFrameMetadataListener {
        private var localGen = -1
        private var localLastPts = -1L
        private val localDeltas = LongArray(16)
        private var localCount = 0
        private var localIdx = 0

        override fun onVideoFrameAboutToBeRendered(
            presentationTimeUs: Long,
            releaseTimeNs: Long,
            format: Format,
            mediaFormat: MediaFormat?
        ) {
            if (released) return
            try {
                val g = fpsGen
                if (g != localGen) {
                    localGen = g
                    localLastPts = -1L
                    localCount = 0
                    localIdx = 0
                }
                var f = format.frameRate
                if (f <= 0f && mediaFormat != null && mediaFormat.containsKey(MediaFormat.KEY_FRAME_RATE)) {
                    f = try {
                        mediaFormat.getFloat(MediaFormat.KEY_FRAME_RATE)
                    } catch (e: Exception) {
                        try {
                            mediaFormat.getInteger(MediaFormat.KEY_FRAME_RATE).toFloat()
                        } catch (e2: Exception) {
                            0f
                        }
                    }
                }
                if (f >= 10f && f <= 125f) {
                    if (lastFps <= 0f || Math.abs(f - lastFps) >= 0.4f) {
                        val vf = f
                        h.post { emitFps(vf) }
                    }
                    return
                }
                val prev = localLastPts
                localLastPts = presentationTimeUs
                if (prev >= 0L) {
                    val d = presentationTimeUs - prev
                    if (d in 7000L..100000L) {
                        localDeltas[localIdx] = d
                        localIdx = (localIdx + 1) % localDeltas.size
                        if (localCount < localDeltas.size) localCount++
                        if (localCount >= 12 && (lastFps <= 0f || localIdx == 0)) {
                            val copy = localDeltas.copyOf(localCount)
                            copy.sort()
                            val med = copy[copy.size / 2]
                            if (med > 0L) {
                                val est = 1_000_000f / med.toFloat()
                                h.post { emitFps(est) }
                            }
                        }
                    } else if (d < 0L || d > 200000L) {
                        localCount = 0
                        localIdx = 0
                    }
                }
            } catch (e: Exception) {}
        }
    }

    private fun resetFps() {
        lastFps = 0f
        fpsGen++
    }

    private fun emitFps(raw: Float) {
        if (released || raw.isNaN() || raw.isInfinite() || raw < 10f || raw > 125f) return
        if (lastFps > 0f && Math.abs(raw - lastFps) < 0.4f) return
        lastFps = raw
        if (!live) ExoPlugin.afr(raw)
        send(mapOf("k" to "fps", "v" to raw.toDouble()))
    }

    init {
        ts.setParameters(
            ts.buildUponParameters()
                .setTunnelingEnabled(tunnel)
                .setPreferredAudioLanguage("tr")
                .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true)
                .build()
        )
        val rf = DefaultRenderersFactory(ctx)
            .setEnableDecoderFallback(true)
            .forceEnableMediaCodecAsynchronousQueueing()
            .setExtensionRendererMode(DefaultRenderersFactory.EXTENSION_RENDERER_MODE_OFF)
        val http = DefaultHttpDataSource.Factory()
            .setUserAgent("VLC/3.0.20 LibVLC/3.0.20")
            .setAllowCrossProtocolRedirects(true)
            .setConnectTimeoutMs(15000)
            .setReadTimeoutMs(20000)
        val ef = DefaultExtractorsFactory().setTsExtractorFlags(
            DefaultTsPayloadReaderFactory.FLAG_ALLOW_NON_IDR_KEYFRAMES or
                DefaultTsPayloadReaderFactory.FLAG_DETECT_ACCESS_UNITS
        )
        val msf = DefaultMediaSourceFactory(ctx, ef).setDataSourceFactory(http)
        val lc = if (live) {
            DefaultLoadControl.Builder().setBufferDurationsMs(8000, 30000, 1000, 3000).build()
        } else {
            DefaultLoadControl.Builder().setBufferDurationsMs(20000, 60000, 2000, 4000)
                .setPrioritizeTimeOverSizeThresholds(true).build()
        }
        p = ExoPlayer.Builder(ctx, rf)
            .setMediaSourceFactory(msf)
            .setTrackSelector(ts)
            .setLoadControl(lc)
            .build()
        p.setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(C.USAGE_MEDIA)
                .setContentType(C.AUDIO_CONTENT_TYPE_MOVIE)
                .build(),
            true
        )
        try { p.setVideoFrameMetadataListener(vfm) } catch (e: Exception) {}
        p.addAnalyticsListener(object : AnalyticsListener {
            override fun onVideoInputFormatChanged(
                eventTime: AnalyticsListener.EventTime,
                format: Format,
                decoderReuseEvaluation: DecoderReuseEvaluation?
            ) {
                if (format.frameRate > 0f) emitFps(format.frameRate)
            }
        })
        p.addListener(object : Player.Listener {
            override fun onPlaybackStateChanged(state: Int) {
                send(mapOf("k" to "buf", "v" to (state == Player.STATE_BUFFERING)))
                if (state == Player.STATE_READY) {
                    retries = 0
                    sendPos()
                    p.videoFormat?.frameRate?.let { if (it > 0f) emitFps(it) }
                }
                if (state == Player.STATE_ENDED) send(mapOf("k" to "end"))
            }

            override fun onRenderedFirstFrame() {
                hasFirstFrame = true
                for (pv in views) pv.setHasFrame(true)
                p.videoFormat?.frameRate?.let { if (it > 0f) emitFps(it) }
            }

            override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) {
                send(mapOf("k" to "play", "v" to playWhenReady))
            }

            override fun onVideoSizeChanged(v: VideoSize) {
                val w = (v.width * v.pixelWidthHeightRatio).toInt()
                val vh = v.height
                if (w > 0 && vh > 0) {
                    videoW = w
                    videoH = vh
                    for (pv in views) pv.updateVideoSize(w, vh)
                }
                send(mapOf("k" to "size", "w" to w, "h" to vh))
            }

            override fun onTracksChanged(t: Tracks) {
                sendTracks(t)
                var videoFps = 0f
                for (g in t.groups) {
                    if (g.type != C.TRACK_TYPE_VIDEO) continue
                    for (i in 0 until g.length) {
                        if (g.isTrackSelected(i)) {
                            val fr = g.getTrackFormat(i).frameRate
                            if (fr > 0f) videoFps = fr
                        }
                    }
                }
                if (videoFps > 0f) emitFps(videoFps)
            }

            override fun onCues(cueGroup: CueGroup) {
                val s = cueGroup.cues.mapNotNull { it.text?.toString() }.joinToString("\n")
                send(mapOf("k" to "cue", "t" to s))
            }

            override fun onPlayerError(error: PlaybackException) {
                send(mapOf("k" to "err", "m" to error.errorCodeName))
                cancelRetry()
                if (retries < 6 && lastUrl != null && !released && wantPlay && !ExoPlugin.appPaused) {
                    retries++
                    val r = Runnable {
                        retryRun = null
                        if (!released && wantPlay && !ExoPlugin.appPaused) {
                            p.prepare()
                            p.playWhenReady = true
                        }
                    }
                    retryRun = r
                    h.postDelayed(r, 1500)
                }
            }
        })
        h.postDelayed(tick, 300)
    }

    private fun send(m: Map<String, Any?>) {
        if (released) return
        val mm = HashMap<String, Any?>(m)
        mm["id"] = id
        sink(mm)
    }

    private fun sendPos() {
        val d = p.duration
        send(
            mapOf(
                "k" to "pos",
                "p" to p.currentPosition,
                "d" to (if (d == C.TIME_UNSET) 0L else d)
            )
        )
    }

    private fun sendTracks(t: Tracks) {
        audioGroups.clear()
        textGroups.clear()
        val a = ArrayList<Map<String, Any?>>()
        val s = ArrayList<Map<String, Any?>>()
        for (g in t.groups) {
            if (g.type == C.TRACK_TYPE_AUDIO) {
                val gi = audioGroups.size
                audioGroups.add(g)
                for (i in 0 until g.length) {
                    val f = g.getTrackFormat(i)
                    val base = f.label ?: f.language?.uppercase() ?: "Ses ${a.size + 1}"
                    val ch = if (f.channelCount > 0) " ${f.channelCount}ch" else ""
                    a.add(mapOf("id" to "a${gi}_$i", "title" to base + ch, "lang" to f.language))
                }
            } else if (g.type == C.TRACK_TYPE_TEXT) {
                val gi = textGroups.size
                textGroups.add(g)
                for (i in 0 until g.length) {
                    val f = g.getTrackFormat(i)
                    val base = f.label ?: f.language?.uppercase() ?: "Altyazı ${s.size + 1}"
                    s.add(mapOf("id" to "s${gi}_$i", "title" to base, "lang" to f.language))
                }
            }
        }
        send(mapOf("k" to "tracks", "audio" to a, "sub" to s))
    }

    private var hasFirstFrame = false

    fun attach(pv: ExoPlatformView) {
        views.add(pv)
        hasFirstFrame = false
        pv.setHasFrame(false)
        if (videoW > 0 && videoH > 0) pv.updateVideoSize(videoW, videoH)
        if (!pv.preview) pv.updateDisplay(mode, zoom, forcedAr)
        p.setVideoSurfaceView(pv.surface)
    }

    fun detach(pv: ExoPlatformView) {
        val wasTop = views.isNotEmpty() && views[views.size - 1] === pv
        pv.setHasFrame(false)
        views.remove(pv)
        if (wasTop) {
            if (views.isNotEmpty()) p.setVideoSurfaceView(views[views.size - 1].surface)
            else p.clearVideoSurfaceView(pv.surface)
        }
    }

    fun setDisplay(m: String, z: Float, a: Float) {
        mode = if (m == "cover" || m == "fill") m else "fit"
        zoom = z.coerceIn(0.5f, 3.0f)
        forcedAr = if (a > 0f) a else 0f
        for (pv in views) {
            if (!pv.preview) pv.updateDisplay(mode, zoom, forcedAr)
        }
    }

    private fun cancelRetry() {
        retryRun?.let { h.removeCallbacks(it) }
        retryRun = null
    }
    fun open(url: String, startMs: Long, play: Boolean) {
        if (released) return
        hasFirstFrame = false
        resetFps()
        for (pv in views) pv.setHasFrame(false)
        cancelRetry()
        lastUrl = url
        retries = 0
        wantPlay = play
        val shouldPlay = play && !ExoPlugin.appPaused
        if (shouldPlay) ExoPlugin.pauseOthers(id)
        p.setMediaItem(MediaItem.fromUri(url), if (startMs > 0) startMs else C.TIME_UNSET)
        p.prepare()
        p.playWhenReady = shouldPlay
    }
    fun play() {
        if (released) return
        wantPlay = true
        if (ExoPlugin.appPaused) return
        ExoPlugin.pauseOthers(id)
        if (p.playbackState == Player.STATE_IDLE && lastUrl != null) {
            p.setMediaItem(MediaItem.fromUri(lastUrl!!))
            p.prepare()
        }
        p.playWhenReady = true
    }
    fun pause() {
        wantPlay = false
        cancelRetry()
        if (released) return
        p.playWhenReady = false
    }
    fun stop() {
        wantPlay = false
        cancelRetry()
        if (released) return
        try {
            p.playWhenReady = false
            p.stop()
        } catch (e: Exception) {}
    }
    fun seek(ms: Long) { p.seekTo(ms) }
    fun rate(r: Float) { p.playbackParameters = PlaybackParameters(r) }

    fun audio(tid: String) {
        val b = p.trackSelectionParameters.buildUpon()
        if (tid == "no") {
            b.setTrackTypeDisabled(C.TRACK_TYPE_AUDIO, true)
        } else if (tid == "auto") {
            b.setTrackTypeDisabled(C.TRACK_TYPE_AUDIO, false).clearOverridesOfType(C.TRACK_TYPE_AUDIO)
        } else {
            val pr = tid.removePrefix("a").split("_")
            val g = audioGroups.getOrNull(pr[0].toInt()) ?: return
            b.setTrackTypeDisabled(C.TRACK_TYPE_AUDIO, false)
                .setOverrideForType(TrackSelectionOverride(g.mediaTrackGroup, pr[1].toInt()))
        }
        p.setTrackSelectionParameters(b.build())
    }

    fun sub(tid: String) {
        val b = p.trackSelectionParameters.buildUpon()
        if (tid == "no") {
            b.setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true)
        } else if (tid == "auto") {
            b.setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false).clearOverridesOfType(C.TRACK_TYPE_TEXT)
        } else {
            val pr = tid.removePrefix("s").split("_")
            val g = textGroups.getOrNull(pr[0].toInt()) ?: return
            b.setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
                .setOverrideForType(TrackSelectionOverride(g.mediaTrackGroup, pr[1].toInt()))
        }
        p.setTrackSelectionParameters(b.build())
    }

    fun release() {
        if (released) return
        released = true
        wantPlay = false
        cancelRetry()
        h.removeCallbacksAndMessages(null)
        try { p.playWhenReady = false } catch (e: Exception) {}
        try { p.stop() } catch (e: Exception) {}
        try { p.clearVideoFrameMetadataListener(vfm) } catch (e: Exception) {}
        try { p.clearVideoSurface() } catch (e: Exception) {}
        hasFirstFrame = false
        for (pv in views) pv.setHasFrame(false)
        views.clear()
        try { p.release() } catch (e: Exception) {}
    }
}

object ExoPlugin {
    val holders = HashMap<Int, ExoHolder>()
    val pending = HashMap<Int, ArrayList<ExoPlatformView>>()
    var appCtx: Context? = null
    var activity: Activity? = null
    @Volatile var appPaused = false
    private var boundEngine: FlutterEngine? = null
    fun onForeground() {
        appPaused = false
    }
    fun pauseAll() {
        appPaused = true
        for (h in holders.values.toList()) h.pause()
    }
    fun pauseOthers(activeId: Int) {
        for ((k, h) in holders.toList()) {
            if (k == activeId) continue
            if (h.live) h.stop() else h.pause()
        }
    }
    fun releaseAll() {
        val list = holders.values.toList()
        holders.clear()
        pending.clear()
        for (h in list) h.release()
    }
    fun releaseFor(act: Activity) {
        if (activity === act) {
            releaseAll()
            activity = null
            boundEngine = null
        }
    }

    // Kare hizi eslestirme: ekran modunu videonun kare hizinin kati olan moda alir
    fun afr(fps: Float) {
        val act = activity ?: return
        if (Build.VERSION.SDK_INT < 23 || fps <= 0f) return
        act.runOnUiThread {
            try {
                val d = if (Build.VERSION.SDK_INT >= 30) act.display else act.windowManager.defaultDisplay
                if (d != null) {
                    val cur = d.mode
                    var best: android.view.Display.Mode? = null
                    var bestScore = 1e9f
                    for (m in d.supportedModes) {
                        if (m.physicalWidth != cur.physicalWidth || m.physicalHeight != cur.physicalHeight) continue
                        val r = m.refreshRate
                        val mult = Math.round(r / fps)
                        if (mult < 1) continue
                        val err = Math.abs(r - fps * mult)
                        if (err > 0.5f) continue
                        val score = err * 10f + mult
                        if (score < bestScore) {
                            bestScore = score
                            best = m
                        }
                    }
                    if (best != null && best.modeId != cur.modeId) {
                        val lp = act.window.attributes
                        lp.preferredDisplayModeId = best.modeId
                        act.window.attributes = lp
                    }
                }
            } catch (e: Exception) {
            }
        }
    }

    fun register(engine: FlutterEngine, ctx: Context, act: Activity?) {
        if (boundEngine != null && boundEngine !== engine) releaseAll()
        boundEngine = engine
        appPaused = false
        appCtx = ctx
        activity = act
        val ch = MethodChannel(engine.dartExecutor.binaryMessenger, "emretv/exo")
        ch.setMethodCallHandler { call, result ->
            try {
                handle(ch, ctx, call)
                result.success(null)
            } catch (e: Exception) {
                result.error("exo", e.message, null)
            }
        }
        engine.platformViewsController.registry.registerViewFactory("emretv/exoview", ExoViewFactory())
    }

    private fun num(call: MethodCall, k: String): Long =
        (call.argument<Number>(k))?.toLong() ?: 0L

    private fun handle(ch: MethodChannel, ctx: Context, call: MethodCall) {
        val id = num(call, "id").toInt()
        if (call.method == "create") {
            val live = call.argument<Boolean>("live") ?: false
            val tunnel = call.argument<Boolean>("tunnel") ?: false
            holders.remove(id)?.release()
            val hd = ExoHolder(id, ctx, live, tunnel) { m -> try { ch.invokeMethod("ev", m) } catch (e: Exception) {} }
            holders[id] = hd
            pending.remove(id)?.forEach { hd.attach(it) }
            return
        }
        val hd = holders[id] ?: return
        when (call.method) {
            "open" -> hd.open(
                call.argument<String>("url") ?: "",
                num(call, "start"),
                call.argument<Boolean>("play") ?: true
            )
            "play" -> hd.play()
            "pause" -> hd.pause()
            "stop" -> hd.stop()
            "seek" -> hd.seek(num(call, "ms"))
            "rate" -> hd.rate((call.argument<Number>("r") ?: 1.0).toFloat())
            "fit" -> hd.setDisplay(
                call.argument<String>("mode") ?: "fit",
                (call.argument<Number>("zoom") ?: 1.0).toFloat(),
                (call.argument<Number>("ar") ?: 0.0).toFloat()
            )
            "reconnect" -> Unit
            "audio" -> hd.audio(call.argument<String>("tid") ?: "auto")
            "sub" -> hd.sub(call.argument<String>("tid") ?: "no")
            "dispose" -> {
                holders.remove(id)
                hd.release()
            }
        }
    }
}

class ExoViewFactory : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context?, viewId: Int, args: Any?): PlatformView {
        val map = args as? Map<*, *>
        val id = (map?.get("id") as? Number)?.toInt() ?: -1
        val preview = (map?.get("preview") as? Boolean) ?: false
        return ExoPlatformView(context ?: ExoPlugin.appCtx!!, id, preview)
    }
}

class ExoPlatformView(ctx: Context, private val pid: Int, val preview: Boolean) : PlatformView {
    private val frame = ExoAspectFrame(ctx)
    val surface: SurfaceView get() = frame.sv

    init {
        val h = ExoPlugin.holders[pid]
        if (h != null) h.attach(this)
        else ExoPlugin.pending.getOrPut(pid) { ArrayList() }.add(this)
    }

    fun updateVideoSize(w: Int, h: Int) = frame.setVideoSize(w, h)
    fun updateDisplay(m: String, z: Float, a: Float) = frame.setDisplay(m, z, a)
    fun setHasFrame(has: Boolean) = frame.setHasFrame(has)

    override fun getView(): View = frame

    override fun dispose() {
        val h = ExoPlugin.holders[pid]
        if (h != null) h.detach(this) else ExoPlugin.pending[pid]?.remove(this)
    }
}
