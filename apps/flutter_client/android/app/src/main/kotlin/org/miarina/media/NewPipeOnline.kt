package org.miarina.media

import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.schabi.newpipe.extractor.MediaFormat
import org.schabi.newpipe.extractor.NewPipe
import org.schabi.newpipe.extractor.ServiceList
import org.schabi.newpipe.extractor.downloader.Downloader
import org.schabi.newpipe.extractor.downloader.Request
import org.schabi.newpipe.extractor.downloader.Response
import org.schabi.newpipe.extractor.exceptions.AgeRestrictedContentException
import org.schabi.newpipe.extractor.exceptions.ContentNotAvailableException
import org.schabi.newpipe.extractor.exceptions.GeographicRestrictionException
import org.schabi.newpipe.extractor.exceptions.ReCaptchaException
import org.schabi.newpipe.extractor.localization.ContentCountry
import org.schabi.newpipe.extractor.localization.Localization
import org.schabi.newpipe.extractor.search.SearchInfo
import org.schabi.newpipe.extractor.services.youtube.linkHandler.YoutubeSearchQueryHandlerFactory
import org.schabi.newpipe.extractor.stream.StreamInfo
import org.schabi.newpipe.extractor.stream.StreamInfoItem
import org.schabi.newpipe.extractor.stream.StreamType
import java.io.IOException
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URL
import java.net.UnknownHostException
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors

/**
 * Online listening on Android (decision 0013): YouTube search and streams
 * found by NewPipeExtractor in the app's process (2 to 4 s, measured
 * 2026-11-28) instead of a yt-dlp run each time (15 to 30 s with QuickJS).
 * Flutter falls back on yt-dlp when this fails. Nothing is stored on disk;
 * streams are kept in memory until they expire. Channel
 * org.miarina.media/newpipe.
 */
