# M4 — Offline Audio Foundation

## Status

Implementation contract and delivery plan. This document defines the shared
audio foundation; it does not claim capture, streaming, STT or TTS is already
runnable on every target.

## Goal

Establish a reusable, offline-first audio subsystem for Android and iOS that
supports later speech recognition (M5), speech generation, voice activity
detection and multimodal orchestration (M8). M4 owns audio I/O and media
transport contracts, not speech-model implementations.

## Scope and boundaries

M4 delivers microphone permission and capture lifecycle; imported-file audio
input; normalized audio metadata and bounded PCM frame transport; timestamped
streaming events with sequence numbers and backpressure; cancellation,
pause/resume where supported, deterministic cleanup; playback primitives;
device capability diagnostics; and privacy-safe offline verification.

M4 does not deliver Whisper/model-specific ASR, TTS synthesis models, VAD
algorithms, diarization, cloud speech APIs, remote streaming, or implicit
network fallback. Those belong to later milestones or explicit integrations.

## Layering

    Flutter application
      |
    AqliEdgeAudio API (typed Dart contracts)
      |
    Audio coordinator (permission, lifecycle, routing, cancellation)
      |
    Platform audio adapters
      |                         |
    Android audio adapter       iOS audio adapter
      |                         |
    Native capture / playback primitives
      |
    Bounded PCM frame stream
      |
    M5 STT / VAD / M8 pipeline consumers

Keep platform-specific session management behind adapters. Do not expose
Android AudioRecord, iOS AVAudioEngine, native pointers, or platform channel
maps as public API. Reuse existing plugin/runtime boundaries.

## Canonical audio contracts

### Audio format

Every stream declares an immutable format descriptor: signed PCM encoding,
sample format (int16 initially; float32 only when justified), sample rate in
Hz, channel count/layout, interleaving, and frame duration or samples per frame.

The initial portable baseline is mono, 16 kHz, signed 16-bit PCM for speech
input. Adapters must explicitly convert hardware formats and report conversion.
Never silently reinterpret bytes using a different format.

### Audio frame

A frame contains a monotonically increasing sequence number, monotonic capture
timestamp, format identifier and bounded PCM bytes. Frames are immutable once
published. Payloads must not be serialized as JSON/base64 through method
channels. Use bounded native buffers/typed data transport and document buffer
ownership and lifetime.

### Capture session

A capture request declares desired format, frame duration, maximum queued
frames, permission behavior and audio-session policy. Session states are:
idle, requesting-permission, starting, recording, stopping, stopped, failed
and cancelled.

Only one owner may control a session. Duplicate starts, repeated stops,
dispose during startup and cancellation while recording must have deterministic
and idempotent outcomes. Permission denial/restriction is a structured failure,
not an empty successful stream.

### Playback

Playback accepts an explicit local source or bounded PCM stream with declared
format. It exposes start, pause, resume, stop and completion/error events.
Capture/playback routing must support explicit full-duplex, half-duplex or
exclusive-session behavior where available. Do not assume all devices support
simultaneous capture and playback.

## Streaming and resource policy

- Bound frame size, queue depth and total in-flight audio bytes at the adapter boundary.
- The Dart coordinator subscribes to the adapter stream only when a frame consumer listens; it does not accumulate pre-listener PCM.
- The Dart frame controller is synchronous and propagates consumer pause/resume to the adapter subscription. Adapters must translate pause into producer throttling or a fixed-capacity native ring buffer.
- The adapter must enforce maxQueuedFrames and maxFrameBytes before crossing the platform boundary. A native producer that cannot pause must apply the request overflow policy and surface sequence gaps or a typed buffer-overflow failure.
- Never allow an unbounded Dart stream or native queue.
- On overflow, pause capture where possible or report a dropped-frame/gap event;
  never silently present discontinuous audio as continuous.
- Propagate explicit cancellation and last-consumer cancellation to native capture and release buffers; cancellation is a distinct terminal state from a successful stop.
- Use monotonic timestamps for ordering; wall-clock time is metadata only.
- Handle route changes, interruptions, app lifecycle and device disconnection.
- Avoid unnecessary copies; document copies required for safe ownership.
- Keep CPU, battery and thermal overhead measurable and bounded.

