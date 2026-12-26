import 'dart:async';
import 'dart:typed_data';

enum AqliEdgeAudioEncoding { pcmSigned16 }
enum AqliEdgeAudioSessionState { idle, starting, recording, stopping, stopped, failed, cancelled }
enum AqliEdgeAudioErrorCode { permissionDenied, permissionRestricted, unsupportedFormat, deviceUnavailable, sessionBusy, interrupted, bufferOverflow, resourceExhausted, initializationFailed, ioFailure, cancelled, platformFailure }
enum AqliEdgeAudioOverflowPolicy { failSession, dropNewest }

class AqliEdgeAudioFormat {
  const AqliEdgeAudioFormat({required this.sampleRateHz, required this.channelCount, this.encoding = AqliEdgeAudioEncoding.pcmSigned16, this.interleaved = true})
      : assert(sampleRateHz > 0), assert(channelCount == 1 || channelCount == 2);
  static const speechPcm16Mono = AqliEdgeAudioFormat(sampleRateHz: 16000, channelCount: 1);
  final int sampleRateHz;
  final int channelCount;
  final AqliEdgeAudioEncoding encoding;
  final bool interleaved;
  int get bytesPerSample => 2;
  int get bytesPerFrame => bytesPerSample * channelCount;
  void validate() {
    if (sampleRateHz < 8000 || sampleRateHz > 192000) throw ArgumentError.value(sampleRateHz, 'sampleRateHz');
    if (channelCount != 1 && channelCount != 2) throw ArgumentError.value(channelCount, 'channelCount');
  }
  Map<String, Object> toMap() => {'sampleRateHz': sampleRateHz, 'channelCount': channelCount, 'encoding': 'pcm-s16le', 'interleaved': interleaved};
  @override
  bool operator ==(Object other) => other is AqliEdgeAudioFormat && sampleRateHz == other.sampleRateHz && channelCount == other.channelCount && encoding == other.encoding && interleaved == other.interleaved;
  @override
  int get hashCode => Object.hash(sampleRateHz, channelCount, encoding, interleaved);
}

class AqliEdgeAudioFrame {
  AqliEdgeAudioFrame({required this.sequence, required this.timestampMicros, required this.format, required Uint8List pcm})
      : pcm = Uint8List.unmodifiableView(Uint8List.fromList(pcm)) {
    if (sequence < 0 || timestampMicros < 0) throw ArgumentError('Sequence and timestamp must be non-negative');
    format.validate();
    if (pcm.isEmpty || pcm.length % format.bytesPerFrame != 0) throw ArgumentError('PCM must contain complete sample frames');
  }
  final int sequence;
  final int timestampMicros;
  final AqliEdgeAudioFormat format;
  final Uint8List pcm;
  int get sampleFrameCount => pcm.length ~/ format.bytesPerFrame;
  Duration get duration => Duration(microseconds: sampleFrameCount * Duration.microsecondsPerSecond ~/ format.sampleRateHz);
}

class AqliEdgeAudioCaptureRequest {
  const AqliEdgeAudioCaptureRequest({this.format = AqliEdgeAudioFormat.speechPcm16Mono, this.frameDuration = const Duration(milliseconds: 20), this.maxQueuedFrames = 8, this.maxFrameBytes = 8192, this.overflowPolicy = AqliEdgeAudioOverflowPolicy.failSession});
  final AqliEdgeAudioFormat format;
  final Duration frameDuration;
  final int maxQueuedFrames;
  final int maxFrameBytes;
  final AqliEdgeAudioOverflowPolicy overflowPolicy;
  int get expectedFrameBytes => format.sampleRateHz * frameDuration.inMicroseconds ~/ Duration.microsecondsPerSecond * format.bytesPerFrame;
  int get maxBufferedBytes => maxQueuedFrames * maxFrameBytes;
  void validate() {
    format.validate();
    if (frameDuration.inMicroseconds <= 0 || frameDuration > const Duration(milliseconds: 100)) throw ArgumentError.value(frameDuration, 'frameDuration');
    if (maxQueuedFrames < 1 || maxQueuedFrames > 256) throw ArgumentError.value(maxQueuedFrames, 'maxQueuedFrames');
    if (maxFrameBytes < expectedFrameBytes || maxFrameBytes > 1024 * 1024) throw ArgumentError.value(maxFrameBytes, 'maxFrameBytes');
  }
}

enum AqliEdgeAudioEventType { started, frameGap, routeChanged, interrupted, resumed, stopped, cancelled }
class AqliEdgeAudioEvent {
  const AqliEdgeAudioEvent({required this.type, required this.timestampMicros, this.sequence, this.droppedFrames = 0, this.reason});
  final AqliEdgeAudioEventType type;
  final int timestampMicros;
  final int? sequence;
  final int droppedFrames;
  final String? reason;
}

