package PKG

import android.app.Activity
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.SurfaceView
import android.view.View
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.common.Tracks
import androidx.media3.common.VideoSize
import androidx.media3.common.text.CueGroup
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.DefaultLoadControl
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

@androidx.annotation.OptIn(androidx.media3.common.util.UnstableApi::class)
class ExoHolder(
    val id: Int,
    ctx: Context,
    val live: Boolean,
    tunnel: Boolean,
    val sink: (Map<String, Any?>) -> Unit
) {
    private val h = Handler(Looper.getMainLooper())
    private val views = ArrayList<SurfaceView>()
    private val audioGroups = ArrayList<Tracks.Group>()
    private val textGroups = ArrayList<Tracks.Group>()
    private val ts = DefaultTrackSelector(ctx)
    val p: ExoPlayer
    private var released = false
    private var retries = 0
    private var lastUrl: String? = null

    private val tick = object : Runnable {
        override fun run() {
            if (released) return
            sendPos()
            h.postDelayed(this, 300)
        }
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
            false
        )
        p.addListener(object : Player.Listener {
            override fun onPlaybackStateChanged(state: Int) {
                send(mapOf("k" to "buf", "v" to (state == Player.STATE_BUFFERING)))
                if (state == Player.STATE_READY) {
                    retries = 0
                    sendPos()
                }
                if (state == Player.STATE_ENDED) send(mapOf("k" to "end"))
            }

            override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) {
                send(mapOf("k" to "play", "v" to playWhenReady))
            }

            override fun onVideoSizeChanged(v: VideoSize) {
                val w = (v.width * v.pixelWidthHeightRatio).toInt()
                send(mapOf("k" to "size", "w" to w, "h" to v.height))
            }

            override fun onTracksChanged(t: Tracks) {
                sendTracks(t)
                if (!live) {
                    for (g in t.groups) {
                        if (g.type != C.TRACK_TYPE_VIDEO) continue
                        for (i in 0 until g.length) {
                            if (g.isTrackSelected(i)) {
                                val fr = g.getTrackFormat(i).frameRate
                                if (fr > 0f) ExoPlugin.afr(fr)
                            }
                        }
                    }
                }
            }

            override fun onCues(cueGroup: CueGroup) {
                val s = cueGroup.cues.mapNotNull { it.text?.toString() }.joinToString("\n")
                send(mapOf("k" to "cue", "t" to s))
            }

            override fun onPlayerError(error: PlaybackException) {
                send(mapOf("k" to "err", "m" to error.errorCodeName))
                if (retries < 6 && lastUrl != null && !released) {
                    retries++
                    h.postDelayed({
                        if (!released) {
                            p.prepare()
                            p.playWhenReady = true
                        }
                    }, 1500)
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

    fun attach(v: SurfaceView) {
        views.add(v)
        p.setVideoSurfaceView(v)
    }

    fun detach(v: SurfaceView) {
        val wasTop = views.isNotEmpty() && views[views.size - 1] === v
        views.remove(v)
        if (wasTop) {
            if (views.isNotEmpty()) p.setVideoSurfaceView(views[views.size - 1])
            else p.clearVideoSurfaceView(v)
        }
    }

    fun open(url: String, startMs: Long, play: Boolean) {
        lastUrl = url
        retries = 0
        p.setMediaItem(MediaItem.fromUri(url), if (startMs > 0) startMs else C.TIME_UNSET)
        p.prepare()
        p.playWhenReady = play
    }

    fun play() { p.playWhenReady = true }
    fun pause() { p.playWhenReady = false }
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
        released = true
        h.removeCallbacksAndMessages(null)
        try { p.release() } catch (e: Exception) {}
    }
}

object ExoPlugin {
    val holders = HashMap<Int, ExoHolder>()
    val pending = HashMap<Int, ArrayList<SurfaceView>>()
    var appCtx: Context? = null
    var activity: Activity? = null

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
    private val main = Handler(Looper.getMainLooper())

    fun register(engine: FlutterEngine, ctx: Context, act: Activity?) {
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
            val hd = ExoHolder(id, ctx, live, tunnel) { m -> ch.invokeMethod("ev", m) }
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
            "seek" -> hd.seek(num(call, "ms"))
            "rate" -> hd.rate((call.argument<Number>("r") ?: 1.0).toFloat())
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
        val id = ((args as? Map<*, *>)?.get("id") as? Number)?.toInt() ?: -1
        return ExoPlatformView(context ?: ExoPlugin.appCtx!!, id)
    }
}

class ExoPlatformView(ctx: Context, private val pid: Int) : PlatformView {
    private val sv = SurfaceView(ctx)

    init {
        val h = ExoPlugin.holders[pid]
        if (h != null) h.attach(sv)
        else ExoPlugin.pending.getOrPut(pid) { ArrayList() }.add(sv)
    }

    override fun getView(): View = sv

    override fun dispose() {
        val h = ExoPlugin.holders[pid]
        if (h != null) h.detach(sv) else ExoPlugin.pending[pid]?.remove(sv)
    }
}
