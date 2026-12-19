package com.example.focus_app

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.media.MediaPlayer
import android.media.ToneGenerator
import android.net.Uri
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import kotlin.concurrent.thread
import kotlin.math.PI
import kotlin.math.sin
import kotlin.random.Random

object AmbientAudioPlayer {
    @Volatile
    private var track: AudioTrack? = null

    @Volatile
    private var mediaPlayer: MediaPlayer? = null

    @Volatile
    private var currentVolume: Float = 0.7f

    fun playCompletionChime(context: Context) {
        try {
            val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val manager = context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                manager?.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            }
            if (vibrator?.hasVibrator() == true) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    vibrator.vibrate(VibrationEffect.createOneShot(240L, VibrationEffect.DEFAULT_AMPLITUDE))
                } else {
                    @Suppress("DEPRECATION")
                    vibrator.vibrate(240L)
                }
            }
        } catch (_: Exception) {
            // Ignore vibration failures safely.
        }

        thread(start = true, isDaemon = true) {
            try {
                val tone = ToneGenerator(AudioManager.STREAM_NOTIFICATION, 75)
                tone.startTone(ToneGenerator.TONE_PROP_BEEP2, 320)
                Thread.sleep(400)
                tone.release()
            } catch (_: Exception) {
                // Ignore audio unavailability safely.
            }
        }
    }

    fun setVolume(volume: Double) {
        val clamped = volume.toFloat().coerceIn(0f, 1f)
        currentVolume = clamped
        try {
            track?.setVolume(clamped)
        } catch (_: Exception) {
        }
        try {
            mediaPlayer?.setVolume(clamped, clamped)
        } catch (_: Exception) {
        }
    }

    fun start(
        context: Context,
        mode: String,
        volume: Double = 0.7,
        customUri: String? = null,
    ) {
        stop()
        currentVolume = volume.toFloat().coerceIn(0f, 1f)
        if (mode == "off") return

        if (mode == "custom") {
            if (!customUri.isNullOrEmpty()) {
                startCustomFile(context, customUri)
            }
            return
        }

        val sampleRate = 16000
        val durationSec = when (mode) {
            "lofi" -> 8
            "fireplace", "forest" -> 4
            else -> 2
        }
        val sampleCount = sampleRate * durationSec
        val pcm = ShortArray(sampleCount)

        when (mode) {
            "rain" -> {
                val rng = Random(42)
                var filtered = 0.0
                for (i in 0 until sampleCount) {
                    val white = rng.nextDouble(-1.0, 1.0)
                    filtered = (filtered + 0.05 * white) / 1.05
                    pcm[i] = (filtered * 4600.0).toInt().coerceIn(-32767, 32767).toShort()
                }
            }
            "fireplace" -> {
                val rng = Random(77)
                var filtered = 0.0
                var crackle = 0.0
                for (i in 0 until sampleCount) {
                    val white = rng.nextDouble(-1.0, 1.0)
                    filtered = (filtered + 0.03 * white) / 1.03
                    if (rng.nextInt(950) == 0) {
                        crackle = rng.nextDouble(0.25, 0.9)
                    }
                    val pop = crackle * rng.nextDouble(-1.0, 1.0)
                    crackle *= 0.985
                    val mixed = filtered * 5200.0 + pop * 3600.0
                    pcm[i] = mixed.toInt().coerceIn(-32767, 32767).toShort()
                }
            }
            "forest" -> {
                val rng = Random(91)
                var filtered = 0.0
                val twoPi = 2.0 * PI
                for (i in 0 until sampleCount) {
                    val t = i.toDouble() / sampleRate.toDouble()
                    val white = rng.nextDouble(-1.0, 1.0)
                    filtered = (filtered + 0.035 * white) / 1.035
                    val breeze = 0.6 + 0.4 * sin(twoPi * 0.25 * t)
                    var bird = 0.0
                    val cycle = t % 4.0
                    if ((cycle > 0.7 && cycle < 0.92) || (cycle > 1.05 && cycle < 1.24)) {
                        val local = if (cycle < 1.0) (cycle - 0.7) else (cycle - 1.05)
                        val env = sin(PI * (local / 0.22)).coerceIn(0.0, 1.0)
                        val freq = 1850.0 + 420.0 * sin(local * 18.0)
                        bird = 2200.0 * env * sin(twoPi * freq * t)
                    }
                    val mixed = filtered * 3800.0 * breeze + bird
                    pcm[i] = mixed.toInt().coerceIn(-32767, 32767).toShort()
                }
            }
            "lofi" -> {
                val chords = arrayOf(
                    doubleArrayOf(174.61, 220.00, 261.63, 329.63),
                    doubleArrayOf(164.81, 196.00, 246.94, 293.66),
                    doubleArrayOf(146.83, 174.61, 220.00, 261.63),
                    doubleArrayOf(130.81, 164.81, 196.00, 246.94),
                )
                val twoPi = 2.0 * PI
                val samplesPerChord = sampleRate * 2
                for (i in 0 until sampleCount) {
                    val chordIdx = (i / samplesPerChord) % chords.size
                    val localT = (i % samplesPerChord).toDouble() / sampleRate.toDouble()
                    val attack = (localT / 0.16).coerceIn(0.0, 1.0)
                    val release = ((2.0 - localT) / 0.35).coerceIn(0.0, 1.0)
                    val env = attack * release
                    val notes = chords[chordIdx]
                    var sum = 0.0
                    for (f in notes) {
                        sum += sin(twoPi * f * localT) + 0.15 * sin(twoPi * (f * 2.0) * localT)
                    }
                    pcm[i] = ((sum / notes.size) * env * 3400.0).toInt().coerceIn(-32767, 32767).toShort()
                }
            }
            else -> {
                val twoPi = 2.0 * PI
                for (i in 0 until sampleCount) {
                    val t = i.toDouble() / sampleRate.toDouble()
                    val s = 0.6 * sin(twoPi * 220.0 * t) + 0.4 * sin(twoPi * 330.0 * t)
                    pcm[i] = (s * 1800.0).toInt().coerceIn(-32767, 32767).toShort()
                }
            }
        }

        try {
            val audioTrack = AudioTrack.Builder()
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build(),
                )
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setSampleRate(sampleRate)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                        .build(),
                )
                .setTransferMode(AudioTrack.MODE_STATIC)
                .setBufferSizeInBytes(pcm.size * 2)
                .build()

            audioTrack.write(pcm, 0, pcm.size)
            audioTrack.setLoopPoints(0, sampleCount, -1)
            audioTrack.setVolume(currentVolume)
            audioTrack.play()
            track = audioTrack
        } catch (_: Exception) {
            stop()
        }
    }

    private fun startCustomFile(context: Context, uriString: String) {
        try {
            val player = MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build(),
                )
                setDataSource(context, Uri.parse(uriString))
                isLooping = true
                setVolume(currentVolume, currentVolume)
                setOnPreparedListener { mp ->
                    try {
                        mp.setVolume(currentVolume, currentVolume)
                        mp.start()
                    } catch (_: Exception) {
                    }
                }
                setOnErrorListener { _, _, _ ->
                    stop()
                    true
                }
                prepareAsync()
            }
            mediaPlayer = player
        } catch (_: Exception) {
            stop()
        }
    }

    fun stop() {
        val currentTrack = track
        track = null
        if (currentTrack != null) {
            try {
                currentTrack.stop()
                currentTrack.release()
            } catch (_: Exception) {
            }
        }

        val currentPlayer = mediaPlayer
        mediaPlayer = null
        if (currentPlayer != null) {
            try {
                currentPlayer.stop()
            } catch (_: Exception) {
            }
            try {
                currentPlayer.release()
            } catch (_: Exception) {
            }
        }
    }
}
