package com.harukoto.app

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioRouting
import android.media.AudioTimestamp
import android.media.AudioTrack
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

internal class LivePcmOutput(messenger: BinaryMessenger) {
    private val thread = HandlerThread("HarukotoLivePcm").apply { start() }
    private val worker = Handler(thread.looper)
    private val channel = MethodChannel(messenger, "com.harukoto.app/live_pcm_output")
    // Track access, deferred writes, and completion polling all use the same worker.
    private var current: OutputTrack? = null

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "prepare" -> {
                    val sampleRate = call.argument<Int>("sampleRate")
                    val channelCount = call.argument<Int>("channelCount")
                    if (!worker.post { result.success(prepare(sampleRate, channelCount)) }) {
                        result.success(false)
                    }
                }
                "feed" -> {
                    val bytes = call.arguments as? ByteArray
                    if (!worker.post { feed(bytes, result) }) result.success(false)
                }
                "playbackCompleted" -> {
                    if (!worker.post { waitForPlayback(PlaybackMark.COMPLETE, result) }) result.success(false)
                }
                "playbackStarted" -> {
                    if (!worker.post { waitForPlayback(PlaybackMark.START, result) }) result.success(false)
                }
                "release" -> {
                    if (!worker.post {
                            release()
                            result.success(null)
                        }) result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
        worker.post {
            release()
            thread.quitSafely()
        }
    }

