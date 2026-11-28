// Online listening on Windows (decision 0013): YouTube search and streams
// found by NewPipeExtractor in a small Java process the app keeps running,
// 2 to 4 s per stream instead of a yt-dlp run each time (8 to 15 s). The
// app falls back on yt-dlp when this fails. Built and shipped by
// tool/stage_windows.ps1 with a reduced Java runtime (jlink).
//
// Protocol: one JSON object per line on stdin, one answer per line on
// stdout, matched by "id":
//   {"id":1,"op":"search","query":"…","limit":20}
//     → {"id":1,"ok":true,"tracks":[{"videoId","title","channel",
//        "durationSecs","thumbnail"}]}
//   {"id":2,"op":"resolve","videoId":"…","clip":false,"fresh":false}
//     → {"id":2,"ok":true,"url":"https://…","mime":"audio/mp4",
//        "expiresAt":<ms>}
//   failures → {"id":n,"ok":false,"code":"network|slow|blocked|
//        unavailable|other","detail":"…"}
// Nothing is written to disk; streams are kept in memory until they expire.

import com.grack.nanojson.JsonArray;
import com.grack.nanojson.JsonObject;
import com.grack.nanojson.JsonParser;
import com.grack.nanojson.JsonWriter;
import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.io.PrintStream;
import java.net.HttpURLConnection;
import java.net.SocketTimeoutException;
import java.net.URI;
import java.net.UnknownHostException;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import org.schabi.newpipe.extractor.InfoItem;
import org.schabi.newpipe.extractor.MediaFormat;
import org.schabi.newpipe.extractor.NewPipe;
import org.schabi.newpipe.extractor.Page;
import org.schabi.newpipe.extractor.ServiceList;
import org.schabi.newpipe.extractor.StreamingService;
import org.schabi.newpipe.extractor.downloader.Downloader;
import org.schabi.newpipe.extractor.downloader.Request;
import org.schabi.newpipe.extractor.downloader.Response;
import org.schabi.newpipe.extractor.exceptions.ContentNotAvailableException;
import org.schabi.newpipe.extractor.exceptions.ReCaptchaException;
import org.schabi.newpipe.extractor.linkhandler.SearchQueryHandler;
import org.schabi.newpipe.extractor.localization.ContentCountry;
import org.schabi.newpipe.extractor.localization.Localization;
import org.schabi.newpipe.extractor.search.SearchInfo;
import org.schabi.newpipe.extractor.stream.AudioStream;
import org.schabi.newpipe.extractor.stream.StreamInfo;
import org.schabi.newpipe.extractor.stream.StreamInfoItem;
import org.schabi.newpipe.extractor.stream.StreamType;
import org.schabi.newpipe.extractor.stream.VideoStream;

public final class OnlineHelper {
  private static final Pattern VIDEO_ID = Pattern.compile("^[A-Za-z0-9_-]{11}$");
  private static final Pattern EXPIRE = Pattern.compile("[?&]expire=(\\d+)");
  private static final Pattern V_PARAM = Pattern.compile("[?&]v=([A-Za-z0-9_-]{11})");
  private static final Map<String, Found> STREAMS = new ConcurrentHashMap<>();
  private static final ExecutorService POOL = Executors.newFixedThreadPool(2);
  private static PrintStream out;

  private record Found(String url, String mime, long expiresAt) {}

  public static void main(String[] args) throws IOException {
    out = new PrintStream(new java.io.FileOutputStream(java.io.FileDescriptor.out), true,
        StandardCharsets.UTF_8);
    // The library's logs must never reach the answers.
    System.setOut(new PrintStream(OutputStream.nullOutputStream()));
    String lang = args.length > 0 ? args[0] : "fr";
    String country = args.length > 1 ? args[1] : "FR";
    NewPipe.init(new Http(), new Localization(lang, country), new ContentCountry(country));
    BufferedReader in = new BufferedReader(new InputStreamReader(System.in, StandardCharsets.UTF_8));
    String line;
    while ((line = in.readLine()) != null) {
      if (line.isBlank()) continue;
      final String request = line;
      POOL.execute(() -> answer(request));
    }
    // The app closed our input: it is gone.
    System.exit(0);
  }

