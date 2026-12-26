import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge.dart';

class _FakeAudioAdapter implements AqliEdgeAudioAdapter {
  int sourcePauses = 0;
  int sourceResumes = 0;
  late final controller = StreamController<AqliEdgeAudioFrame>(
    onPause: () => sourcePauses++,
    onResume: () => sourceResumes++,
  );
  int starts = 0;
  int stops = 0;
  bool failStart = false;

  @override
  Future<Stream<AqliEdgeAudioFrame>> startCapture(AqliEdgeAudioCaptureRequest request) async {
    starts++;
    if (failStart) throw StateError('simulated native startup failure');
    return controller.stream;
  }

  @override
  Future<void> stopCapture() async {
    stops++;
  }
}

AqliEdgeAudioFrame _frame(int sequence) => AqliEdgeAudioFrame(
      sequence: sequence,
      timestampMicros: sequence * 20000,
      format: AqliEdgeAudioFormat.speechPcm16Mono,
      pcm: Uint8List(640),
    );

void main() {
  group('AqliEdgeAudioFormat', () {
    test('speech profile is mono PCM16 at 16 kHz', () {
      expect(AqliEdgeAudioFormat.speechPcm16Mono.sampleRateHz, 16000);
      expect(AqliEdgeAudioFormat.speechPcm16Mono.channelCount, 1);
      expect(AqliEdgeAudioFormat.speechPcm16Mono.bytesPerFrame, 2);
    });

    test('rejects unsupported sample rates and channel counts', () {
      expect(
        () => const AqliEdgeAudioFormat(sampleRateHz: 1000, channelCount: 1).validate(),
        throwsArgumentError,
      );
      expect(
        () => AqliEdgeAudioFormat(sampleRateHz: 16000, channelCount: 3).validate(),
        throwsAssertionError,
      );
    });
  });

  test('capture request enforces bounded queue and frame size', () {
    const request = AqliEdgeAudioCaptureRequest();
    request.validate();
    expect(request.expectedFrameBytes, 640);
    expect(request.maxBufferedBytes, 65536);
    expect(
      () => const AqliEdgeAudioCaptureRequest(maxQueuedFrames: 0).validate(),
      throwsArgumentError,
    );
    expect(
      () => const AqliEdgeAudioCaptureRequest(maxFrameBytes: 128).validate(),
      throwsArgumentError,
    );
  });

  test('frame copies caller bytes and validates sample alignment', () {
    final input = Uint8List.fromList([1, 2, 3, 4]);
    final frame = AqliEdgeAudioFrame(
      sequence: 0,
      timestampMicros: 100,
      format: AqliEdgeAudioFormat.speechPcm16Mono,
      pcm: input,
    );
    input[0] = 9;
    expect(frame.pcm[0], 1);
    expect(frame.sampleFrameCount, 2);
    expect(frame.duration, const Duration(microseconds: 125));

    expect(
      () => AqliEdgeAudioFrame(
        sequence: 0,
        timestampMicros: 0,
        format: AqliEdgeAudioFormat.speechPcm16Mono,
        pcm: Uint8List(1),
      ),
      throwsArgumentError,
    );
  });

  test('coordinator enforces one active owner and idempotent stop', () async {
    final adapter = _FakeAudioAdapter();
    final coordinator = AqliEdgeAudioCoordinator(adapter);
    final session = await coordinator.startCapture(const AqliEdgeAudioCaptureRequest());

    expect(session.state, AqliEdgeAudioSessionState.recording);
    expect(adapter.starts, 1);
    await expectLater(
      coordinator.startCapture(const AqliEdgeAudioCaptureRequest()),
      throwsA(isA<AqliEdgeAudioException>().having(
        (error) => error.code,
        'code',
        AqliEdgeAudioErrorCode.sessionBusy,
      )),
    );

    await Future.wait([session.stop(), session.stop()]);
    expect(session.state, AqliEdgeAudioSessionState.stopped);
    expect(adapter.stops, 1);

    final next = await coordinator.startCapture(const AqliEdgeAudioCaptureRequest());
    expect(next.state, AqliEdgeAudioSessionState.recording);
    await coordinator.dispose();
    expect(next.state, AqliEdgeAudioSessionState.stopped);
    expect(adapter.stops, 2);
    await adapter.controller.close();
  });

  test('failed startup rolls back native resources and releases ownership', () async {
    final adapter = _FakeAudioAdapter()..failStart = true;
    final coordinator = AqliEdgeAudioCoordinator(adapter);
    await expectLater(
      coordinator.startCapture(const AqliEdgeAudioCaptureRequest()),
      throwsStateError,
    );
    expect(adapter.starts, 1);
    expect(adapter.stops, 1);
    adapter.failStart = false;
    final recovered = await coordinator.startCapture(const AqliEdgeAudioCaptureRequest());
    expect(recovered.state, AqliEdgeAudioSessionState.recording);
    await coordinator.dispose();
    await adapter.controller.close();
  });

  test('source is subscribed lazily and consumer pause propagates upstream', () async {
    final adapter = _FakeAudioAdapter();
    final coordinator = AqliEdgeAudioCoordinator(adapter);
    final session = await coordinator.startCapture(const AqliEdgeAudioCaptureRequest());

    expect(adapter.controller.hasListener, isFalse);
    final received = <int>[];
    final subscription = session.frames.listen((frame) => received.add(frame.sequence));
    expect(adapter.controller.hasListener, isTrue);

    subscription.pause();
    expect(adapter.sourcePauses, 1);
    adapter.controller.add(_frame(0));
    await Future<void>.delayed(Duration.zero);
    expect(received, isEmpty);

    subscription.resume();
    expect(adapter.sourceResumes, 1);
    adapter.controller.add(_frame(1));
    await Future<void>.delayed(Duration.zero);
    expect(received, [1]);

    await subscription.cancel();
    expect(session.state, AqliEdgeAudioSessionState.cancelled);
    expect(adapter.stops, 1);
    await coordinator.dispose();
    await adapter.controller.close();
  });

  test('cancel is terminal and distinct from stop', () async {
    final adapter = _FakeAudioAdapter();
    final coordinator = AqliEdgeAudioCoordinator(adapter);
    final session = await coordinator.startCapture(const AqliEdgeAudioCaptureRequest());
    final events = <AqliEdgeAudioEventType>[];
    final eventSubscription = session.events.listen((event) => events.add(event.type));

    await session.cancel();
    expect(session.state, AqliEdgeAudioSessionState.cancelled);
    expect(events, contains(AqliEdgeAudioEventType.cancelled));
    expect(events, isNot(contains(AqliEdgeAudioEventType.stopped)));
    await session.cancel();
    expect(adapter.stops, 1);

    await eventSubscription.cancel();
    await coordinator.dispose();
    await adapter.controller.close();
  });

  test('session forwards frames and reports sequence gaps', () async {
    final adapter = _FakeAudioAdapter();
    final coordinator = AqliEdgeAudioCoordinator(adapter);
    final session = await coordinator.startCapture(const AqliEdgeAudioCaptureRequest());
    final received = <AqliEdgeAudioFrame>[];
    final gaps = <AqliEdgeAudioEvent>[];
    final done = Completer<void>();
    final frameSubscription = session.frames.listen((frame) {
      received.add(frame);
      if (received.length == 2) done.complete();
    });
    final eventSubscription = session.events.listen((event) {
      if (event.type == AqliEdgeAudioEventType.frameGap) gaps.add(event);
    });

    adapter.controller.add(_frame(0));
    adapter.controller.add(_frame(2));
    await done.future.timeout(const Duration(seconds: 1));
    expect(received, hasLength(2));
    expect(gaps.single.droppedFrames, 1);

    await session.stop();
    await frameSubscription.cancel();
    await eventSubscription.cancel();
    await coordinator.dispose();
    await adapter.controller.close();
  });
}
