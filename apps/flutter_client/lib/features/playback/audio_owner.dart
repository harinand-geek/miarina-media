import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Loose coupling: the normal player need not import the DJ feature.
abstract interface class DjAudioOwner {
  Future<void> pauseAll();
  Future<void> toggleSession();
  Future<void> next();
  Future<void> release();
}

final djAudioOwnerProvider = NotifierProvider<DjOwnerNotifier, DjAudioOwner?>(
  DjOwnerNotifier.new,
);

class DjOwnerNotifier extends Notifier<DjAudioOwner?> {
  @override
  DjAudioOwner? build() => null;
  void set(DjAudioOwner? owner) => state = owner;
  Future<void> release() async {
    final owner = state;
    if (owner != null) await owner.release();
    state = null;
  }
}