class AqliEdgeAudioException implements Exception {
  const AqliEdgeAudioException(this.code, this.message, {this.cause});
  final AqliEdgeAudioErrorCode code;
  final String message;
  final Object? cause;
  @override
  String toString() => 'AqliEdgeAudioException($code): $message';
}

/// Platform adapters own OS permission, hardware negotiation and native buffers.
///
/// The adapter must enforce request.maxQueuedFrames and request.maxFrameBytes
/// before a frame crosses the platform boundary. The returned stream must
/// propagate pause/resume to its producer (or to a bounded native ring buffer),
/// and must never retain unbounded PCM while Dart has no frame listener.
/// stopCapture must complete only after the native producer is quiescent.
abstract interface class AqliEdgeAudioAdapter {
  Future<Stream<AqliEdgeAudioFrame>> startCapture(AqliEdgeAudioCaptureRequest request);
  Future<void> stopCapture();
}

/// Single-owner capture coordinator. All lifecycle mutations are serialized.
class AqliEdgeAudioCoordinator {
  AqliEdgeAudioCoordinator(this._adapter);
  final AqliEdgeAudioAdapter _adapter;
  AqliEdgeAudioSession? _active;
  Future<void> _tail = Future<void>.value();
  bool _disposed = false;

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  Future<AqliEdgeAudioSession> startCapture(AqliEdgeAudioCaptureRequest request) => _serial(() async {
    if (_disposed) throw StateError('Audio coordinator is disposed');
    if (_active != null && !_active!.isTerminal) throw const AqliEdgeAudioException(AqliEdgeAudioErrorCode.sessionBusy, 'A capture session is already active');
    request.validate();
    final session = AqliEdgeAudioSession._(this, request);
    _active = session;
    try {
      await session._start();
      return session;
    } catch (_) {
      // Roll back partial native acquisition before releasing the coordinator lease.
      try { await _adapter.stopCapture(); } catch (_) { /* preserve startup cause */ }
      session._markFailed();
      if (identical(_active, session)) _active = null;
      rethrow;
    }
  });

  Future<void> _stop(AqliEdgeAudioSession session, {required AqliEdgeAudioSessionState terminalState}) => _serial(() async {
    if (!identical(_active, session)) return;
    try {
      await _adapter.stopCapture();
      session._markTerminal(terminalState);
    } catch (error) {
      session._markFailed();
      rethrow;
    } finally {
      _active = null;
    }
  });

  Future<void> dispose() => _serial(() async {
    if (_disposed) return;
    _disposed = true;
    final session = _active;
    if (session != null && !session.isTerminal) {
      try { await _adapter.stopCapture(); session._markTerminal(AqliEdgeAudioSessionState.stopped); }
      catch (_) { session._markFailed(); rethrow; }
      finally { _active = null; }
    }
  });
}

class AqliEdgeAudioSession {
  AqliEdgeAudioSession._(this._owner, this.request);
  final AqliEdgeAudioCoordinator _owner;
  final AqliEdgeAudioCaptureRequest request;
  late final StreamController<AqliEdgeAudioFrame> _frames = StreamController<AqliEdgeAudioFrame>(
    sync: true,
    onListen: _attachSource,
    onPause: _pauseSource,
    onResume: _resumeSource,
    onCancel: _onFramesCancelled,
  );
  final StreamController<AqliEdgeAudioEvent> _events = StreamController<AqliEdgeAudioEvent>.broadcast();
  AqliEdgeAudioSessionState _state = AqliEdgeAudioSessionState.idle;
  Stream<AqliEdgeAudioFrame>? _source;
  StreamSubscription<AqliEdgeAudioFrame>? _subscription;
  Future<void>? _stopFuture;
  int? _lastSequence;
  int? _lastTimestampMicros;
  bool _consumerPaused = false;
  AqliEdgeAudioSessionState get state => _state;
  Stream<AqliEdgeAudioFrame> get frames => _frames.stream;
  Stream<AqliEdgeAudioEvent> get events => _events.stream;
  bool get isTerminal => _state == AqliEdgeAudioSessionState.stopped || _state == AqliEdgeAudioSessionState.failed || _state == AqliEdgeAudioSessionState.cancelled;

  Future<void> _start() async {
    if (_state != AqliEdgeAudioSessionState.idle) throw StateError('Session can only start once');
    _state = AqliEdgeAudioSessionState.starting;
    try {
      _source = await _owner._adapter.startCapture(request);
      if (_state != AqliEdgeAudioSessionState.starting) return;
      _state = AqliEdgeAudioSessionState.recording;
      _events.add(const AqliEdgeAudioEvent(type: AqliEdgeAudioEventType.started, timestampMicros: 0));
      if (_frames.hasListener) _attachSource();
    } catch (_) {
      _state = AqliEdgeAudioSessionState.failed;
      await _frames.close();
      await _events.close();
      rethrow;
    }
  }

