import 'package:material_ui/material_ui.dart' show Color;

import '../../l10n/app_localizations.dart';
import '../../src/rust/api/library.dart';
import 'dj_model.dart';
import 'dj_style.dart';

/// The banner's message in the app's language.
String djMessageText(L10n t, DjMessage m) {
  final d = m.detail ?? '';
  return switch (m.notice) {
    DjNotice.libraryFailed => t.djMsgLibraryFailed,
    DjNotice.bpmNotSaved => t.djMsgBpmNotSaved,
    DjNotice.sessionNotSaved => t.djMsgSessionNotSaved,
    DjNotice.actionFailed => t.djMsgActionFailed(d),
    DjNotice.audioError => t.djMsgAudioError(d),
    DjNotice.autoSuspended => t.djMsgAutoSuspended,
    DjNotice.pauseDeckFirst => t.djMsgPauseDeckFirst,
    DjNotice.fileMissing => t.djMsgFileMissing,
    DjNotice.artistExcluded => t.djMsgArtistExcluded,
    DjNotice.titleExcluded => t.djMsgTitleExcluded,
    DjNotice.queueEmptyCompleting => t.djMsgQueueEmptyCompleting,
    DjNotice.addToQueue => t.djMsgAddToQueue,
    DjNotice.endOfSelection => t.djMsgEndOfSelection,
    DjNotice.unavailableSkipped => t.djMsgUnavailableSkipped(d),
    DjNotice.queueIsEmpty => t.djMsgQueueIsEmpty,
    DjNotice.nextDeckPlaying => t.djMsgNextDeckPlaying,
    DjNotice.pausedAuto => t.djMsgPausedAuto,
    DjNotice.paused => t.djMsgPaused,
    DjNotice.analysisSuspended => t.djMsgAnalysisSuspended,
    DjNotice.ffmpegMissing => t.djMsgFfmpegMissing,
    DjNotice.focusRefused => t.djMsgFocusRefused,
    DjNotice.interrupted => t.djMsgInterrupted,
    DjNotice.headphones => t.djMsgHeadphones,
  };
}

/// One reason of a suggestion: « 124 BPM, tempo proche ».
String djReasonText(L10n t, DjReason r) {
  String bpm() =>
      r.corrected ? t.djReasonBpmCorrected(r.bpm!) : t.djReasonBpm(r.bpm!);
  String withBpm(String what) => '${bpm()}, $what';
  return switch (r.kind) {
    DjReasonKind.tempoClose => withBpm(t.djReasonTempoClose),
    DjReasonKind.tempoNear => withBpm(
      t.djReasonTempoNear(
        '${(r.percent ?? 0) > 0 ? '+' : ''}${r.percent ?? 0}',
      ),
    ),
    DjReasonKind.halfDouble => withBpm(t.djReasonHalfDouble),
    DjReasonKind.fadeAdvised => withBpm(t.djReasonFadeAdvised),
    DjReasonKind.bpmOnly => bpm(),
    DjReasonKind.uncertain => t.djReasonUncertain,
    DjReasonKind.unknownTempo => t.djUnknownTempo,
    DjReasonKind.sameEnergy => t.djReasonSameEnergy,
    DjReasonKind.energyUp => t.djReasonEnergyUp,
    DjReasonKind.calmer => t.djReasonCalmer,
    DjReasonKind.artistHeard => t.djReasonArtistHeard,
    DjReasonKind.favorite => t.djReasonFavorite,
    DjReasonKind.oftenPlayed => t.djReasonOften,
    DjReasonKind.notPlayed => t.djReasonNotPlayed,
  };
}

/// The reasons of a suggestion, the first one capitalised.
String djReasonsText(L10n t, List<DjReason> reasons) {
  final text = reasons.map((r) => djReasonText(t, r)).join(', ');
  return text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
}

/// A session's name; the unnamed one shows the default.
String djSessionName(L10n t, String name) =>
    name.trim().isEmpty ? t.djSessionDefault : name;

/// Where a title stands in the party (SUR A, EN FILE, JOUÉ…), empty when
/// nothing to say.
(String, Color) djRowState(L10n t, DjState s, LibraryItem track) {
  final error = s.analysisErrors[track.id];
  return track.missing
      ? (t.djRowMissing, DjPro.danger)
      : track.id == s.decks[0].track?.id
      ? (t.djRowOnDeck('A'), DjPro.deckAStrong)
      : track.id == s.decks[1].track?.id
      ? (t.djRowOnDeck('B'), DjPro.deckBStrong)
      : s.queue.any((q) => q.id == track.id)
      ? (t.djRowQueued, DjPro.fg)
      : s.excluded.contains(track.id) || s.artistExcluded(track)
      ? (t.djRowExcluded, DjPro.off)
      : s.played.contains(track.id)
      ? (t.djRowPlayed, DjPro.fg2)
      : error != null
      ? (t.djRowError, DjPro.danger)
      : ('', DjPro.off);
}

/// The analysis of a title in a word: corrected, reliable, uncertain…
(String, Color) djAnalysisWord(L10n t, DjState s, LibraryItem track) {
  final a = s.analyses[track.id];
  return s.bpmOverrides.containsKey(track.id)
      ? (t.djAnaCorrected, DjPro.label)
      : s.analysisErrors[track.id] != null
      ? (t.djAnaUnavailable, DjPro.danger)
      : a == null
      ? (t.djAnaPending, DjPro.off)
      : a.bpm == null || a.confidence < djReliableConfidence
      ? (t.djAnaUncertain, DjPro.warn)
      : (t.djAnaReliable, DjPro.label);
}