    private fun prepare(sampleRate: Int?, channelCount: Int?): Boolean {
        release()
        if (sampleRate != SAMPLE_RATE || channelCount != 1) return false

        val minBytes = AudioTrack.getMinBufferSize(
            SAMPLE_RATE, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT,
        )
        if (minBytes <= 0) return false

        var candidate: AudioTrack? = null
        try {
            val audio = AudioTrack.Builder()
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build(),
                )
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setSampleRate(SAMPLE_RATE)
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                        .build(),
                )
                .setBufferSizeInBytes(minBytes)
                .setTransferMode(AudioTrack.MODE_STREAM)
                .build()
            candidate = audio
            check(audio.state == AudioTrack.STATE_INITIALIZED)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                // A short utterance can be smaller than the platform's default start threshold.
                audio.setStartThresholdInFrames(1)
            }
            val output = OutputTrack(audio)
            output.routingListener = AudioRouting.OnRoutingChangedListener {
                if (current === output) {
                    if (output.receivedRoutingCallback && output.routeId != null) {
                        invalidateConfirmation(output)
                    }
                    output.receivedRoutingCallback = true
                    updateRoute(output)
                }
            }
            audio.addOnRoutingChangedListener(output.routingListener, worker)
            current = output
            return true
        } catch (error: RuntimeException) {
            Log.w(TAG, "Unable to prepare live PCM output", error)
            runCatching { candidate?.release() }
            return false
        }
    }

    private fun feed(bytes: ByteArray?, result: MethodChannel.Result) {
        val output = current
        if (output == null) {
            result.success(false)
            return
        }
        if (bytes == null || bytes.isEmpty() || bytes.size % BYTES_PER_FRAME != 0 ||
            output.pendingFeed != null
        ) {
            invalidateConfirmation(output)
            result.success(false)
            return
        }

        val pending = PendingFeed(bytes, result, SystemClock.uptimeMillis() + WRITE_TIMEOUT_MS)
        output.pendingFeed = pending
        writeFrames(output, pending)
    }

    private fun writeFrames(output: OutputTrack, pending: PendingFeed) {
        if (current !== output || output.pendingFeed !== pending) return
        if (SystemClock.uptimeMillis() >= pending.deadline) {
            finishFeed(output, pending, false)
            return
        }

        val written = try {
            output.audio.write(
                pending.bytes, pending.offset, pending.bytes.size - pending.offset,
                AudioTrack.WRITE_NON_BLOCKING,
            )
        } catch (error: RuntimeException) {
            Log.w(TAG, "Unable to write live PCM frames", error)
            failOutput(output, pending, null)
            return
        }
        if (written < 0 || written % BYTES_PER_FRAME != 0) {
            failOutput(output, pending, written)
            return
        }
        if (written > 0 && output.startedAtNanos == null) {
            // Starting an empty track while the model generates its greeting
            // can underrun it. Restarting the track then sends a route callback
            // that invalidates playback confirmation on the first audio.
            try {
                output.startedAtNanos = System.nanoTime()
                output.audio.play()
            } catch (error: RuntimeException) {
                Log.w(TAG, "Unable to start live PCM output", error)
                failOutput(output, pending, null)
                return
            }
        }
        pending.offset += written
        output.writtenFrames += written / BYTES_PER_FRAME
        if (pending.offset == pending.bytes.size) {
            finishFeed(output, pending, true)
        } else {
            val delay = if (written == 0) WRITE_RETRY_MS else 0L
            worker.postDelayed({ writeFrames(output, pending) }, delay)
        }
    }

    private fun failOutput(output: OutputTrack, pending: PendingFeed, writeStatus: Int?) {
        // Detach this feed before release settles the other pending operation.
        // Dart treats a platform error as a request to use the fallback player.
        output.pendingFeed = null
        release()
        pending.result.error("PCM_OUTPUT_UNAVAILABLE", "Unable to write live PCM frames", writeStatus)
    }

    private fun finishFeed(output: OutputTrack, pending: PendingFeed, accepted: Boolean) {
        output.pendingFeed = null
        if (!accepted) invalidateConfirmation(output)
        pending.result.success(accepted)
        val wait = output.pendingWaits[PlaybackMark.COMPLETE]
        if (wait != null && wait.targetFrame == null) {
            snapshotAndPoll(output, wait)
        }
    }

    private fun waitForPlayback(mark: PlaybackMark, result: MethodChannel.Result) {
        val output = current
        if (output == null || !output.canConfirm) {
            result.success(false)
            return
        }
        finishWait(output, mark, false)
        val wait = PlaybackWait(mark, result, SystemClock.uptimeMillis() + PLAYBACK_TIMEOUT_MS)
        output.pendingWaits[mark] = wait
        if (mark == PlaybackMark.START) {
            // Do not wait for the whole first write. It may outlast the onset.
            wait.targetFrame = 1
            pollPlayback(output, wait)
        } else if (output.pendingFeed == null) {
            // Completion snapshots after any partially accepted write finishes.
            snapshotAndPoll(output, wait)
        }
    }

    private fun snapshotAndPoll(output: OutputTrack, wait: PlaybackWait) {
        if (output.writtenFrames !in 1..MAX_TIMESTAMP_FRAME) {
            finishWait(output, wait.mark, false)
            return
        }
        wait.targetFrame = output.writtenFrames
        pollPlayback(output, wait)
    }

    private fun pollPlayback(output: OutputTrack, wait: PlaybackWait) {
        if (current !== output || output.pendingWaits[wait.mark] !== wait) return
        if (!output.canConfirm || SystemClock.uptimeMillis() >= wait.deadline) {
            finishWait(output, wait.mark, false)
            return
        }

        val knownRoute = updateRoute(output)
        if (output.pendingWaits[wait.mark] !== wait) return
        val timestamp = wait.timestamp
        val targetFrame = requireNotNull(wait.targetFrame)
        val startedAtNanos = output.startedAtNanos
        val presented = knownRoute && startedAtNanos != null && output.writtenFrames >= targetFrame && runCatching {
            output.audio.playState == AudioTrack.PLAYSTATE_PLAYING &&
                output.audio.getTimestamp(timestamp) &&
                (timestamp.framePosition and MAX_TIMESTAMP_FRAME) >= targetFrame &&
                timestamp.nanoTime in startedAtNanos..System.nanoTime()
        }.getOrDefault(false)
        if (presented && updateRoute(output) && output.pendingWaits[wait.mark] === wait) {
            finishWait(output, wait.mark, true)
        } else if (output.pendingWaits[wait.mark] === wait) {
            worker.postDelayed({ pollPlayback(output, wait) }, PLAYBACK_POLL_MS)
        }
    }

    private fun updateRoute(output: OutputTrack): Boolean {
        val route = runCatching { output.audio.routedDevice?.id }.getOrNull()
        val previousRoute = output.routeId
        if (previousRoute != null && route != previousRoute) {
            invalidateConfirmation(output)
        }
        if (route != null) output.routeId = route
        return route != null && output.canConfirm
    }

    private fun invalidateConfirmation(output: OutputTrack) {
        output.canConfirm = false
        finishWait(output, PlaybackMark.START, false)
        finishWait(output, PlaybackMark.COMPLETE, false)
    }

    private fun finishWait(output: OutputTrack, mark: PlaybackMark, played: Boolean) {
        output.pendingWaits.remove(mark)?.result?.success(played)
    }

    private fun release() {
        val output = current ?: return
        current = null
        invalidateConfirmation(output)
        output.pendingFeed?.result?.success(false)
        output.pendingFeed = null
        runCatching { output.audio.removeOnRoutingChangedListener(output.routingListener) }
        runCatching { output.audio.release() }
    }

    private class OutputTrack(val audio: AudioTrack) {
        var startedAtNanos: Long? = null
        lateinit var routingListener: AudioRouting.OnRoutingChangedListener
        var writtenFrames = 0L
        var routeId: Int? = null
        var receivedRoutingCallback = false
        var canConfirm = true
        var pendingFeed: PendingFeed? = null
        val pendingWaits = mutableMapOf<PlaybackMark, PlaybackWait>()
    }

    private class PendingFeed(
        val bytes: ByteArray,
        val result: MethodChannel.Result,
        val deadline: Long,
        var offset: Int = 0,
    )

    private class PlaybackWait(
        val mark: PlaybackMark,
        val result: MethodChannel.Result,
        val deadline: Long,
        val timestamp: AudioTimestamp = AudioTimestamp(),
        var targetFrame: Long? = null,
    )

    private enum class PlaybackMark { START, COMPLETE }

    private companion object {
        const val TAG = "HarukotoLivePcm"
        const val SAMPLE_RATE = 24_000
        const val BYTES_PER_FRAME = 2
        const val MAX_TIMESTAMP_FRAME = 0xffff_ffffL
        const val WRITE_TIMEOUT_MS = 2000L
        const val WRITE_RETRY_MS = 5L
        const val PLAYBACK_TIMEOUT_MS = 4000L
        const val PLAYBACK_POLL_MS = 25L
    }
}
