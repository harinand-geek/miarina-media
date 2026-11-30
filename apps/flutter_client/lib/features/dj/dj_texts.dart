import '../../l10n/app_localizations.dart';
import 'dj_model.dart';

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
