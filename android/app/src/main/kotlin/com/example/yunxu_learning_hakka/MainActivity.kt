package com.example.yunxu_learning_hakka

import android.Manifest.permission.RECORD_AUDIO
import android.content.pm.PackageManager.PERMISSION_GRANTED
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.Result
import java.io.File

class MainActivity : FlutterActivity() {
    private val recording by lazy { File(cacheDir, "shadowing.m4a") }
    private var recorder: MediaRecorder? = null
    private var player: MediaPlayer? = null
    private var playback: Result? = null
    private var permission: Result? = null
    private var foreground = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        recording.delete() // Discard any file left by an interrupted process.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hakka/voice")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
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

    private companion object {
        const val MIC_REQUEST = 7194
    }
}
