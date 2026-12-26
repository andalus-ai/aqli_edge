package tech.kayys.aqli_edge

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Build
import android.os.SystemClock
import android.os.Handler
import android.os.Looper

/**
 * Demand-driven Android microphone capture.
 *
 * Dart requests exactly one frame at a time. This avoids an EventChannel
 * backlog when a Dart listener pauses; AudioRecord itself remains the only
 * producer-side buffer and is configured with a fixed buffer size.
 */
internal class AndroidAudioCapture {
    private var recorder: AudioRecord? = null
    private var sampleRateHz = 0
    private var channelCount = 0
    private var frameBytes = 0
    private var sequence = 0L
    private var generation = 0L
    private var audioManager: AudioManager? = null
    private var audioFocusHeld = false
    private var audioFocusRequest: AudioFocusRequest? = null
    private var terminalFailure: AudioCaptureException? = null
    private var routedInputDeviceId: Int? = null
    private var audioDeviceCallbackRegistered = false
    private val audioDeviceCallback = object : AudioDeviceCallback() {
        override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>) {
            val routeRemoved = synchronized(this@AndroidAudioCapture) {
                val activeRoute = routedInputDeviceId
                if (activeRoute == null) {
                    removedDevices.any { it.isSource }
                } else {
                    removedDevices.any { it.isSource && it.id == activeRoute }
                }
            }
            if (routeRemoved) {
                stopForInterruption(
                    "AQLI_EDGE_AUDIO_DEVICE_UNAVAILABLE",
                    "The active microphone input route was disconnected or could not be verified"
                )
            }
        }
    }
    private val audioFocusListener = AudioManager.OnAudioFocusChangeListener { change ->
        if (change <= AudioManager.AUDIOFOCUS_LOSS_TRANSIENT) {
            stopForInterruption(
                "AQLI_EDGE_AUDIO_INTERRUPTED",
                "Audio focus was lost while microphone capture was active"
            )
        }
    }

    @Synchronized
    fun start(context: Context, arguments: Map<*, *>): Map<String, Any> {
        if (recorder != null) throw AudioCaptureException("AQLI_EDGE_AUDIO_SESSION_BUSY", "An Android capture session is already active")
        if (context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            throw AudioCaptureException("AQLI_EDGE_AUDIO_PERMISSION_DENIED", "Microphone permission has not been granted by the host application")
        }
        val requestedRate = (arguments["sampleRateHz"] as? Number)?.toInt() ?: 16000
        val requestedChannels = (arguments["channelCount"] as? Number)?.toInt() ?: 1
        val requestedFrameBytes = (arguments["frameBytes"] as? Number)?.toInt()
            ?: (requestedRate * 20 / 1000 * requestedChannels * 2)
        val maxFrameBytes = (arguments["maxFrameBytes"] as? Number)?.toInt() ?: 8192
        if (requestedRate !in 8000..48000 || requestedChannels !in 1..2 ||
            requestedFrameBytes <= 0 || requestedFrameBytes > maxFrameBytes ||
            requestedFrameBytes % (requestedChannels * 2) != 0) {
            throw AudioCaptureException("AQLI_EDGE_AUDIO_UNSUPPORTED_FORMAT", "Requested PCM16 format or frame size is unsupported")
        }
        val channelMask = if (requestedChannels == 1) AudioFormat.CHANNEL_IN_MONO else AudioFormat.CHANNEL_IN_STEREO
        val minBuffer = AudioRecord.getMinBufferSize(requestedRate, channelMask, AudioFormat.ENCODING_PCM_16BIT)
        if (minBuffer <= 0) throw AudioCaptureException("AQLI_EDGE_AUDIO_UNSUPPORTED_FORMAT", "Android does not support the requested sample rate/channel configuration")
        val nativeBufferBytes = maxOf(minBuffer, requestedFrameBytes * 2)
        val manager = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            ?: throw AudioCaptureException("AQLI_EDGE_AUDIO_INITIALIZATION_FAILED", "Android AudioManager is unavailable")
        acquireAudioFocus(manager)
        val candidate = try {
            AudioRecord(
                MediaRecorder.AudioSource.VOICE_RECOGNITION,
                requestedRate,
                channelMask,
                AudioFormat.ENCODING_PCM_16BIT,
                nativeBufferBytes
            )
        } catch (error: Throwable) {
            abandonAudioFocus()
            throw error
        }
        if (candidate.state != AudioRecord.STATE_INITIALIZED) {
            candidate.release()
            abandonAudioFocus()
            throw AudioCaptureException("AQLI_EDGE_AUDIO_DEVICE_UNAVAILABLE", "Android AudioRecord could not be initialized")
        }
        try {
            candidate.startRecording()
            if (candidate.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
                throw AudioCaptureException("AQLI_EDGE_AUDIO_INITIALIZATION_FAILED", "Android AudioRecord did not enter recording state")
            }
        } catch (error: Throwable) {
            candidate.release()
            abandonAudioFocus()
            throw error
        }
        try {
            manager.registerAudioDeviceCallback(audioDeviceCallback, Handler(Looper.getMainLooper()))
            audioDeviceCallbackRegistered = true
        } catch (error: Throwable) {
            runCatching { candidate.stop() }
            candidate.release()
            abandonAudioFocus()
            throw AudioCaptureException(
                "AQLI_EDGE_AUDIO_INITIALIZATION_FAILED",
                "Could not monitor Android microphone route changes: ${error.message}"
            )
        }
        terminalFailure = null
        recorder = candidate
        audioManager = manager
        routedInputDeviceId = candidate.routedDevice?.takeIf { it.isSource }?.id
        sampleRateHz = requestedRate
        channelCount = requestedChannels
        frameBytes = requestedFrameBytes
        sequence = 0L
        return mapOf(
            "sampleRateHz" to sampleRateHz,
            "channelCount" to channelCount,
            "encoding" to "pcm-s16le",
            "frameBytes" to frameBytes,
            "nativeBufferBytes" to nativeBufferBytes
        )
    }

    private fun acquireAudioFocus(manager: AudioManager) {
        val result = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build()
                )
                .setOnAudioFocusChangeListener(audioFocusListener, Handler(Looper.getMainLooper()))
                .setWillPauseWhenDucked(true)
                .build()
            val status = manager.requestAudioFocus(request)
            if (status == AudioManager.AUDIOFOCUS_REQUEST_GRANTED) {
                audioFocusRequest = request
            }
            status
        } else {
            manager.requestAudioFocus(
                audioFocusListener,
                AudioManager.STREAM_VOICE_CALL,
                AudioManager.AUDIOFOCUS_GAIN_TRANSIENT
            )
        }
        if (result != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) {
            audioFocusRequest = null
            throw AudioCaptureException("AQLI_EDGE_AUDIO_INTERRUPTED", "Android audio focus was not granted")
        }
        audioManager = manager
        audioFocusHeld = true
    }

    fun readFrame(): Map<String, Any> {
        val snapshot = synchronized(this) {
            terminalFailure?.let { throw it }
            val active = recorder ?: throw AudioCaptureException("AQLI_EDGE_AUDIO_SESSION_NOT_ACTIVE", "No active Android capture session")
            Triple(active, frameBytes, generation)
        }
        val active = snapshot.first
        val expectedBytes = snapshot.second
        val sessionGeneration = snapshot.third
        val payload = ByteArray(expectedBytes)
        var offset = 0
        while (offset < payload.size) {
            synchronized(this) {
                terminalFailure?.let { throw it }
                if (recorder !== active || generation != sessionGeneration) {
                    throw AudioCaptureException("AQLI_EDGE_AUDIO_CANCELLED", "Audio capture was stopped while a frame was being read")
                }
            }
            val count = active.read(payload, offset, payload.size - offset, AudioRecord.READ_NON_BLOCKING)
            when {
                count > 0 -> offset += count
                count == AudioRecord.ERROR_DEAD_OBJECT ->
                    throw AudioCaptureException("AQLI_EDGE_AUDIO_DEVICE_UNAVAILABLE", "Audio input device was disconnected")
                count < 0 ->
                    throw AudioCaptureException("AQLI_EDGE_AUDIO_IO_FAILURE", "AudioRecord read failed with code $count")
                else -> Thread.sleep(2)
            }
        }
        val currentSequence = synchronized(this) {
            terminalFailure?.let { throw it }
            if (recorder !== active || generation != sessionGeneration) {
                throw AudioCaptureException("AQLI_EDGE_AUDIO_CANCELLED", "Audio capture was stopped while a frame was being read")
            }
            sequence++
        } - 1
        return mapOf(
            "sequence" to currentSequence,
            "timestampMicros" to (SystemClock.elapsedRealtimeNanos() / 1000L),
            "pcm" to payload
        )
    }

    private fun stopForInterruption(code: String, message: String) {
        synchronized(this) {
            if (recorder == null) return
            terminalFailure = AudioCaptureException(code, message)
            val active = recorder
            recorder = null
            generation++
            if (active != null) {
                runCatching { if (active.recordingState == AudioRecord.RECORDSTATE_RECORDING) active.stop() }
                runCatching { active.release() }
            }
            unregisterAudioDeviceCallback()
            abandonAudioFocus()
            sampleRateHz = 0
            channelCount = 0
            frameBytes = 0
        }
    }

    private fun unregisterAudioDeviceCallback() {
        if (!audioDeviceCallbackRegistered) return
        runCatching { audioManager?.unregisterAudioDeviceCallback(audioDeviceCallback) }
        audioDeviceCallbackRegistered = false
        routedInputDeviceId = null
    }

    private fun abandonAudioFocus() {
        if (!audioFocusHeld) return
        val manager = audioManager
        if (manager != null) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                audioFocusRequest?.let { manager.abandonAudioFocusRequest(it) }
            } else {
                manager.abandonAudioFocus(audioFocusListener)
            }
        }
        audioFocusRequest = null
        audioFocusHeld = false
        audioManager = null
    }

    @Synchronized
    fun stop() {
        val active = recorder ?: return
        recorder = null
        generation++
        runCatching { if (active.recordingState == AudioRecord.RECORDSTATE_RECORDING) active.stop() }
        runCatching { active.release() }
        unregisterAudioDeviceCallback()
        abandonAudioFocus()
        terminalFailure = null
        sampleRateHz = 0
        channelCount = 0
        frameBytes = 0
    }
}

internal class AudioCaptureException(val code: String, message: String) : Exception(message)
