import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../audio/audio_recorder_service.dart';
import '../../audio/audio_uploader.dart';
import '../../di/providers.dart';

class SpeechState {
  final bool isRecording;
  final bool isAnalyzing;
  final Map<String, dynamic>? result;
  final String? error;

  SpeechState({
    this.isRecording = false,
    this.isAnalyzing = false,
    this.result,
    this.error,
  });

  SpeechState copyWith({
    bool? isRecording,
    bool? isAnalyzing,
    Map<String, dynamic>? result,
    String? error,
  }) {
    return SpeechState(
      isRecording: isRecording ?? this.isRecording,
      isAnalyzing: isAnalyzing ?? this.isAnalyzing,
      result: result ?? this.result,
      error: error,
    );
  }
}

class SpeechController extends Notifier<SpeechState> {
  final AudioRecorderService _recorder = AudioRecorderService();
  final AudioUploader _uploader = AudioUploader();

  @override
  SpeechState build() => SpeechState();

  Future<void> startRecording() async {
    try {
      await _recorder.startRecording();
      state = state.copyWith(isRecording: true, error: null);
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }

  Future<void> stopAndAnalyze() async {
    try {
      final path = await _recorder.stopRecording();
      state = state.copyWith(isRecording: false, isAnalyzing: true);

      if (path == null) throw Exception('No audio recorded');
      final formData = await _uploader.buildFormData(path);
      final analysis =
          await ref.read(speechRepoProvider).analyzeAudio(formData);

      state = state.copyWith(isAnalyzing: false, result: analysis);
    } catch (e) {
      state = state.copyWith(
        isRecording: false,
        isAnalyzing: false,
        error: e.toString(),
      );
    }
  }
}

final speechControllerProvider =
    NotifierProvider<SpeechController, SpeechState>(() => SpeechController());

