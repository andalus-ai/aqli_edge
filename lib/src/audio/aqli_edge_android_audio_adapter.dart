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
  Future<void>? _stopFuture;
  AqliEdgeAudioFrame? _pendingFrame;

  @override
  Future<Stream<AqliEdgeAudioFrame>> startCapture(
    AqliEdgeAudioCaptureRequest request,
  ) async {
    request.validate();
    if (_active || _stopFuture != null) {
      throw const AqliEdgeAudioException(
        AqliEdgeAudioErrorCode.sessionBusy,
        'Android capture is already active',
      );
    }
    try {
      final permissionGranted = await _channel.invokeMethod<bool>(
        'audioRequestPermission',
      );
      if (permissionGranted != true) {
        throw const AqliEdgeAudioException(
          AqliEdgeAudioErrorCode.permissionDenied,
          'Microphone permission was not granted',
        );
      }
      final negotiated = await _channel.invokeMapMethod<Object?, Object?>(
        'audioStartCapture',
        <String, Object>{
          ...request.format.toMap(),
          'frameBytes': request.expectedFrameBytes,
          'maxFrameBytes': request.maxFrameBytes,
          'maxQueuedFrames': request.maxQueuedFrames,
          'overflowPolicy': request.overflowPolicy.name,
        },
      );
      if (negotiated == null ||
          negotiated['sampleRateHz'] != request.format.sampleRateHz ||
          negotiated['channelCount'] != request.format.channelCount ||
          negotiated['encoding'] != 'pcm-s16le' ||
          negotiated['frameBytes'] != request.expectedFrameBytes) {
        // Native startup may already have acquired the microphone. Roll it
        // back before exposing a stream with an unverified format contract.
        await _channel.invokeMethod<void>('audioStopCapture');
        throw const AqliEdgeAudioException(
          AqliEdgeAudioErrorCode.unsupportedFormat,
          'Android did not confirm the requested PCM capture format',
        );
      }
      _active = true;
      _format = request.format;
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
          format: _format!,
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
      // If pause/resume raced an in-flight read, flush its single retained
      // frame now and restart demand-driven reads.
      if (_active && !_paused && !(_controller?.isClosed ?? true)) {
        final pending = _pendingFrame;
        _pendingFrame = null;
        if (pending != null) _controller?.add(pending);
        scheduleMicrotask(() => unawaited(_pump()));
      }
    }
  }

  AqliEdgeAudioFormat? _format;

  @override
  Future<void> stopCapture() {
    if (_stopFuture != null) return _stopFuture!;
    if (!_active) return Future<void>.value();
    // Close the Dart-side demand gate before crossing the platform boundary;
    // no new read may be scheduled while native stop is in progress.
    _active = false;
    _pendingFrame = null;
    _format = null;
    final stopping = _channel.invokeMethod<void>('audioStopCapture');
    _stopFuture = stopping.whenComplete(() {
      _stopFuture = null;
    });
    return _stopFuture!;
  }

  AqliEdgeAudioException _mapPlatformError(PlatformException error) {
    final code = switch (error.code) {
      'AQLI_EDGE_AUDIO_PERMISSION_DENIED' =>
        AqliEdgeAudioErrorCode.permissionDenied,
      'AQLI_EDGE_AUDIO_PERMISSION_RESTRICTED' =>
        AqliEdgeAudioErrorCode.permissionRestricted,
      'AQLI_EDGE_AUDIO_UNSUPPORTED_FORMAT' =>
        AqliEdgeAudioErrorCode.unsupportedFormat,
      'AQLI_EDGE_AUDIO_DEVICE_UNAVAILABLE' =>
        AqliEdgeAudioErrorCode.deviceUnavailable,
      'AQLI_EDGE_AUDIO_SESSION_BUSY' =>
        AqliEdgeAudioErrorCode.sessionBusy,
      'AQLI_EDGE_AUDIO_BUFFER_OVERFLOW' =>
        AqliEdgeAudioErrorCode.bufferOverflow,
      'AQLI_EDGE_AUDIO_CANCELLED' => AqliEdgeAudioErrorCode.cancelled,
      'AQLI_EDGE_AUDIO_INTERRUPTED' => AqliEdgeAudioErrorCode.interrupted,
      'AQLI_EDGE_AUDIO_IO_FAILURE' => AqliEdgeAudioErrorCode.ioFailure,
      _ => AqliEdgeAudioErrorCode.platformFailure,
    };
    return AqliEdgeAudioException(code, error.message ?? error.code, cause: error);
  }
}