## Privacy and offline guarantees

- Microphone access requires explicit OS permission and an application-
  initiated capture action.
- Audio is local by default. Do not upload, persist or retain audio beyond the
  active session unless the application explicitly requests a local file.
- No cloud speech provider or network fallback is part of this subsystem.
- Diagnostics and telemetry must never include raw audio or transcripts.
- Temporary buffers are cleared/released on stop, cancellation and failure
  where the platform/runtime permits.
- Tests must prove capture/playback and imported-file processing need no network.
  Microphone tests may require physical-device runners.



## Reliability and transaction semantics

Audio capture is a volatile real-time stream, not a database transaction. Do
not claim literal ACID durability for microphone frames. Apply the useful
transactional properties to lifecycle and resource ownership:

- **Atomicity:** session startup either reaches recording with all required
  resources acquired, or rolls back partial acquisition and reports failure.
  Stop/cancel is a single terminal transition; native resources are released
  even when cleanup reports an error.
- **Consistency:** every emitted frame matches the negotiated format, frame
  alignment, monotonic sequence/timestamp rules and configured size limits.
  Invalid frames fail closed; gaps are explicit events, never silently hidden.
- **Isolation:** one coordinator owns at most one active capture session unless
  a future multi-session policy explicitly models device sharing. Platform
  adapters serialize access to exclusive hardware resources and prevent
  callbacks from a prior session leaking into a later one.
- **Durability:** transient capture is intentionally non-durable. If an
  application requests recording persistence, it must use a separate explicit
  recording transaction: write to a temporary app-owned file, flush and
  validate metadata/checksum, then atomically publish/rename; interruption or
  failure leaves no apparently complete recording. Persistence is not part
  of the default capture API.

Lifecycle operations must be linearizable: concurrent start/stop/cancel/dispose
calls have one observable order, repeated terminal calls are idempotent, and
failure cannot leave the coordinator permanently marked busy. Adapter
contracts must define ownership transfer, cancellation completion, bounded
queues and cleanup guarantees. No frame may be delivered after the session
has reached a terminal state.

## Error model

Use stable categories: permission denied/restricted, unsupported format,
unavailable device, session busy, route/interruption, buffer overflow,
resource exhausted, initialization failed, I/O failed, cancelled and internal
platform failure. Preserve safe platform diagnostic codes without exposing
audio payloads or sensitive filesystem paths.

## Capability/readiness integration

Distinguish declared operation, adapter linked/packaged, requested
format/device supported, operation runnable, target-device verification, and
offline verification. A microphone permission declaration or native audio
library alone does not make capture runnable. Capture readiness is separate
from STT/TTS model readiness. Audio I/O must not mark STT/TTS verified.

## Delivery slices

### M4.1 — Audio contracts and coordinator

- Add typed format, frame, capture/playback request, session state, event and
  error contracts.
- Add a platform-neutral coordinator and adapter interfaces.
- Define bounded buffering, cancellation and ownership semantics.
- Subscribe lazily to the adapter stream, propagate consumer pause/resume and stop capture when the sole frame consumer cancels.
- Add deterministic host tests for validation, pause propagation, sequence gaps and lifecycle transitions.

### M4.2 — Android capture adapter

- Implement permission handling and capture using the Android audio stack.
- Convert to requested supported PCM format.
- Handle audio focus, route changes, interruptions and app lifecycle.
- Add emulator tests where possible and physical-device evidence.

#### M4.2 implementation slice

The initial Android adapter uses `AudioRecord` and a pull-based binary `MethodChannel` protocol (`audioStartCapture`, `audioReadFrame`, `audioStopCapture`). Dart requests one PCM frame only when its stream has demand; there is no EventChannel producer queue. At most one frame can be in flight across the platform boundary, while `AudioRecord` uses a fixed-size native buffer. Frame payloads use the codec's typed byte-array representation, never JSON/base64.

The plugin declares `RECORD_AUDIO` and requests runtime permission only in response to an application-initiated capture start. The host application remains responsible for rationale UX and the merged manifest declaration. The first slice supports exact-rate PCM16 mono/stereo capture at requested rates accepted by Android and rejects unsupported configurations rather than silently relabeling audio.