  private static void answer(String line) {
    long id = -1;
    try {
      JsonObject req = JsonParser.object().from(line);
      id = req.getLong("id", -1);
      JsonObject res = switch (req.getString("op", "")) {
        case "search" -> search(req.getString("query", "").trim(),
            Math.max(1, Math.min(30, req.getInt("limit", 20))));
        case "resolve" -> resolve(req.getString("videoId", ""),
            req.getBoolean("clip", false), req.getBoolean("fresh", false));
        case "ping" -> new JsonObject();
        default -> throw new IllegalArgumentException("unknown op");
      };
      res.put("id", id);
      res.put("ok", true);
      send(res);
    } catch (Throwable e) {
      JsonObject res = new JsonObject();
      res.put("id", id);
      res.put("ok", false);
      String[] failure = classify(e);
      res.put("code", failure[0]);
      res.put("detail", failure[1]);
      send(res);
    }
  }

  private static synchronized void send(JsonObject o) {
    out.println(JsonWriter.string(o));
    out.flush();
  }

  private static JsonObject search(String query, int limit) throws Exception {
    JsonArray tracks = new JsonArray();
    if (!query.isEmpty()) {
      StreamingService yt = ServiceList.YouTube;
      SearchQueryHandler handler = yt.getSearchQHFactory().fromQuery(query, List.of("videos"), "");
      SearchInfo info = SearchInfo.getInfo(yt, handler);
      List<InfoItem> items = new ArrayList<>(info.getRelatedItems());
      Page page = info.getNextPage();
      while (count(items) < limit && Page.isValid(page)) {
        var more = SearchInfo.getMoreItems(yt, handler, page);
        items.addAll(more.getItems());
        page = more.getNextPage();
      }
      Set<String> seen = new LinkedHashSet<>();
      for (InfoItem item : items) {
        if (tracks.size() >= limit) break;
        if (!(item instanceof StreamInfoItem s)) continue;
        if (s.getStreamType() != StreamType.VIDEO_STREAM || s.getDuration() <= 0) continue;
        Matcher m = V_PARAM.matcher(s.getUrl());
        if (!m.find() || !seen.add(m.group(1))) continue;
        String vid = m.group(1);
        JsonObject t = new JsonObject();
        t.put("videoId", vid);
        t.put("title", s.getName());
        t.put("channel", s.getUploaderName());
        t.put("durationSecs", (double) s.getDuration());
        t.put("thumbnail", "https://i.ytimg.com/vi/" + vid + "/hqdefault.jpg");
        tracks.add(t);
      }
    }
    JsonObject res = new JsonObject();
    res.put("tracks", tracks);
    return res;
  }

  private static int count(List<InfoItem> items) {
    int n = 0;
    for (InfoItem i : items) if (i instanceof StreamInfoItem) n++;
    return n;
  }

