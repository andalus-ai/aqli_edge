import 'dart:async';
import 'dart:typed_data';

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

  test('rolls back capture when Android negotiates a different PCM format', () async {
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'audioRequestPermission') return true;
      if (call.method == 'audioStartCapture') {
        return <String, Object>{
          'sampleRateHz': 48000,
          'channelCount': 1,
          'encoding': 'pcm-s16le',
          'frameBytes': 1920,
          'nativeBufferBytes': 3840,
        };
      }
      return null;
    });
    final adapter = AqliEdgeAndroidAudioAdapter(channel: channel);
    await expectLater(
      adapter.startCapture(const AqliEdgeAudioCaptureRequest()),
      throwsA(isA<AqliEdgeAudioException>().having(
        (error) => error.code, 'code',
        AqliEdgeAudioErrorCode.unsupportedFormat,
      )),
    );
    expect(calls, [
      'audioRequestPermission', 'audioStartCapture', 'audioStopCapture',
    ]);
  });

  test('maps native cancellation to the typed cancelled error', () async {
    final cancellation = Completer<Object>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'audioRequestPermission') return true;
      if (call.method == 'audioStartCapture') {
        return <String, Object>{
          'sampleRateHz': 16000, 'channelCount': 1,
          'encoding': 'pcm-s16le', 'frameBytes': 640,
          'nativeBufferBytes': 2560,
        };
      }
      if (call.method == 'audioReadFrame') {
        throw PlatformException(
          code: 'AQLI_EDGE_AUDIO_CANCELLED', message: 'Capture stopped',
        );
      }
      return null;
    });
    final adapter = AqliEdgeAndroidAudioAdapter(channel: channel);
    final stream = await adapter.startCapture(
      const AqliEdgeAudioCaptureRequest(),
    );
    final subscription = stream.listen((_) {}, onError: cancellation.complete);
    final error = await cancellation.future;
    expect(error, isA<AqliEdgeAudioException>());
    expect((error as AqliEdgeAudioException).code,
        AqliEdgeAudioErrorCode.cancelled);
    await subscription.cancel();
  });

  test('maps Android audio-focus denial to interrupted', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'audioRequestPermission') return true;
      if (call.method == 'audioStartCapture') {
        throw PlatformException(
          code: 'AQLI_EDGE_AUDIO_INTERRUPTED',
          message: 'Audio focus was not granted',
        );
      }
      return null;
    });

    final adapter = AqliEdgeAndroidAudioAdapter(channel: channel);
    await expectLater(
      adapter.startCapture(const AqliEdgeAudioCaptureRequest()),
      throwsA(isA<AqliEdgeAudioException>().having(
        (error) => error.code,
        'code',
        AqliEdgeAudioErrorCode.interrupted,
      )),
    );
  });

  test('maps active Android microphone route loss to device unavailable', () async {
    final readStarted = Completer<void>();
    final readError = Completer<Object>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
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
      if (call.method == 'audioReadFrame') {
        readStarted.complete();
        throw PlatformException(
          code: 'AQLI_EDGE_AUDIO_DEVICE_UNAVAILABLE',
          message: 'The active microphone input route was disconnected',
        );
      }
      return null;
    });

    final adapter = AqliEdgeAndroidAudioAdapter(channel: channel);
    final stream = await adapter.startCapture(
      const AqliEdgeAudioCaptureRequest(),
    );
    final subscription = stream.listen((_) {}, onError: readError.complete);
    await readStarted.future;
    final error = await readError.future;
    expect(error, isA<AqliEdgeAudioException>());
    expect((error as AqliEdgeAudioException).code,
        AqliEdgeAudioErrorCode.deviceUnavailable);
    await subscription.cancel();
  });

  test('coalesces concurrent stop calls and suppresses an in-flight stale frame', () async {
    final readStarted = Completer<void>();
    final readResult = Completer<Map<String, Object>>();
    final stopResult = Completer<void>();
    var stopCalls = 0;
    final received = <AqliEdgeAudioFrame>[];

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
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
      if (call.method == 'audioReadFrame') {
        if (!readStarted.isCompleted) readStarted.complete();
        return readResult.future;
      }
      if (call.method == 'audioStopCapture') {
        stopCalls++;
        return stopResult.future;
      }
      return null;
    });

    final adapter = AqliEdgeAndroidAudioAdapter(channel: channel);
    final stream = await adapter.startCapture(
      const AqliEdgeAudioCaptureRequest(),
    );
    final subscription = stream.listen(received.add);
    await readStarted.future;

    final firstStop = adapter.stopCapture();
    final secondStop = adapter.stopCapture();
    expect(identical(firstStop, secondStop), isTrue);
    expect(stopCalls, 1);
    await expectLater(
      adapter.startCapture(const AqliEdgeAudioCaptureRequest()),
      throwsA(isA<AqliEdgeAudioException>().having(
        (error) => error.code,
        'code',
        AqliEdgeAudioErrorCode.sessionBusy,
      )),
    );

    // Complete the native read after stop has closed the Dart demand gate.
    // The stale frame must not cross into the consumer or a future session.
    readResult.complete(<String, Object>{
      'sequence': 0,
      'timestampMicros': 1,
      'pcm': Uint8List(640),
    });
    await Future<void>.delayed(Duration.zero);
    expect(received, isEmpty);

    stopResult.complete();
    await firstStop;
    await subscription.cancel();
    expect(stopCalls, 1);
  });
}
