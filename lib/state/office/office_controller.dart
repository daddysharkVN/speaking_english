import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../di/providers.dart';
import '../../models/office_dialogue.dart';

class OfficeState {
  final OfficeDialogue? dialogue;
  final String topic;
  final String level;
  final bool isGenerating;
  final String? error;

  const OfficeState({
    this.dialogue,
    this.topic = 'Engineering',
    this.level = 'B1',
    this.isGenerating = false,
    this.error,
  });

  OfficeState copyWith({
    OfficeDialogue? dialogue,
    String? topic,
    String? level,
    bool? isGenerating,
    String? error,
    bool clearError = false,
  }) => OfficeState(
    dialogue: dialogue ?? this.dialogue,
    topic: topic ?? this.topic,
    level: level ?? this.level,
    isGenerating: isGenerating ?? this.isGenerating,
    error: clearError ? null : (error ?? this.error),
  );
}

/// Generates/regenerates office dialogues. A new request cancels the
/// in-flight one, and the previous dialogue stays visible while the new
/// script loads (no flicker, no stale responses overwriting newer ones).
class OfficeController extends Notifier<OfficeState> {
  CancelToken? _token;
  bool _initialized = false;

  @override
  OfficeState build() {
    ref.onDispose(() => _token?.cancel('disposed'));
    if (!_initialized) {
      _initialized = true;
      Future.microtask(() => generate('Engineering', seed: 42));
    }
    return const OfficeState();
  }

  Future<void> generate(String topic, {String? level, int? seed}) async {
    _token?.cancel('superseded');
    final token = _token = CancelToken();
    final effectiveLevel = level ?? state.level;
    final effectiveSeed = seed ?? DateTime.now().millisecondsSinceEpoch;
    state = state.copyWith(
      topic: topic,
      level: effectiveLevel,
      isGenerating: true,
      clearError: true,
    );
    try {
      final dialogue = await ref
          .read(officeDialogueServiceProvider)
          .generate(
            topic,
            level: effectiveLevel,
            seed: effectiveSeed,
            cancelToken: token,
          );
      if (token.isCancelled) return;
      state = state.copyWith(dialogue: dialogue, isGenerating: false);
    } catch (e) {
      if (token.isCancelled) return;
      state = state.copyWith(isGenerating: false, error: e.toString());
    }
  }

  Future<void> regenerate() => generate(state.topic, level: state.level);
}

final officeControllerProvider =
    NotifierProvider<OfficeController, OfficeState>(OfficeController.new);