The adapter now requests runtime microphone permission through the plugin's `ActivityAware` bridge. The permission prompt is initiated only when the application explicitly starts capture; if no foreground Activity is attached, the adapter receives a typed permission-restricted failure. The host app still owns its rationale UX and must declare the permission in its merged manifest. After native startup, Dart verifies the returned sample rate, channel count, encoding and frame size against the request. A mismatch triggers immediate native rollback; the adapter never publishes a stream using an unconfirmed format. Native stop closes the Dart demand gate before awaiting platform cleanup, and native cancellation is mapped to the public typed `cancelled` error.

Native reads use non-blocking `AudioRecord.read` polling and a session generation token. `audioStopCapture` invalidates the generation and stops/releases the recorder directly rather than queueing behind the read executor; an in-flight read exits with a typed cancellation result. This avoids the previous deadlock where stop could wait behind a blocking read on the same single-thread executor.

Android capture now requests transient voice-communication audio focus before starting the microphone, using the `AudioFocusRequest`/`AudioAttributes` API on Android 8.0 and newer and the legacy request only on older supported versions and abandons focus on every startup rollback and normal stop path. A denied focus request fails startup with a typed interruption; focus loss during capture invalidates the native generation, releases the recorder/focus, and surfaces `AQLI_EDGE_AUDIO_INTERRUPTED` on the in-flight/next frame read. The Dart adapter maps that to `AqliEdgeAudioErrorCode.interrupted` and terminates the stream. This policy deliberately terminates rather than silently resuming capture after another app takes audio focus. The Android adapter also tracks the active routed input device and terminates capture with typed `deviceUnavailable` if that device is removed. If Android does not expose a verifiable active route, removal of any input device terminates capture conservatively rather than risking an unannounced microphone substitution. It does not silently switch microphones mid-session. Route addition/recovery and app lifecycle policy remain outstanding, along with automatic sample-rate conversion, physical-device verification, and iOS support. A read already in flight when Dart pauses may complete as one retained frame; further reads stop until resume, so in-flight PCM remains bounded to one frame. Concurrent Dart stop calls share one cleanup future; a start attempted while cleanup is pending is rejected, and a frame returned by a native read after stop has closed demand is discarded.

### M4.3 — iOS capture adapter

- Implement microphone permission and capture using AVAudioSession/
  AVAudioEngine.
- Handle session category/mode, route changes, interruptions and lifecycle.
- Add simulator tests where possible and physical-device evidence.

### M4.4 — Playback and imported audio

- Add local audio-file input with explicit format inspection.
- Add PCM playback and capture/playback coordination.
- Verify interruption, cancellation and resource cleanup.

### M4.5 — Streaming hardening and offline verification

- Add backpressure, dropped-frame/gap reporting and long-running soak tests.
- Verify no network dependency in airplane mode.
- Publish per-platform capability evidence only for tested operations.

## Acceptance criteria

- Dart analysis and existing tests pass.
- Host tests cover format validation, frame bounds, state transitions,
  cancellation, duplicate lifecycle calls and error mapping.
- Android and iOS adapters do not leak platform-specific types into public API.
- Capture emits correctly described, ordered PCM frames with bounded memory.
- Permission denial, interruption, route change and device loss are observable.
- Stop/cancel/dispose release native resources and terminate streams.
- Playback/capture behavior is explicit for supported routing modes.
- No network request occurs during capture, playback or local-file input.
- Capability manifests do not overstate STT/TTS readiness.
- Device evidence records platform, OS/device class, format, duration, queue
  limits, observed frame gaps and offline-test result.

## Suggested public API shape

Names are provisional until aligned with the repository's existing API:
AqliEdgeAudio entry point; immutable AqliEdgeAudioFormat; capture/playback
requests; AqliEdgeAudioSession lifecycle and streams; AqliEdgeAudioFrame with
bounded PCM payload, sequence and timestamp; typed events and errors.

Keep the first public API small. Do not add a generic plugin registry or expose
native engine objects. Preserve existing TTS/STT contracts while shared audio
I/O is introduced.
