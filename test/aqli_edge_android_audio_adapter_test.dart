import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('aqli_edge_audio_adapter_test');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('does not start capture when microphone permission is denied', () async {
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'audioRequestPermission') return false;
      return null;
    });

    final adapter = AqliEdgeAndroidAudioAdapter(channel: channel);
    await expectLater(
      adapter.startCapture(const AqliEdgeAudioCaptureRequest()),
      throwsA(
        isA<AqliEdgeAudioException>().having(
          (error) => error.code,
          'code',
          AqliEdgeAudioErrorCode.permissionDenied,
        ),
      ),
    );
    expect(calls, ['audioRequestPermission']);
  });

  test('requests permission before starting Android capture', () async {
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'audioRequestPermission') return true;
      if (call.method == 'audioStartCapture') {
        return <String, Object>{
          'sampleRateHz': 16000,
          'channelCount': 1,
          'encoding': 'pcm-s16le',
          'frameBytes': 640,
          'nativeBufferBytes': 2560,
        };
      }
      if (call.method == 'audioReadFrame') return null;
      if (call.method == 'audioStopCapture') return null;
      return null;
    });

    final adapter = AqliEdgeAndroidAudioAdapter(channel: channel);
    final stream = await adapter.startCapture(
      const AqliEdgeAudioCaptureRequest(),
    );
    final subscription = stream.listen((_) {});
    await Future<void>.delayed(Duration.zero);
    await subscription.cancel();

    expect(calls.take(2), ['audioRequestPermission', 'audioStartCapture']);
    expect(calls, contains('audioStopCapture'));
  });
}
