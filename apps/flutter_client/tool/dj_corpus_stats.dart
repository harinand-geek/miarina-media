// Measures the DJ analysis on a folder of music, locally: prints only
// statistics (tempo, confidence, stability, loudness, timings), never a
// file name, and writes nothing.
//
//   dart run tool/dj_corpus_stats.dart <ffmpeg.exe> <folder> [limit]
import 'dart:io';
import 'dart:math' as math;

import 'package:miarina_media/features/dj/dj_analysis.dart';

Future<void> main(List<String> args) async {
  if (args.length < 2) {
    throw ArgumentError('dj_corpus_stats <ffmpeg.exe> <folder> [limit]');
  }
  final limit = args.length > 2 ? int.parse(args[2]) : 40;
  const audio = {'.mp3', '.m4a', '.aac', '.flac', '.wav', '.ogg', '.opus'};
  final files = <File>[];
  await for (final e in Directory(args[1]).list(recursive: true)) {
    if (e is File) {
      final name = e.path.toLowerCase();
      if (audio.any(name.endsWith)) files.add(e);
    }
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  // An even sample across the folder.
  final step = math.max(1, files.length ~/ limit);
  final sample = [for (var i = 0; i < files.length; i += step) files[i]]
      .take(limit)
      .toList();
  stdout.writeln('${files.length} fichiers, échantillon de ${sample.length}');
  final conf = <double>[], stab = <double>[], lufs = <double>[];
  final bpms = <double>[], times = <int>[], starts = <double>[];
  final tails = <double>[];
  var noTempo = 0, failed = 0;
  for (final f in sample) {
    final watch = Stopwatch()..start();
    try {
      final (:analysis, :wave) = await analyseFile(args[0], f.path);
      times.add(watch.elapsedMilliseconds);
      conf.add(analysis.confidence);
      if (analysis.bpm == null) {
        noTempo++;
      } else {
        bpms.add(analysis.bpm!);
      }
      if (analysis.stability != null) stab.add(analysis.stability!);
      if (analysis.lufs != null) lufs.add(analysis.lufs!);
      starts.add(analysis.startAt ?? 0);
      tails.add(analysis.seconds - (analysis.endAt ?? analysis.seconds));
      stdout.writeln(
        'bpm ${analysis.bpm?.toStringAsFixed(1) ?? '—'}  '
        'conf ${analysis.confidence.toStringAsFixed(2)}  '
        'stab ${analysis.stability?.toStringAsFixed(2) ?? '—'}  '
        'lufs ${analysis.lufs?.toStringAsFixed(1) ?? '—'}  '
        'début ${analysis.startAt?.toStringAsFixed(2)} s  '
        'fin -${(analysis.seconds - (analysis.endAt ?? analysis.seconds)).toStringAsFixed(2)} s  '
        'sortie ${analysis.outroAt?.toStringAsFixed(0)}/${analysis.seconds.toStringAsFixed(0)} s  '
        '${watch.elapsedMilliseconds} ms',
      );
    } catch (e) {
      failed++;
      stdout.writeln('échec : ${e.runtimeType}');
    }
  }
  String q(List<double> v) {
    if (v.isEmpty) return '—';
    final s = [...v]..sort();
    String at(double p) => s[(p * (s.length - 1)).round()].toStringAsFixed(2);
    return 'min ${at(0)}  q1 ${at(.25)}  médiane ${at(.5)}  q3 ${at(.75)}  max ${at(1)}';
  }

  stdout
    ..writeln('---')
    ..writeln('confiance  ${q(conf)}')
    ..writeln('stabilité  ${q(stab)}')
    ..writeln('BPM        ${q(bpms)}')
    ..writeln('LUFS       ${q(lufs)}')
    ..writeln('début (s)  ${q(starts)}')
    ..writeln('fin (s)    ${q(tails)}')
    ..writeln('durée (ms) ${q([for (final t in times) t.toDouble()])}')
    ..writeln('sans tempo $noTempo, échecs $failed');
}
