import 'package:file_selector/file_selector.dart';

import 'stt_audio_files.dart';
import 'vision_image_files.dart';

const List<XTypeGroup> mobileModelFileTypeGroups = [
  XTypeGroup(
    label: 'Aqli mobile models',
    extensions: ['litertlm', 'litert', 'tflite', 'task', 'onnx'],
  ),
];

const List<XTypeGroup> tokenizerFileTypeGroups = [
  XTypeGroup(label: 'Tokenizer JSON', extensions: ['json']),
];

const List<XTypeGroup> wavAudioFileTypeGroups = [
  XTypeGroup(label: 'WAV audio', extensions: ['wav']),
];

const List<XTypeGroup> textFileTypeGroups = [
  XTypeGroup(label: 'Text files', extensions: ['txt']),
];

const List<XTypeGroup> sttAudioFileTypeGroups = [
  XTypeGroup(label: 'Speech audio', extensions: supportedSttAudioExtensions),
];

const List<XTypeGroup> visionImageFileTypeGroups = [
  XTypeGroup(label: 'Vision image', extensions: supportedVisionImageExtensions),
];