class NewPipeOnline(messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {

  private val channel = MethodChannel(messenger, "org.miarina.media/newpipe")
  private val main = Handler(Looper.getMainLooper())

  init {
    channel.setMethodCallHandler(this)
  }

  override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
    when (call.method) {
      "search" -> {
        val query = call.argument<String>("query")?.trim().orEmpty()
        val limit = (call.argument<Number>("limit")?.toInt() ?: 20).coerceIn(1, 30)
        if (query.isEmpty()) return result.success(emptyList<Any>())
        run(result) { search(query, limit) }
      }
      "resolve" -> {
        val id = call.argument<String>("videoId").orEmpty()
        if (!VIDEO_ID.matches(id)) return result.error("unavailable", "this is not a valid video id", null)
        val clip = call.argument<Boolean>("clip") == true
        val fresh = call.argument<Boolean>("fresh") == true
        run(result) { resolve(id, clip, fresh) }
      }
      else -> result.notImplemented()
    }
  }

  private fun run(result: MethodChannel.Result, work: () -> Any) {
    pool.execute {
      try {
        val value = work()
        main.post { result.success(value) }
      } catch (e: Throwable) {
        val (code, detail) = classify(e)
        main.post { result.error(code, detail, null) }
      }
    }
  }

  private fun search(query: String, limit: Int): List<Map<String, Any?>> {
    ensureInit()
    val yt = ServiceList.YouTube
    val handler = yt.searchQHFactory.fromQuery(
      query,
      listOf(YoutubeSearchQueryHandlerFactory.VIDEOS),
      "",
    )
    val info = SearchInfo.getInfo(yt, handler)
    val items = info.relatedItems.toMutableList()
    var page = info.nextPage
    while (items.count { it is StreamInfoItem } < limit && page != null) {
      val more = SearchInfo.getMoreItems(yt, handler, page)
      items += more.items
      page = more.nextPage
    }
    return items.asSequence()
      .filterIsInstance<StreamInfoItem>()
      .filter { it.streamType == StreamType.VIDEO_STREAM && it.duration > 0 }
      .mapNotNull { item ->
        val id = idOf(item.url) ?: return@mapNotNull null
        mapOf(
          "videoId" to id,
          "title" to item.name,
          "channel" to item.uploaderName,
          "durationSecs" to item.duration.toDouble(),
          // The picture host the core fetches from (i.ytimg.com).
          "thumbnail" to "https://i.ytimg.com/vi/$id/hqdefault.jpg",
        )
      }
      .distinctBy { it["videoId"] }
      .take(limit)
      .toList()
  }

  private fun resolve(id: String, clip: Boolean, fresh: Boolean): Map<String, Any?> {
    val key = "$id|$clip"
    val now = System.currentTimeMillis()
    if (!fresh) {
      streams[key]?.let { if (it.expiresAt - now > 5 * 60_000) return it.toMap() }
    }
    ensureInit()
    val info = StreamInfo.getInfo(ServiceList.YouTube, "https://www.youtube.com/watch?v=$id")
    val found = if (clip) {
      val hls = info.hlsUrl
      if (!hls.isNullOrEmpty()) {
        Found(hls, "application/x-mpegURL", expiry(hls, now))
      } else {
        val video = info.videoStreams
          .filter { it.isUrl && it.format == MediaFormat.MPEG_4 }
          .maxByOrNull { it.resolution.filter(Char::isDigit).toIntOrNull() ?: 0 }
          ?: throw ContentNotAvailableException("no clip")
        Found(video.content, "video/mp4", expiry(video.content, now))
      }
    } else {
      val audio = info.audioStreams.filter { it.isUrl }
      val best = audio.filter { it.format == MediaFormat.M4A }.maxByOrNull { it.averageBitrate }
        ?: audio.maxByOrNull { it.averageBitrate }
        ?: throw ContentNotAvailableException("no audio stream")
      val mime = if (best.format == MediaFormat.M4A) "audio/mp4" else "audio/webm"
      Found(best.content, mime, expiry(best.content, now))
    }
    streams[key] = found
    if (streams.size > 200) streams.entries.removeIf { it.value.expiresAt < now }
    return found.toMap()
  }

  fun dispose() {
    channel.setMethodCallHandler(null)
  }

  private data class Found(val url: String, val mime: String, val expiresAt: Long) {
    fun toMap(): Map<String, Any?> = mapOf("url" to url, "mime" to mime, "expiresAt" to expiresAt)
  }

  /** Stream URLs say when they expire (`expire=<unix seconds>`); 5 h otherwise. */
  private fun expiry(url: String, now: Long): Long =
    Uri.parse(url).getQueryParameter("expire")?.toLongOrNull()?.times(1000)
      ?: (now + 5 * 3600_000L)

  private fun idOf(url: String): String? =
    Uri.parse(url).getQueryParameter("v")?.takeIf { VIDEO_ID.matches(it) }

  /** The UI's error codes (online_data.dart, OnlineFailureKind). */
  private fun classify(e: Throwable): Pair<String, String> = when (e) {
    is ReCaptchaException -> "blocked" to "YouTube asks for a check"
    is AgeRestrictedContentException,
    is GeographicRestrictionException,
    is ContentNotAvailableException,
    -> "unavailable" to (e.message ?: "not available")
    is SocketTimeoutException -> "slow" to "YouTube took too long"
    is UnknownHostException -> "network" to "no connection"
    is IOException -> "network" to (e.message ?: "network")
    else -> "other" to (e.message?.lineSequence()?.firstOrNull() ?: e.javaClass.simpleName)
  }

  companion object {
    private val VIDEO_ID = Regex("^[A-Za-z0-9_-]{11}$")
    private val pool = Executors.newFixedThreadPool(2)
    private val streams = ConcurrentHashMap<String, Found>()

    @Volatile
    private var initialized = false

    private fun ensureInit() {
      if (initialized) return
      synchronized(this) {
        if (initialized) return
        val locale = Locale.getDefault()
        NewPipe.init(
          HttpDownloader,
          Localization(locale.language.ifEmpty { "fr" }, locale.country.ifEmpty { null }),
          ContentCountry(locale.country.ifEmpty { "FR" }),
        )
        initialized = true
      }
    }
  }

  /** NewPipeExtractor's HTTP: the platform's connection, bounded in time. */
  private object HttpDownloader : Downloader() {
    private const val AGENT =
      "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:128.0) Gecko/20100101 Firefox/128.0"

    override fun execute(request: Request): Response {
      val c = URL(request.url()).openConnection() as HttpURLConnection
      try {
        c.requestMethod = request.httpMethod()
        c.connectTimeout = 15_000
        c.readTimeout = 20_000
        c.instanceFollowRedirects = true
        c.setRequestProperty("User-Agent", AGENT)
        for ((name, values) in request.headers()) {
          for (v in values) c.addRequestProperty(name, v)
        }
        request.dataToSend()?.let { data ->
          c.doOutput = true
          c.outputStream.use { it.write(data) }
        }
        val code = c.responseCode
        if (code == 429) throw ReCaptchaException("rate limited", request.url())
        val body = (if (code >= 400) c.errorStream else c.inputStream)
          ?.use { it.readBytes().toString(Charsets.UTF_8) }
          .orEmpty()
        return Response(code, c.responseMessage, c.headerFields.filterKeys { it != null }, body, c.url.toString())
      } finally {
        c.disconnect()
      }
    }
  }
}