  private static JsonObject resolve(String id, boolean clip, boolean fresh) throws Exception {
    if (!VIDEO_ID.matcher(id).matches()) {
      throw new ContentNotAvailableException("this is not a valid video id");
    }
    String key = id + "|" + clip;
    long now = System.currentTimeMillis();
    Found found = fresh ? null : STREAMS.get(key);
    if (found == null || found.expiresAt() - now < 5 * 60_000) {
      StreamInfo info = StreamInfo.getInfo(ServiceList.YouTube, "https://www.youtube.com/watch?v=" + id);
      if (clip) {
        String hls = info.getHlsUrl();
        if (hls != null && !hls.isEmpty()) {
          found = new Found(hls, "application/x-mpegURL", expiry(hls, now));
        } else {
          VideoStream best = null;
          for (VideoStream v : info.getVideoStreams()) {
            if (!v.isUrl() || v.getFormat() != MediaFormat.MPEG_4) continue;
            if (best == null || height(v) > height(best)) best = v;
          }
          if (best == null) throw new ContentNotAvailableException("no clip");
          found = new Found(best.getContent(), "video/mp4", expiry(best.getContent(), now));
        }
      } else {
        AudioStream best = null;
        for (AudioStream a : info.getAudioStreams()) {
          if (!a.isUrl()) continue;
          boolean m4a = a.getFormat() == MediaFormat.M4A;
          boolean bestM4a = best != null && best.getFormat() == MediaFormat.M4A;
          if (best == null || (m4a && !bestM4a)
              || (m4a == bestM4a && a.getAverageBitrate() > best.getAverageBitrate())) {
            best = a;
          }
        }
        if (best == null) throw new ContentNotAvailableException("no audio stream");
        String mime = best.getFormat() == MediaFormat.M4A ? "audio/mp4" : "audio/webm";
        found = new Found(best.getContent(), mime, expiry(best.getContent(), now));
      }
      STREAMS.put(key, found);
      if (STREAMS.size() > 200) STREAMS.values().removeIf(f -> f.expiresAt() < now);
    }
    JsonObject res = new JsonObject();
    res.put("url", found.url());
    res.put("mime", found.mime());
    res.put("expiresAt", found.expiresAt());
    return res;
  }

  private static int height(VideoStream v) {
    try {
      return Integer.parseInt(v.getResolution().replaceAll("\\D.*", ""));
    } catch (NumberFormatException e) {
      return 0;
    }
  }

  private static long expiry(String url, long now) {
    Matcher m = EXPIRE.matcher(url);
    return m.find() ? Long.parseLong(m.group(1)) * 1000 : now + 5 * 3600_000L;
  }

  /** The app's error codes (online_data.dart, OnlineFailureKind). */
  private static String[] classify(Throwable e) {
    Throwable c = e;
    while (c.getCause() != null && !(c instanceof IOException) && !(c instanceof ReCaptchaException)) {
      c = c.getCause();
    }
    String msg = c.getMessage() == null ? c.getClass().getSimpleName() : c.getMessage().lines().findFirst().orElse("");
    if (c instanceof ReCaptchaException) return new String[] {"blocked", "YouTube asks for a check"};
    if (c instanceof ContentNotAvailableException) return new String[] {"unavailable", msg};
    if (c instanceof SocketTimeoutException) return new String[] {"slow", "YouTube took too long"};
    if (c instanceof UnknownHostException) return new String[] {"network", "no connection"};
    if (c instanceof IOException) return new String[] {"network", msg};
    return new String[] {"other", msg};
  }

  /** NewPipeExtractor's HTTP: the platform's connection, bounded in time. */
  private static final class Http extends Downloader {
    private static final String AGENT =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:128.0) Gecko/20100101 Firefox/128.0";

    @Override
    public Response execute(Request request) throws IOException, ReCaptchaException {
      HttpURLConnection c = (HttpURLConnection) URI.create(request.url()).toURL().openConnection();
      try {
        c.setRequestMethod(request.httpMethod());
        c.setConnectTimeout(15_000);
        c.setReadTimeout(20_000);
        c.setRequestProperty("User-Agent", AGENT);
        for (Map.Entry<String, List<String>> h : request.headers().entrySet()) {
          for (String v : h.getValue()) c.addRequestProperty(h.getKey(), v);
        }
        byte[] data = request.dataToSend();
        if (data != null) {
          c.setDoOutput(true);
          try (OutputStream o = c.getOutputStream()) {
            o.write(data);
          }
        }
        int code = c.getResponseCode();
        if (code == 429) throw new ReCaptchaException("rate limited", request.url());
        InputStream body = code >= 400 ? c.getErrorStream() : c.getInputStream();
        String text = body == null ? "" : new String(body.readAllBytes(), StandardCharsets.UTF_8);
        Map<String, List<String>> headers = new java.util.HashMap<>(c.getHeaderFields());
        headers.remove(null);
        return new Response(code, c.getResponseMessage(), headers, text, c.getURL().toString());
      } finally {
        c.disconnect();
      }
    }
  }

  private OnlineHelper() {}
}
