import 'package:flutter/material.dart';

import '../models/example_models.dart';
import '../runtime/native_run_diagnostics.dart';
import '../runtime/run_input_summary.dart';
import '../runtime/run_readiness.dart';
import '../services/stt_audio_files.dart';
import '../services/vision_image_files.dart';
import 'chat_mode_controls.dart';
import 'chat_run_controls.dart';
import 'chat_section_actions.dart';
import 'chat_transcript.dart';
import 'example_section.dart';
import 'native_run_diagnostics_panel.dart';

/// Composes the run mode controls, transcript, diagnostics, and run action.
class ChatSection extends StatelessWidget {
  const ChatSection({
    required this.runMode,
    required this.ttsOutputMode,
    required this.maxGeneratedTokens,
    required this.messages,
    required this.runDiagnostics,
    required this.chatScrollController,
    required this.promptController,
    required this.voiceController,
    required this.sttAudioPathController,
    required this.sttAudioPathState,
    required this.visionImagePathController,
    required this.visionImagePathState,
    required this.runReadiness,
    required this.running,
    required this.pickingSttAudio,
    required this.pickingVisionImage,
    this.cleaningSttAudioImports = false,
    this.cleaningVisionImageImports = false,
    this.cleaningTtsAudioOutputs = false,
    this.sttAudioImportCacheStatus,
    this.canCleanSttAudioImports = true,
    this.sttAudioImportCleanupTooltip,
    this.visionImageImportCacheStatus,
    this.canCleanVisionImageImports = true,
    this.visionImageImportCleanupTooltip,
    this.ttsPlaybackAudioCacheStatus,
    this.canCleanTtsAudioOutputs = true,
    this.ttsPlaybackAudioCleanupTooltip,
    required this.onRunModeChanged,
    required this.onTtsOutputModeChanged,
    required this.onMaxGeneratedTokensChanged,
    required this.onMaxGeneratedTokensChangeEnd,
    required this.onPickSttAudio,
    required this.onClearSttAudio,
    this.onCleanSttAudioImports,
    required this.onPickVisionImage,
    required this.onClearVisionImage,
    this.onCleanVisionImageImports,
    this.onCleanTtsAudioOutputs,
    required this.onCopyChatDiagnostics,
    required this.onCopyChat,
    required this.onClearChat,
    required this.onRun,
    super.key,
  });

  final RunMode runMode;
  final TtsOutputMode ttsOutputMode;
  final int maxGeneratedTokens;
  final List<ChatMessage> messages;
  final NativeRunDiagnostics? runDiagnostics;
  final ScrollController chatScrollController;
  final TextEditingController promptController;
  final TextEditingController voiceController;
  final TextEditingController sttAudioPathController;
  final SttAudioPathState sttAudioPathState;
  final TextEditingController visionImagePathController;
  final VisionImagePathState visionImagePathState;
  final RunReadinessState runReadiness;
  final bool running;
  final bool pickingSttAudio;
  final bool pickingVisionImage;
  final bool cleaningSttAudioImports;
  final bool cleaningVisionImageImports;
  final bool cleaningTtsAudioOutputs;
  final String? sttAudioImportCacheStatus;
  final bool canCleanSttAudioImports;
  final String? sttAudioImportCleanupTooltip;
  final String? visionImageImportCacheStatus;
  final bool canCleanVisionImageImports;
  final String? visionImageImportCleanupTooltip;
  final String? ttsPlaybackAudioCacheStatus;
  final bool canCleanTtsAudioOutputs;
  final String? ttsPlaybackAudioCleanupTooltip;
  final ValueChanged<RunMode> onRunModeChanged;
  final ValueChanged<TtsOutputMode> onTtsOutputModeChanged;
  final ValueChanged<int> onMaxGeneratedTokensChanged;
  final ValueChanged<int> onMaxGeneratedTokensChangeEnd;
  final VoidCallback onPickSttAudio;
  final VoidCallback onClearSttAudio;
  final VoidCallback? onCleanSttAudioImports;
  final VoidCallback onPickVisionImage;
  final VoidCallback onClearVisionImage;
  final VoidCallback? onCleanVisionImageImports;
  final VoidCallback? onCleanTtsAudioOutputs;
  final VoidCallback onCopyChatDiagnostics;
  final VoidCallback onCopyChat;
  final VoidCallback onClearChat;
  final VoidCallback onRun;

  @override
  Widget build(BuildContext context) {
    final inputSummary = runInputSummary(
      runMode: runMode,
      ttsOutputMode: ttsOutputMode,
      prompt: promptController.text,
      voice: voiceController.text,
      sttAudioPathState: sttAudioPathState,
      visionImagePathState: visionImagePathState,
    );

    return ExampleSection(
      title: 'Chat',
      actions: buildChatSectionActions(
        hasMessages: messages.isNotEmpty,
        onCopyChatDiagnostics: onCopyChatDiagnostics,
        onCopyChat: onCopyChat,
        onClearChat: onClearChat,
      ),
      children: [
        ChatModeControls(
          runMode: runMode,
          ttsOutputMode: ttsOutputMode,
          maxGeneratedTokens: maxGeneratedTokens,
          voiceController: voiceController,
          sttAudioPathController: sttAudioPathController,
          sttAudioPathState: sttAudioPathState,
          visionImagePathController: visionImagePathController,
          visionImagePathState: visionImagePathState,
          pickingSttAudio: pickingSttAudio,
          pickingVisionImage: pickingVisionImage,
          cleaningSttAudioImports: cleaningSttAudioImports,
          cleaningVisionImageImports: cleaningVisionImageImports,
          cleaningTtsAudioOutputs: cleaningTtsAudioOutputs,
          sttAudioImportCacheStatus: sttAudioImportCacheStatus,
          canCleanSttAudioImports: canCleanSttAudioImports,
          sttAudioImportCleanupTooltip: sttAudioImportCleanupTooltip,
          visionImageImportCacheStatus: visionImageImportCacheStatus,
          canCleanVisionImageImports: canCleanVisionImageImports,
          visionImageImportCleanupTooltip: visionImageImportCleanupTooltip,
          ttsPlaybackAudioCacheStatus: ttsPlaybackAudioCacheStatus,
          canCleanTtsAudioOutputs: canCleanTtsAudioOutputs,
          ttsPlaybackAudioCleanupTooltip: ttsPlaybackAudioCleanupTooltip,
          onRunModeChanged: onRunModeChanged,
          onTtsOutputModeChanged: onTtsOutputModeChanged,
          onMaxGeneratedTokensChanged: onMaxGeneratedTokensChanged,
          onMaxGeneratedTokensChangeEnd: onMaxGeneratedTokensChangeEnd,
          onPickSttAudio: onPickSttAudio,
          onClearSttAudio: onClearSttAudio,
          onCleanSttAudioImports: onCleanSttAudioImports,
          onPickVisionImage: onPickVisionImage,
          onClearVisionImage: onClearVisionImage,
          onCleanVisionImageImports: onCleanVisionImageImports,
          onCleanTtsAudioOutputs: onCleanTtsAudioOutputs,
        ),
        ChatTranscript(
          messages: messages,
          scrollController: chatScrollController,
        ),
        if (runDiagnostics != null && runDiagnostics!.hasAny)
          NativeRunDiagnosticsPanel(diagnostics: runDiagnostics!),
        ChatRunControls(
          runMode: runMode,
          promptController: promptController,
          runInputSummary: inputSummary,
          runReadiness: runReadiness,
          running: running,
          onRun: onRun,
        ),
      ],
    );
  }
}
