import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../../aqli_edge_audio.dart';

/// Android implementation of [AqliEdgeAudioAdapter].
///
/// Uses pull-based binary frame transport: Dart requests one frame only when
/// the stream has demand. A paused consumer therefore cannot create an
/// unbounded EventChannel or platform-message backlog.
class AqliEdgeAndroidAudioAdapter implements AqliEdgeAudioAdapter {
  AqliEdgeAndroidAudioAdapter({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('aqli_edge');

  final MethodChannel _channel;
  bool _active = false;
  StreamController<AqliEdgeAudioFrame>? _controller;
  bool _paused = false;
  bool _pumping = false;
  AqliEdgeAudioFrame? _pendingFrame;

  @override
  Future<Stream<AqliEdgeAudioFrame>> startCapture(
    AqliEdgeAudioCaptureRequest request,
  ) async {
    request.validate();
    if (_active) {
      throw const AqliEdgeAudioException(
        AqliEdgeAudioErrorCode.sessionBusy,
        'Android capture is already active',
      );
    }
    try {
      await _channel.invokeMapMethod<Object?, Object?>(
        'audioStartCapture',
        <String, Object>{
          ...request.format.toMap(),
          'frameBytes': request.expectedFrameBytes,
          'maxFrameBytes': request.maxFrameBytes,
          'maxQueuedFrames': request.maxQueuedFrames,
          'overflowPolicy': request.overflowPolicy.name,
        },
      );
      _active = true;
    } on PlatformException catch (error) {
      throw _mapPlatformError(error);
    }

    late final StreamController<AqliEdgeAudioFrame> controller;
    controller = StreamController<AqliEdgeAudioFrame>(
      sync: true,
      onListen: () {
        _paused = false;
        unawaited(_pump());
      },
      onPause: () {
        _paused = true;
      },
      onResume: () {
        _paused = false;
        final pending = _pendingFrame;
        _pendingFrame = null;
        if (pending != null && !controller.isClosed) controller.add(pending);
        unawaited(_pump());
      },
      onCancel: () async {
        await stopCapture();
      },
    );
    _controller = controller;
    return controller.stream;
  }

  Future<void> _pump() async {
    if (_pumping || !_active || _paused) return;
    _pumping = true;
    try {
      while (_active && !_paused && !(_controller?.isClosed ?? true)) {
        final frame = await _channel.invokeMapMethod<Object?, Object?>(
          'audioReadFrame',
        );
        if (!_active || frame == null) break;
        final pcm = frame['pcm'];
        if (pcm is! Uint8List) {
          throw const AqliEdgeAudioException(
            AqliEdgeAudioErrorCode.platformFailure,
            'Android returned an invalid PCM frame payload',
          );
        }
        final value = AqliEdgeAudioFrame(
          sequence: (frame['sequence'] as num).toInt(),
          timestampMicros: (frame['timestampMicros'] as num).toInt(),
          format: AqliEdgeAudioFormat(
            sampleRateHz: (await _currentFormat()).sampleRateHz,
            channelCount: (await _currentFormat()).channelCount,
          ),
          pcm: pcm,
        );
        if (_paused) {
          _pendingFrame = value;
          break;
        }
        _controller?.add(value);
      }
    } on PlatformException catch (error) {
      _controller?.addError(_mapPlatformError(error));
      await stopCapture();
      await _controller?.close();
    } catch (error, stack) {
      _controller?.addError(error, stack);
      await stopCapture();
      await _controller?.close();
    } finally {
      _pumping = false;
      if (_active && !_paused && !(_controller?.isClosed ?? true)) {
        // A resume can race the completion of the in-flight platform read.
        scheduleMicrotask(() => unawaited(_pump()));
      }
    }
  }

  AqliEdgeAudioFormat? _format;
  Future<AqliEdgeAudioFormat> _currentFormat() async =>
      _format ??= AqliEdgeAudioFormat.speechPcm16Mono;

  @override
  Future<void> stopCapture() async {
    if (!_active) return;
    _active = false;
    _pendingFrame = null;
    try {
      await _channel.invokeMethod<void>('audioStopCapture');
    } on PlatformException {
      // Preserve idempotent cleanup; the coordinator reports stop failures
      // through its lifecycle path when the platform call is made directly.
      rethrow;
    } finally {
      _format = null;
    }
  }

  AqliEdgeAudioException _mapPlatformError(PlatformException error) {
    final code = switch (error.code) {
      'AQLI_EDGE_AUDIO_PERMISSION_DENIED' =>
        AqliEdgeAudioErrorCode.permissionDenied,
      'AQLI_EDGE_AUDIO_UNSUPPORTED_FORMAT' =>
        AqliEdgeAudioErrorCode.unsupportedFormat,
      'AQLI_EDGE_AUDIO_DEVICE_UNAVAILABLE' =>
        AqliEdgeAudioErrorCode.deviceUnavailable,
      'AQLI_EDGE_AUDIO_SESSION_BUSY' =>
        AqliEdgeAudioErrorCode.sessionBusy,
      'AQLI_EDGE_AUDIO_BUFFER_OVERFLOW' =>
        AqliEdgeAudioErrorCode.bufferOverflow,
      'AQLI_EDGE_AUDIO_IO_FAILURE' => AqliEdgeAudioErrorCode.ioFailure,
      _ => AqliEdgeAudioErrorCode.platformFailure,
    };
    return AqliEdgeAudioException(code, error.message ?? error.code, cause: error);
  }
}
