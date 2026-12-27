package com.example.yunxu_learning_hakka

import android.Manifest.permission.RECORD_AUDIO
import android.content.pm.PackageManager.PERMISSION_GRANTED
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.Result
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val packQueue = Executors.newSingleThreadExecutor()
    private val recording by lazy { File(cacheDir, "shadowing.m4a") }
    private var recorder: MediaRecorder? = null
    private var player: MediaPlayer? = null
    private var playback: Result? = null
    private var permission: Result? = null
    private var foreground = false
    private val mainHandler = Handler(Looper.getMainLooper())
    private var tts: TextToSpeech? = null
    private var speechId: String? = null
    private var speechSequence = 0L
    private val speechTimeout = Runnable { finishSpeech(failed = true) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        recording.delete() // Discard any file left by an interrupted process.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hakka/voice")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "packDirectory", "packSha256" -> packQueue.execute {
                        try {
                            val directory = File(noBackupFilesDir, "voice-packs").canonicalFile
                            check(directory.mkdirs() || directory.isDirectory)
                            val value = if (call.method == "packDirectory") directory.path
                                else packHash(directory, call.arguments as String)
                            runOnUiThread { result.success(value) }
                        } catch (_: Exception) {
                            runOnUiThread { result.error("pack_io", "無法存取語音包", null) }
                        }
                    }
                    "speak" -> speak(call.arguments as? String, result)
                    "start" -> {
                        finishSpeech()
                        if (!foreground || permission != null || recorder != null) {
                            result.error("failed", "目前無法錄音", null)
                        } else if (checkSelfPermission(RECORD_AUDIO) == PERMISSION_GRANTED) {
                            startRecording(result)
                        } else {
                            permission = result
                            requestPermissions(arrayOf(RECORD_AUDIO), MIC_REQUEST)
                        }
                    }
                    "stop" -> {
                        val active = recorder
                        recorder = null
                        try {
                            checkNotNull(active).stop()
                            result.success(null)
                        } catch (_: RuntimeException) {
                            recording.delete()
                            result.error("failed", "無法完成錄音，請再試一次", null)
                        } finally {
                            active?.release()
                        }
                    }
                    "sample" -> play(call.arguments as? String, result)
                    "replay" -> play(recording.absolutePath, result)
                    "halt" -> {
                        finishPlayback()
                        result.success(null)
                    }
                    "clear" -> {
                        clear()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun packHash(directory: File, path: String): String {
        val file = File(path).canonicalFile
        require(File(path).isAbsolute && file.path.startsWith(directory.path + "/") && file.isFile)
        val digest = MessageDigest.getInstance("SHA-256")
        val buffer = ByteArray(32 * 1024)
        file.inputStream().use { input ->
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                digest.update(buffer, 0, count)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != MIC_REQUEST) return
        val result = permission ?: return
        permission = null
        if (grantResults.firstOrNull() != PERMISSION_GRANTED) {
            result.error("denied", "未取得麥克風權限", null)
        } else if (foreground) {
            startRecording(result)
        } else {
            result.error("failed", "錄音已取消", null)
        }
    }

    @Suppress("DEPRECATION")
    private fun startRecording(result: Result) {
        finishPlayback()
        try {
            recorder = if (Build.VERSION.SDK_INT >= 31) MediaRecorder(this) else MediaRecorder()
            recorder!!.apply {
                setAudioSource(MediaRecorder.AudioSource.MIC)
                setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
                setOutputFile(recording.absolutePath)
                setOnErrorListener { source, _, _ -> if (source === recorder) clear() }
                prepare()
                start()
            }
            result.success(null)
        } catch (error: Exception) {
            clear()
            result.error(if (error is SecurityException) "denied" else "failed", "無法錄音", null)
        }
    }

    private fun speak(text: String?, result: Result) {
        if (!foreground || recorder != null || permission != null || text.isNullOrBlank()) {
            result.error("unavailable", "目前無法朗讀華語", null)
            return
        }
        finishPlayback()
        playback = result
        val id = (++speechSequence).toString()
        speechId = id
        mainHandler.postDelayed(speechTimeout, 30000L)
        if (tts != null) {
            pronounce(id, text)
            return
        }
        try {
            tts = TextToSpeech(applicationContext) { status ->
                // The initialization callback can arrive before the constructor returns.
                mainHandler.post {
                    if (speechId == id) {
                        if (status == TextToSpeech.SUCCESS) pronounce(id, text)
                        else finishSpeech(failed = true)
                    }
                }
            }
        } catch (_: RuntimeException) {
            finishSpeech(failed = true)
        }
    }

    private fun pronounce(id: String, text: String) {
        try {
            val engine = checkNotNull(tts)
            // Restrict speech to installed Mandarin voices, never the engine's default.
            val regions = listOf("TW", "CN", "SG", "")
            val offline = engine.voices.orEmpty().filter {
                it.locale.language in setOf("zh", "cmn") &&
                    it.locale.country in regions &&
                    !it.name.contains("yue", ignoreCase = true) &&
                    !it.name.contains("cantonese", ignoreCase = true) &&
                    !it.isNetworkConnectionRequired &&
                    TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED !in it.features.orEmpty()
            }.minByOrNull { regions.indexOf(it.locale.country) }
            check(offline != null && engine.setVoice(offline) == TextToSpeech.SUCCESS)
            check(engine.setOnUtteranceProgressListener(speechListener) == TextToSpeech.SUCCESS)
            check(engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, id) == TextToSpeech.SUCCESS)
        } catch (_: RuntimeException) {
            finishSpeech(failed = true)
        }
    }

    private val speechListener = object : UtteranceProgressListener() {
        override fun onStart(utteranceId: String) = Unit
        override fun onDone(utteranceId: String) = complete(utteranceId, false)
        @Deprecated("Required by UtteranceProgressListener")
        override fun onError(utteranceId: String) = complete(utteranceId, true)
        override fun onStop(utteranceId: String, interrupted: Boolean) = complete(utteranceId, true)

        private fun complete(id: String, failed: Boolean) {
            mainHandler.post {
                if (id == speechId) finishSpeech(failed = failed, completed = true)
            }
        }
    }

    private fun finishSpeech(failed: Boolean = false, completed: Boolean = false) {
        if (speechId == null) return
        speechId = null
        mainHandler.removeCallbacks(speechTimeout)
        if (!completed || failed) {
            tts?.stop()
            tts?.shutdown()
            tts = null
        }
        val pending = playback ?: return
        playback = null
        if (failed) pending.error("unavailable", "無法使用離線華語語音", null)
        else pending.success(null)
    }

    private fun play(path: String?, result: Result) {
        if (!foreground || recorder != null || path == null || !File(path).isFile) {
            result.error("failed", "無法播放音檔", null)
            return
        }
        finishPlayback()
        playback = result
        try {
            player = MediaPlayer()
            player!!.apply {
                setOnCompletionListener { if (it === player) finishPlayback() }
                setOnErrorListener { source, _, _ ->
                    if (source === player) finishPlayback(failed = true)
                    true
                }
                setDataSource(path)
                prepare()
                start()
            }
        } catch (_: Exception) {
            finishPlayback(failed = true)
        }
    }

    private fun finishPlayback(failed: Boolean = false) {
        finishSpeech()
        player?.release()
        player = null
        val pending = playback ?: return
        playback = null
        if (failed) pending.error("failed", "無法播放音檔", null) else pending.success(null)
    }

    private fun clear() {
        permission?.error("failed", "錄音已取消", null)
        permission = null
        finishPlayback()
        recorder?.release()
        recorder = null
        recording.delete()
    }

    override fun onStart() {
        super.onStart()
        foreground = true
    }

    override fun onStop() {
        foreground = false
        clear()
        super.onStop()
    }

    override fun onDestroy() {
        finishPlayback()
        tts?.shutdown()
        tts = null
        super.onDestroy()
        packQueue.shutdown()
    }

    private companion object {
        const val MIC_REQUEST = 7194
    }
}
