package dev.calyptra.pappus

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.speech.tts.Voice
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.Locale
import java.util.MissingResourceException

/**
 * Says the cues of a navigated route, through the text-to-speech engine set on
 * the device.
 *
 * No permission is needed, only the `TTS_SERVICE` entry under `<queries>` in
 * the manifest, without which Android 11 and later hide the engines. The engine
 * is another app, and some of its voices send the text to a server: only a
 * voice the engine declares to work offline is ever used, and without one
 * nothing is said. Other sound is turned down while a cue is said.
 */
class Speech(private val activity: Activity, messenger: BinaryMessenger) {
    companion object {
        const val CHANNEL = "dev.calyptra.pappus/speech"

        /** Android's text-to-speech settings, which have no public constant. */
        private const val TTS_SETTINGS = "com.android.settings.TTS_SETTINGS"
    }

    private val handler = Handler(Looper.getMainLooper())
    private val audio = activity.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()

    private var tts: TextToSpeech? = null

    /** Gives back the audio focus held for the text being said, if any. */
    private var releaseFocus: (() -> Unit)? = null

    /** The number of the text said last, as its utterance id. */
    private var utterance = 0

    init {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "open" -> open(call.arguments as String, result)
                "speak" -> result.success(speak(call.arguments as String))
                "close" -> {
                    close()
                    result.success(null)
                }
                "openSettings" -> {
                    openSettings()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    /**
     * Starts the engine for [language], an ISO 639-1 code, and answers `ready`,
     * `noEngine`, `noVoice` (none for the language that works offline), or
     * `closed` when it was closed before the engine answered.
     */
    private fun open(language: String, result: MethodChannel.Result) {
        close()
        lateinit var engine: TextToSpeech
        engine = TextToSpeech(activity.applicationContext) { status ->
            // Posted, since without an engine this is called by the constructor.
            handler.post {
                if (tts !== engine) {
                    result.success("closed")
                    return@post
                }
                val voice = if (status == TextToSpeech.SUCCESS) voiceFor(engine, language) else null
                if (voice != null && engine.setVoice(voice) == TextToSpeech.SUCCESS) {
                    engine.setAudioAttributes(attributes)
                    engine.setOnUtteranceProgressListener(listener)
                    result.success("ready")
                } else {
                    close()
                    result.success(if (status == TextToSpeech.SUCCESS) "noVoice" else "noEngine")
                }
            }
        }
        tts = engine
    }

    /**
     * The installed offline voice to say [language] with: the one set on the
     * device if it is one, else one of the device's own country, else the best.
     */
    private fun voiceFor(engine: TextToSpeech, language: String): Voice? {
        val wanted = iso3(Locale.forLanguageTag(language))
        // Engines have been seen to throw here, or to answer null.
        val (voices, preset) = try {
            engine.voices.orEmpty() to engine.defaultVoice
        } catch (_: Exception) {
            return null
        }
        val usable = voices.filterNotNull().filter {
            !it.isNetworkConnectionRequired &&
                TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED !in it.features.orEmpty() &&
                iso3(it.locale) == wanted
        }
        val here = Locale.getDefault()
        return usable.firstOrNull { it.name == preset?.name }
            ?: usable.maxWithOrNull(
                compareBy<Voice> { iso3(here) == wanted && it.locale.country == here.country }
                    .thenBy { it.quality }
                    .thenByDescending { it.latency }
            )
    }

    /** Engines name a language by two letters or by three. */
    private fun iso3(locale: Locale): String = try {
        locale.isO3Language
    } catch (_: MissingResourceException) {
        locale.language
    }

    /**
     * Says [text] in place of what is being said. False when the engine is
     * gone. While another app does not give way, as in a phone call, nothing is
     * said.
     */
    private fun speak(text: String): Boolean {
        val engine = tts ?: return false
        if (!takeFocus()) return true
        val id = (++utterance).toString()
        val said = engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, id) == TextToSpeech.SUCCESS
        if (!said) dropFocus()
        return said
    }

    private fun close() {
        tts?.shutdown()
        tts = null
        dropFocus()
    }

    /** Called with the activity, which may go without Dart closing first. */
    fun dispose() = close()

    private val listener = object : UtteranceProgressListener() {
        override fun onStart(utteranceId: String?) {}

        override fun onDone(utteranceId: String?) = ended(utteranceId)

        @Deprecated("Deprecated in Java")
        override fun onError(utteranceId: String?) = ended(utteranceId)

        override fun onStop(utteranceId: String?, interrupted: Boolean) = ended(utteranceId)

        /** Called off the main thread; a text replaced by the next keeps the focus for it. */
        private fun ended(id: String?) {
            handler.post { if (id == utterance.toString()) dropFocus() }
        }
    }

    private fun takeFocus(): Boolean {
        if (releaseFocus != null) return true
        val gain = AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK
        val answer: Int
        val release: () -> Unit
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val request = AudioFocusRequest.Builder(gain).setAudioAttributes(attributes).build()
            answer = audio.requestAudioFocus(request)
            release = { audio.abandonAudioFocusRequest(request) }
        } else {
            val ignored = AudioManager.OnAudioFocusChangeListener {}
            @Suppress("DEPRECATION")
            answer = audio.requestAudioFocus(ignored, AudioManager.STREAM_MUSIC, gain)
            @Suppress("DEPRECATION")
            release = { audio.abandonAudioFocus(ignored) }
        }
        if (answer != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) return false
        releaseFocus = release
        return true
    }

    private fun dropFocus() {
        releaseFocus?.invoke()
        releaseFocus = null
    }

    private fun openSettings() {
        try {
            activity.startActivity(Intent(TTS_SETTINGS))
        } catch (_: ActivityNotFoundException) {
            activity.startActivity(Intent(Settings.ACTION_SETTINGS))
        }
    }
}
