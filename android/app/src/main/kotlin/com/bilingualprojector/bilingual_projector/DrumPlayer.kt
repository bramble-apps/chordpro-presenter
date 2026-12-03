package com.bilingualprojector.bilingual_projector

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import kotlin.math.max

/**
 * The drummer's sound on Android: the app renders the drums ahead of time
 * in blocks (lib/drummer) and they are written to one audio stream one
 * after another, so every hit lands on its exact sample. If the app falls
 * behind, a little silence keeps the stream going (and is left out of the
 * position, so the beat display stays with the sound).
 *
 * Channel `bp/drums`: `start` {rate}, `write` {pcm: 16-bit stereo},
 * `position` → frames heard, `stop`, `volume` {volume}.
 */
object DrumPlayer {
    @Volatile private var stream: Stream? = null
    @Volatile private var master = 0.8f

    fun attach(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "bp/drums")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        stream?.stop()
                        stream = Stream(call.argument<Int>("rate") ?: 44100).also { it.start() }
                        result.success(null)
                    }
                    "write" -> {
                        val pcm = call.argument<ByteArray>("pcm")
                        if (pcm != null) stream?.write(pcm)
                        result.success(null)
                    }
                    "position" -> result.success(stream?.position() ?: 0)
                    "stop" -> {
                        stream?.stop()
                        stream = null
                        result.success(null)
                    }
                    "volume" -> {
                        master = (call.argument<Double>("volume") ?: 0.8).toFloat()
                        stream?.volume(master)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    fun detach() {
        stream?.stop()
        stream = null
    }

    private class Stream(private val rate: Int) {
        private val queue = LinkedBlockingQueue<ShortArray>()
        private val track: AudioTrack
        @Volatile private var running = true
        @Volatile private var silence = 0L // silent frames written
        private val silent = ShortArray(rate / 100 * 2) // 10 ms

        init {
            val mask = AudioFormat.CHANNEL_OUT_STEREO
            val min = AudioTrack.getMinBufferSize(rate, mask, AudioFormat.ENCODING_PCM_16BIT)
            track = AudioTrack.Builder()
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setSampleRate(rate)
                        .setChannelMask(mask)
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .build()
                )
                .setTransferMode(AudioTrack.MODE_STREAM)
                .setBufferSizeInBytes(max(min, rate / 10 * 4)) // ~100 ms
                .build()
            track.setVolume(master)
        }

        fun start() {
            track.play()
            Thread({ run() }, "drums").start()
        }

        fun write(pcm: ByteArray) {
            val s = ShortArray(pcm.size / 2)
            ByteBuffer.wrap(pcm).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer().get(s)
            queue.add(s)
        }

        fun volume(v: Float) {
            try {
                track.setVolume(v)
            } catch (_: Exception) {
            }
        }

        /** Frames of the app's blocks heard so far. */
        fun position(): Int {
            val head = track.playbackHeadPosition.toLong() and 0xffffffffL
            return max(0L, head - silence).toInt()
        }

        fun stop() {
            running = false
        }

        private fun run() {
            try {
                while (running) {
                    val block = queue.poll(5, TimeUnit.MILLISECONDS)
                    if (block != null) {
                        track.write(block, 0, block.size)
                    } else if (running) {
                        track.write(silent, 0, silent.size)
                        silence += silent.size / 2
                    }
                }
            } finally {
                try {
                    track.pause()
                    track.flush()
                    track.release()
                } catch (_: Exception) {
                }
            }
        }
    }
}
