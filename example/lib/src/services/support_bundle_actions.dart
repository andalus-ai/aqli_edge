import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';

import 'file_picker_type_groups.dart';
import 'support_bundle.dart';

enum SupportBundleActionStatus { completed, cancelled, failed }

class SupportBundleActionResult {
  const SupportBundleActionResult({
    required this.status,
    required this.logMessage,
    required this.feedbackMessage,
  });

  final SupportBundleActionStatus status;
  final String logMessage;
  final String feedbackMessage;

  bool get completed => status == SupportBundleActionStatus.completed;
}

typedef SupportBundleClipboardWriter = Future<void> Function(String text);
typedef SupportBundleSavePathPicker =
    Future<String?> Function(String suggestedName);
typedef SupportBundleFileWriter =
    Future<void> Function(String path, String text);

Future<SupportBundleActionResult> copySupportBundleToClipboard(
  String bundleText, {
  SupportBundleClipboardWriter writeClipboard = _writeClipboardText,
}) async {
  try {
    await writeClipboard(bundleText);
    return const SupportBundleActionResult(
      status: SupportBundleActionStatus.completed,
      logMessage: supportBundleCopiedMessage,
      feedbackMessage: supportBundleCopiedMessage,
    );
  } catch (error) {
    return SupportBundleActionResult(
      status: SupportBundleActionStatus.failed,
      logMessage: 'Support bundle copy failed: $error',
      feedbackMessage: supportBundleCopyFailedMessage,
    );
  }
}

Future<SupportBundleActionResult> copySupportBundleSectionToClipboard({
  required String title,
  required String sectionText,
  SupportBundleClipboardWriter writeClipboard = _writeClipboardText,
}) async {
  try {
    await writeClipboard(sectionText);
    return SupportBundleActionResult(
      status: SupportBundleActionStatus.completed,
      logMessage: '$supportBundleSectionCopiedMessage: $title',
      feedbackMessage: supportBundleSectionCopiedMessage,
    );
  } catch (error) {
    return SupportBundleActionResult(
      status: SupportBundleActionStatus.failed,
      logMessage: 'Support bundle section copy failed ($title): $error',
      feedbackMessage: supportBundleSectionCopyFailedMessage,
    );
  }
}

Future<SupportBundleActionResult> saveSupportBundleToFile(
  String bundleText, {
  SupportBundleSavePathPicker pickSavePath = _pickTextSavePath,
  SupportBundleFileWriter writeFile = _writeTextFile,
}) async {
  try {
    final path = await pickSavePath(supportBundleSuggestedFileName());
    if (path == null) {
      return const SupportBundleActionResult(
        status: SupportBundleActionStatus.cancelled,
        logMessage: supportBundleSaveCancelledMessage,
        feedbackMessage: supportBundleSaveCancelledMessage,
      );
    }
    await writeFile(path, bundleText);
    return SupportBundleActionResult(
      status: SupportBundleActionStatus.completed,
      logMessage: '$supportBundleSavedMessage: $path',
      feedbackMessage: supportBundleSavedMessage,
    );
  } catch (error) {
    return SupportBundleActionResult(
      status: SupportBundleActionStatus.failed,
      logMessage: 'Support bundle save failed: $error',
      feedbackMessage: supportBundleSaveFailedMessage,
    );
  }
}

Future<SupportBundleActionResult> saveSupportBundleSectionToFile({
  required String title,
  required String sectionText,
  SupportBundleSavePathPicker pickSavePath = _pickTextSavePath,
  SupportBundleFileWriter writeFile = _writeTextFile,
}) async {
  try {
    final path = await pickSavePath(
      supportBundleSectionSuggestedFileName(title),
    );
    if (path == null) {
      return SupportBundleActionResult(
        status: SupportBundleActionStatus.cancelled,
        logMessage: '$supportBundleSectionSaveCancelledMessage: $title',
        feedbackMessage: supportBundleSectionSaveCancelledMessage,
      );
    }
    await writeFile(path, sectionText);
    return SupportBundleActionResult(
      status: SupportBundleActionStatus.completed,
      logMessage: '$supportBundleSectionSavedMessage: $title -> $path',
      feedbackMessage: supportBundleSectionSavedMessage,
    );
  } catch (error) {
    return SupportBundleActionResult(
      status: SupportBundleActionStatus.failed,
      logMessage: 'Support bundle section save failed ($title): $error',
      feedbackMessage: supportBundleSectionSaveFailedMessage,
    );
  }
}

Future<void> _writeClipboardText(String text) async {
  await Clipboard.setData(ClipboardData(text: text));
}

Future<String?> _pickTextSavePath(String suggestedName) async {
  final location = await getSaveLocation(
    suggestedName: suggestedName,
    acceptedTypeGroups: textFileTypeGroups,
  );
  return location?.path;
}

Future<void> _writeTextFile(String path, String text) async {
  await File(path).writeAsString(text, flush: true);
}
