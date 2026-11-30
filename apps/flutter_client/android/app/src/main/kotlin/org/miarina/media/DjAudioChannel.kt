package org.miarina.media

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteOrder
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sinh
import kotlin.math.sqrt
import kotlin.math.tan

/**
 * DJ familial on Android (prototype, lot DJ-L06): two ExoPlayers mixed by
 * Android, one audio focus for the whole session (neither player takes it
 * on its own, or each would pause the other), headphones unplugged and
 * focus loss pause both decks. And the analysis decode: MediaExtractor +
 * MediaCodec (content and file paths alike), reduced to what FFmpeg gives
 * the Windows analyser: RMS per 10 ms of the whole signal and of three bands,
 * plus the integrated loudness (BS.1770) and the sample peak.
 */
class DjAudioChannel(
  private val context: Context,
  messenger: BinaryMessenger,
  /** Keeps the screen on (true) or lets it sleep: the activity's window. */
  private val keepScreenOn: (Boolean) -> Unit = {},
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

  private val methods = MethodChannel(messenger, "org.miarina.media/dj")
  private val events = EventChannel(messenger, "org.miarina.media/dj/events")
  private val main = Handler(Looper.getMainLooper())
  private var sink: EventChannel.EventSink? = null
  private val decks = arrayOfNulls<ExoPlayer>(2)
  private val sources = arrayOfNulls<String>(2)
  private val volumes = doubleArrayOf(1.0, 1.0)
  private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
  private var focus: AudioFocusRequest? = null
  private var noisyRegistered = false
  private val analysis = Executors.newSingleThreadExecutor()
  /** Cancel flag of the analysis asked last: a late cancel never reaches
   *  the next one, and a cancelled one never runs on. */
  @Volatile private var job = AtomicBoolean(false)
  private var disposed = false

  init {
    methods.setMethodCallHandler(this)
    events.setStreamHandler(this)
  }

  override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
    sink = events
  }

  override fun onCancel(arguments: Any?) {
    sink = null
  }

  private val ticker = object : Runnable {
    override fun run() {
      for (i in 0..1) push(i)
      if (decks.any { it?.isPlaying == true }) main.postDelayed(this, 100)
    }
  }

  private fun deck(i: Int): ExoPlayer = decks[i] ?: ExoPlayer.Builder(context)
    .setAudioAttributes(
      AudioAttributes.Builder()
        .setUsage(C.USAGE_MEDIA)
        .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC)
        .build(),
      false,
    )
    .setHandleAudioBecomingNoisy(false)
    .build()
    .also { p ->
      p.addListener(object : Player.Listener {
        override fun onEvents(player: Player, events: Player.Events) {
          push(i)
          if (player.isPlaying) {
            main.removeCallbacks(ticker)
            main.postDelayed(ticker, 100)
          }
        }
      })
      decks[i] = p
    }

  private fun push(i: Int) {
    val p = decks[i] ?: return
    val error = p.playerError
    val status = when {
      error != null -> "error"
      p.playbackState == Player.STATE_ENDED -> "ended"
      p.isPlaying -> "playing"
      p.playbackState == Player.STATE_BUFFERING && p.playWhenReady -> "loading"
      sources[i] == null -> "idle"
      else -> "paused"
    }
    val duration = p.duration.let { if (it == C.TIME_UNSET) 0L else it }
    sink?.success(
      mapOf(
        "type" to "deck",
        "deck" to i,
        "status" to status,
        "item" to sources[i],
        "positionMs" to p.currentPosition,
        "durationMs" to duration,
        "volume" to volumes[i],
        "speed" to p.playbackParameters.speed.toDouble(),
        "error" to error?.let { mapOf("message" to (it.message ?: it.errorCodeName)) },
      ),
    )
  }

  private fun event(type: String, extra: Map<String, Any?> = emptyMap()) {
    sink?.success(mapOf("type" to type) + extra)
  }

  // ── Audio focus and headphones: the session as a whole ────────────────

  private val focusListener = AudioManager.OnAudioFocusChangeListener { change ->
    main.post {
      when (change) {
        // A short sound that only asks to duck (a notification): Android
        // lowers the mix by itself; the party goes on.
        AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> Unit
        AudioManager.AUDIOFOCUS_LOSS,
        AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {
          // A call, an alarm, another app: both decks stop; resuming is the
          // user's choice (no stale transition restarts by itself).
          decks.forEach { it?.pause() }
          event("focusLost", mapOf("transient" to (change != AudioManager.AUDIOFOCUS_LOSS)))
        }
        AudioManager.AUDIOFOCUS_GAIN -> event("focusGained")
      }
    }
  }

  private val noisy = object : BroadcastReceiver() {
    override fun onReceive(c: Context?, intent: Intent?) {
      if (intent?.action == AudioManager.ACTION_AUDIO_BECOMING_NOISY) {
        decks.forEach { it?.pause() }
        event("noisy")
      }
    }
  }

  private fun claim(): Boolean {
    if (!noisyRegistered) {
      val filter = IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY)
      if (Build.VERSION.SDK_INT >= 33) {
        context.registerReceiver(noisy, filter, Context.RECEIVER_NOT_EXPORTED)
      } else {
        @Suppress("UnspecifiedRegisterReceiverFlag")
        context.registerReceiver(noisy, filter)
      }
      noisyRegistered = true
    }
    val request = focus ?: AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
      .setAudioAttributes(
        android.media.AudioAttributes.Builder()
          .setUsage(android.media.AudioAttributes.USAGE_MEDIA)
          .setContentType(android.media.AudioAttributes.CONTENT_TYPE_MUSIC)
          .build(),
      )
      .setOnAudioFocusChangeListener(focusListener, main)
      .build()
      .also { focus = it }
    return audio.requestAudioFocus(request) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
  }

  private fun release() {
    focus?.let { audio.abandonAudioFocusRequest(it) }
    if (noisyRegistered) {
      runCatching { context.unregisterReceiver(noisy) }
      noisyRegistered = false
    }
  }

  // ── Methods ─────────────────────────────────────────────────────────────

  override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
    val i = call.argument<Int>("deck") ?: 0
    when (call.method) {
      "open" -> {
        val uri = call.argument<String>("uri") ?: return result.error("args", "uri", null)
        val p = deck(i)
        sources[i] = uri
        val parsed = if (uri.contains("://")) Uri.parse(uri) else Uri.fromFile(File(uri))
        p.setMediaItem(MediaItem.fromUri(parsed))
        p.prepare()
        call.argument<Number>("startMs")?.toLong()?.let { if (it > 0) p.seekTo(it) }
        p.playWhenReady = call.argument<Boolean>("autoplay") == true
        push(i)
        result.success(null)
      }
      "play" -> { deck(i).play(); result.success(null) }
      "pause" -> { decks[i]?.pause(); push(i); result.success(null) }
      "stop" -> {
        decks[i]?.stop()
        decks[i]?.clearMediaItems()
        sources[i] = null
        push(i)
        result.success(null)
      }
      "seek" -> {
        decks[i]?.seekTo(call.argument<Number>("ms")?.toLong() ?: 0L)
        result.success(null)
      }
      "setVolume" -> {
        // ExoPlayer's volume is a linear amplitude, as the mixer computes.
        val v = (call.argument<Number>("value")?.toDouble() ?: 1.0).coerceIn(0.0, 1.0)
        volumes[i] = v
        deck(i).volume = v.toFloat()
        push(i)
        result.success(null)
      }
      "setSpeed" -> {
        // Speed with the pitch kept (Sonic time-stretch).
        val v = (call.argument<Number>("value")?.toDouble() ?: 1.0).coerceIn(0.5, 2.0)
        deck(i).playbackParameters = PlaybackParameters(v.toFloat(), 1f)
        result.success(null)
      }
      "keepScreenOn" -> {
        // A party has no foreground service yet: the screen stays on while
        // the DJ screen plays, so the system does not stop the music.
        keepScreenOn(call.argument<Boolean>("on") == true)
        result.success(null)
      }
      "claim" -> result.success(claim())
      "release" -> { release(); result.success(null) }
      "dispose" -> {
        decks[i]?.release()
        decks[i] = null
        sources[i] = null
        if (decks.all { it == null }) release()
        result.success(null)
      }
      "analyse" -> {
        val uri = call.argument<String>("uri") ?: return result.error("args", "uri", null)
        job.set(true)
        val cancelled = AtomicBoolean(false).also { job = it }
        analysis.execute {
          val out = runCatching { analyse(uri, cancelled) }
          main.post {
            if (disposed) return@post
            out.fold(
              { result.success(it) },
              { result.error("analysis", it.message ?: "Fichier non décodable", null) },
            )
          }
        }
      }
      "cancelAnalysis" -> { job.set(true); result.success(null) }
      else -> result.notImplemented()
    }
  }

  fun dispose() {
    disposed = true
    job.set(true)
    main.removeCallbacks(ticker)
    decks.forEach { it?.release() }
    release()
    analysis.shutdownNow()
  }

  // ── Analysis decode ──────────────────────────────────────────────────

  /** A biquad (RBJ cookbook), direct form I. */
  private class Biquad(val b0: Double, val b1: Double, val b2: Double, val a1: Double, val a2: Double) {
    private var x1 = 0.0; private var x2 = 0.0; private var y1 = 0.0; private var y2 = 0.0
    fun step(x: Double): Double {
      val y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
      x2 = x1; x1 = x; y2 = y1; y1 = y
      return y
    }

    companion object {
      private fun norm(b0: Double, b1: Double, b2: Double, a0: Double, a1: Double, a2: Double) =
        Biquad(b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0)

      fun lowpass(fs: Double, f: Double, q: Double = 0.7071): Biquad {
        val w = 2 * PI * f / fs; val c = cos(w); val a = sin(w) / (2 * q)
        return norm((1 - c) / 2, 1 - c, (1 - c) / 2, 1 + a, -2 * c, 1 - a)
      }

      fun highpass(fs: Double, f: Double, q: Double = 0.7071): Biquad {
        val w = 2 * PI * f / fs; val c = cos(w); val a = sin(w) / (2 * q)
        return norm((1 + c) / 2, -(1 + c), (1 + c) / 2, 1 + a, -2 * c, 1 - a)
      }

      /** Band-pass, 0 dB peak, [octaves] wide (FFmpeg's bandpass w=2 o). */
      fun bandpass(fs: Double, f: Double, octaves: Double): Biquad {
        val w = 2 * PI * f / fs; val c = cos(w); val s = sin(w)
        val a = s * sinh(Math.log(2.0) / 2 * octaves * w / s)
        return norm(a, 0.0, -a, 1 + a, -2 * c, 1 - a)
      }

      /** High shelf of the K-weighting (BS.1770), any sample rate. */
      fun shelf(fs: Double): Biquad {
        val g = 3.999843853973347; val q = 0.7071752369554196; val f = 1681.974450955533
        val k = tan(PI * f / fs); val vh = Math.pow(10.0, g / 20); val vb = Math.pow(vh, 0.4996667741545416)
        val a0 = 1 + k / q + k * k
        return norm(vh + vb * k / q + k * k, 2 * (k * k - vh), vh - vb * k / q + k * k, a0, 2 * (k * k - 1), 1 - k / q + k * k)
      }

      /** High-pass of the K-weighting (RLB). */
      fun rlb(fs: Double): Biquad {
        val q = 0.5003270373238773; val f = 38.13547087602444
        val k = tan(PI * f / fs)
        val a0 = 1 + k / q + k * k
        // libebur128: the numerator stays [1, -2, 1].
        return Biquad(1.0, -2.0, 1.0, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0)
      }
    }
  }

  private fun analyse(uri: String, cancelled: AtomicBoolean): Map<String, Any?> {
    val extractor = MediaExtractor()
    try {
      if (uri.startsWith("content://")) extractor.setDataSource(context, Uri.parse(uri), null)
      else extractor.setDataSource(uri)
      val track = (0 until extractor.trackCount).firstOrNull {
        extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
      } ?: throw IllegalStateException("Pas de piste audio")
      extractor.selectTrack(track)
      val format = extractor.getTrackFormat(track)
      val codec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
      codec.configure(format, null, null, 0)
      codec.start()
      try {
        return decode(extractor, codec, format, cancelled)
      } finally {
        codec.stop()
        codec.release()
      }
    } finally {
      extractor.release()
    }
  }

  private fun decode(
    extractor: MediaExtractor,
    codec: MediaCodec,
    input: MediaFormat,
    cancelled: AtomicBoolean,
  ): Map<String, Any?> {
    var fs = input.getInteger(MediaFormat.KEY_SAMPLE_RATE).toDouble()
    var channels = input.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
    var float = false
    val maxSamples = (fs * 1800).toLong() // 30 minutes at most, like Windows
    var lp = Biquad.lowpass(fs, 150.0); var bp = Biquad.bandpass(fs, 800.0, 2.0); var hp = Biquad.highpass(fs, 2500.0)
    var kShelf = arrayOf(Biquad.shelf(fs), Biquad.shelf(fs)); var kRlb = arrayOf(Biquad.rlb(fs), Biquad.rlb(fs))
    val full = ArrayList<Float>(); val low = ArrayList<Float>(); val mid = ArrayList<Float>(); val high = ArrayList<Float>()
    var frame = (fs / 100).toInt()
    var n = 0; var sF = 0.0; var sL = 0.0; var sM = 0.0; var sH = 0.0
    // Loudness: mean square per 100 ms per channel, blocks of 400 ms.
    var sub = (fs / 10).toInt(); var subN = 0
    val subPower = DoubleArray(2); val subs = ArrayList<Double>()
    var peak = 0.0
    var total = 0L
    val info = MediaCodec.BufferInfo()
    var inputDone = false
    val deadline = System.currentTimeMillis() + 180_000
    while (true) {
      if (cancelled.get()) throw IllegalStateException("Analyse annulée")
      if (System.currentTimeMillis() > deadline) throw IllegalStateException("Analyse trop longue")
      if (!inputDone) {
        val index = codec.dequeueInputBuffer(10_000)
        if (index >= 0) {
          val buffer = codec.getInputBuffer(index)!!
          val size = extractor.readSampleData(buffer, 0)
          if (size < 0 || total >= maxSamples) {
            codec.queueInputBuffer(index, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
            inputDone = true
          } else {
            codec.queueInputBuffer(index, 0, size, extractor.sampleTime, 0)
            extractor.advance()
          }
        }
      }
      val out = codec.dequeueOutputBuffer(info, 10_000)
      if (out == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
        val f = codec.outputFormat
        fs = f.getInteger(MediaFormat.KEY_SAMPLE_RATE).toDouble()
        channels = f.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
        float = f.containsKey(MediaFormat.KEY_PCM_ENCODING) &&
          f.getInteger(MediaFormat.KEY_PCM_ENCODING) == android.media.AudioFormat.ENCODING_PCM_FLOAT
        lp = Biquad.lowpass(fs, 150.0); bp = Biquad.bandpass(fs, 800.0, 2.0); hp = Biquad.highpass(fs, 2500.0)
        kShelf = arrayOf(Biquad.shelf(fs), Biquad.shelf(fs)); kRlb = arrayOf(Biquad.rlb(fs), Biquad.rlb(fs))
        frame = (fs / 100).toInt(); sub = (fs / 10).toInt()
        continue
      }
      if (out < 0) continue
      val buffer = codec.getOutputBuffer(out)!!.order(ByteOrder.nativeOrder())
      buffer.position(info.offset)
      buffer.limit(info.offset + info.size)
      val samples = if (float) info.size / 4 / channels else info.size / 2 / channels
      val shorts = if (float) null else buffer.asShortBuffer()
      val floats = if (float) buffer.asFloatBuffer() else null
      for (s in 0 until samples) {
        var sum = 0.0
        for (c in 0 until channels) {
          val v = if (float) floats!!.get(s * channels + c).toDouble() else shorts!!.get(s * channels + c) / 32768.0
          sum += v
          peak = max(peak, abs(v))
          if (c < 2) {
            val k = kRlb[c].step(kShelf[c].step(v))
            subPower[c] += k * k
          }
        }
        val x = sum / channels
        sF += x * x
        val l = lp.step(x); sL += l * l
        val m = bp.step(x); sM += m * m
        val h = hp.step(x); sH += h * h
        if (++n == frame) {
          full.add(sqrt(sF / n).toFloat()); low.add(sqrt(sL / n).toFloat())
          mid.add(sqrt(sM / n).toFloat()); high.add(sqrt(sH / n).toFloat())
          n = 0; sF = 0.0; sL = 0.0; sM = 0.0; sH = 0.0
        }
        if (++subN == sub) {
          var z = 0.0
          // Channels' powers add up (BS.1770); a mono file is one channel,
          // as FFmpeg's ebur128 counts it on Windows.
          for (c in 0 until min(channels, 2)) z += subPower[c] / subN
          subs.add(z)
          subPower[0] = 0.0; subPower[1] = 0.0; subN = 0
        }
      }
      total += samples
      codec.releaseOutputBuffer(out, false)
      if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0 || total >= maxSamples) break
    }
    return mapOf(
      "full" to full.toFloatArray(),
      "low" to low.toFloatArray(),
      "mid" to mid.toFloatArray(),
      "high" to high.toFloatArray(),
      "lufs" to loudness(subs),
      "peak" to if (peak > 0) 20 * log10(peak) else null,
    )
  }

  /** Integrated loudness (BS.1770-4): 400 ms blocks, 75 % overlap, the
   *  absolute gate at −70 LUFS, then the relative gate 10 LU below. */
  private fun loudness(subs: List<Double>): Double? {
    if (subs.size < 4) return null
    val blocks = (0..subs.size - 4).map { (subs[it] + subs[it + 1] + subs[it + 2] + subs[it + 3]) / 4 }
    fun lufs(z: Double) = -0.691 + 10 * log10(z)
    val abs = blocks.filter { it > 0 && lufs(it) > -70 }
    if (abs.isEmpty()) return null
    val relative = lufs(abs.average()) - 10
    val gated = abs.filter { lufs(it) > relative }
    return if (gated.isEmpty()) null else lufs(gated.average())
  }
}