  /// Source subscription is lazy: Dart does not accumulate PCM before a consumer
  /// listens. Pausing the consumer pauses the adapter subscription immediately.
  void _attachSource() {
    if (_state != AqliEdgeAudioSessionState.recording || _subscription != null || _source == null) return;
    _subscription = _source!.listen((frame) {
      if (_state != AqliEdgeAudioSessionState.recording) return;
      if (frame.format != request.format || frame.pcm.length > request.maxFrameBytes) {
        _fail(const AqliEdgeAudioException(AqliEdgeAudioErrorCode.unsupportedFormat, 'Adapter emitted a frame outside negotiated format or bounds'));
        return;
      }
      if ((_lastSequence != null && frame.sequence <= _lastSequence!) ||
          (_lastTimestampMicros != null && frame.timestampMicros < _lastTimestampMicros!)) {
        _fail(const AqliEdgeAudioException(AqliEdgeAudioErrorCode.platformFailure, 'Adapter emitted non-monotonic frame metadata'));
        return;
      }
      if (_lastSequence != null && frame.sequence > _lastSequence! + 1) {
        _events.add(AqliEdgeAudioEvent(type: AqliEdgeAudioEventType.frameGap, timestampMicros: frame.timestampMicros, sequence: frame.sequence, droppedFrames: frame.sequence - _lastSequence! - 1));
      }
      _lastSequence = frame.sequence;
      _lastTimestampMicros = frame.timestampMicros;
      _frames.add(frame);
    }, onError: (Object error, StackTrace stack) {
      _fail(AqliEdgeAudioException(AqliEdgeAudioErrorCode.ioFailure, 'Audio capture stream failed', cause: error));
    }, onDone: () {
      if (_state == AqliEdgeAudioSessionState.recording) unawaited(stop());
    });
    if (_consumerPaused) _subscription!.pause();
  }

  void _pauseSource() {
    _consumerPaused = true;
    _subscription?.pause();
  }

  void _resumeSource() {
    _consumerPaused = false;
    _subscription?.resume();
  }

  Future<void> _onFramesCancelled() async {
    if (_state == AqliEdgeAudioSessionState.recording) await cancel();
  }

  Future<void> stop() => _terminate(AqliEdgeAudioSessionState.stopped);

  Future<void> cancel() => _terminate(AqliEdgeAudioSessionState.cancelled);

  Future<void> _terminate(AqliEdgeAudioSessionState terminalState) {
    if (_stopFuture != null) return _stopFuture!;
    if (isTerminal) return Future<void>.value();
    _stopFuture = _terminateInternal(terminalState);
    return _stopFuture!;
  }

  Future<void> _terminateInternal(AqliEdgeAudioSessionState terminalState) async {
    _state = AqliEdgeAudioSessionState.stopping;
    await _subscription?.cancel();
    await _owner._stop(this, terminalState: terminalState);
  }

  void _fail(Object error) {
    if (isTerminal) return;
    _state = AqliEdgeAudioSessionState.failed;
    _events.add(AqliEdgeAudioEvent(type: AqliEdgeAudioEventType.interrupted, timestampMicros: 0, reason: error.toString()));
    unawaited(_frames.close());
    unawaited(_events.close());
    unawaited(_owner._stop(this, terminalState: AqliEdgeAudioSessionState.failed).catchError((Object _) {}));
  }

  void _markFailed() {
    if (_state == AqliEdgeAudioSessionState.stopped || _state == AqliEdgeAudioSessionState.cancelled) return;
    _state = AqliEdgeAudioSessionState.failed;
    if (!_frames.isClosed) unawaited(_frames.close());
    if (!_events.isClosed) unawaited(_events.close());
  }

  void _markTerminal(AqliEdgeAudioSessionState terminalState) {
    if (_state == AqliEdgeAudioSessionState.failed) return;
    _state = terminalState;
    if (terminalState == AqliEdgeAudioSessionState.cancelled) {
      _events.add(const AqliEdgeAudioEvent(type: AqliEdgeAudioEventType.cancelled, timestampMicros: 0));
    } else {
      _events.add(const AqliEdgeAudioEvent(type: AqliEdgeAudioEventType.stopped, timestampMicros: 0));
    }
    if (!_frames.isClosed) unawaited(_frames.close());
    if (!_events.isClosed) unawaited(_events.close());
  }
}
