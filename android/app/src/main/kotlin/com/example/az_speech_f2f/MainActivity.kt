package com.example.az_speech_f2f

import android.os.Bundle
import kotlin.math.log10
import kotlin.math.sqrt
import com.microsoft.cognitiveservices.speech.*
import com.microsoft.cognitiveservices.speech.audio.*
import com.microsoft.cognitiveservices.speech.translation.*
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.net.URI

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.example.az_speech_f2f/method"
    private val EVENT_CHANNEL = "com.example.az_speech_f2f/event"
    private val SPEECH_TRANSLATION_CHANNEL = "com.example.az_speech_f2f/speech_translation"
    private val AUDIO_CHANNEL = "com.example.az_speech_f2f/audio"
    private val AUDIO_LEVEL_CHANNEL = "com.example.az_speech_f2f/audio_level"
    
    private var audioRecord: android.media.AudioRecord? = null
    private var isRecording = false
    private var speechConfig: SpeechTranslationConfig? = null
    private var pushStream: PushAudioInputStream? = null
    private var audioConfig: AudioConfig? = null
    private var recognizer: TranslationRecognizer? = null
    private val executorService: ExecutorService = Executors.newCachedThreadPool()

    private var audioLevelSink: EventChannel.EventSink? = null
    private var translationSink: EventChannel.EventSink? = null
    private var targetLanguage: String? = null
    private var sourceLanguages: List<String> = listOf("en-US", "zh-CN", "yue-CN", "ja-JP")
    
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        // MethodChannel setup
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getPlatformVersion" -> {
                    result.success("Android ${android.os.Build.VERSION.RELEASE}")
                }
                "getSupportedLanguages" -> {
                    getSupportedLanguages(result)
                }
                else -> {
                    result.notImplemented()
                }
            }
        }

        // Speech Translation MethodChannel
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SPEECH_TRANSLATION_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "initSpeechService" -> {
                    val key = call.argument<String>("key")
                    val region = call.argument<String>("region")
                    val targetLanguage = call.argument<String>("targetLanguage")
                    initSpeechService(key, region, targetLanguage, result)
                }
                "setSourceLanguage" -> {
                    val languages = call.argument<List<String>>("languages")
                    setSourceLanguage(languages, result)
                }
                "setTargetLanguage" -> {
                    val language = call.argument<String>("language")
                    setTargetLanguage(language, result)
                }
                "getCurrentSettings" -> {
                    getCurrentSettings(result)
                }
                "startTranslation" -> {
                    startTranslation(result)
                }
                "stopTranslation" -> {
                    stopTranslation(result)
                }
                else -> {
                    result.notImplemented()
                }
            }
        }

        // Audio MethodChannel setup
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AUDIO_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "startAudioStream" -> {
                    startAudioStream(result)
                }
                "stopAudioStream" -> {
                    stopAudioStream(result)
                }
                "startAudioLevelMonitoring" -> {
                    startAudioLevelMonitoring(result)
                }
                "stopAudioLevelMonitoring" -> {
                    stopAudioLevelMonitoring(result)
                }
                else -> {
                    result.notImplemented()
                }
            }
        }

        // Audio Level EventChannel
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, AUDIO_LEVEL_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    audioLevelSink = events
                }

                override fun onCancel(arguments: Any?) {
                    audioLevelSink = null
                }
            }
        )

        // Speech Translation EventChannel
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    translationSink = events
                    runOnUiThread {
                        events?.success(mapOf<String, Any>(
                            "type" to "status",
                            "text" to "Translation channel connected"
                        ))
                    }
                }

                override fun onCancel(arguments: Any?) {
                    runOnUiThread {
                        translationSink = null
                    }
                }
            }
        )
    }

    private fun initSpeechService(
        key: String?,
        region: String?,
        targetLanguage: String?,
        result: MethodChannel.Result
    ) {
        executorService.execute {
            try {
                // Load native library first
                System.loadLibrary("Microsoft.CognitiveServices.Speech.core")
                
                // Initialize speech config
                require(!key.isNullOrEmpty()) { "Speech subscription key cannot be empty" }
                require(!region.isNullOrEmpty()) { "Speech region cannot be empty" }
                val v2Endpoint = URI("wss://${region}.stt.speech.microsoft.com/speech/universal/v2")
                speechConfig = SpeechTranslationConfig.fromEndpoint(v2Endpoint, key)
                
                // Set properties for speech config
                speechConfig?.setProperty("TempDirectory", filesDir.absolutePath)
                speechConfig?.setProperty(PropertyId.SpeechServiceConnection_LanguageIdMode, "Continuous")
                speechConfig?.setProperty(PropertyId.Speech_SegmentationSilenceTimeoutMs, "350")
                
                // Log target language before setting
                runOnUiThread {
                    translationSink?.success(mapOf(
                        "type" to "debug",
                        "text" to "Setting target language: $targetLanguage"
                    ))
                }
                
                // Set target language only (source will be auto-detected)
                speechConfig?.targetLanguages?.clear()
                val lang = when (targetLanguage) {
                    "zh-Hans" -> "zh-CN"
                    "zh-Hant" -> "zh-TW"
                    else -> targetLanguage ?: "en"
                }
                speechConfig?.addTargetLanguage(lang)
                
                // Log actual language being set
                runOnUiThread {
                    translationSink?.success(mapOf(
                        "type" to "debug",
                        "text" to "Actual target language set: $lang"
                    ))
                }
                
                result.success(true)
            } catch (e: Exception) {
                result.error("INIT_FAILED", e.message, null)
            }
        }
    }
    
    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 100) {
            if (grantResults.isNotEmpty() && grantResults[0] == android.content.pm.PackageManager.PERMISSION_GRANTED) {
                // 权限已授予，可以重新尝试启动音频监控
                runOnUiThread {
                    flutterEngine?.dartExecutor?.binaryMessenger?.let { messenger ->
                        MethodChannel(messenger, AUDIO_LEVEL_CHANNEL).invokeMethod("retryStartMonitoring", null)
                    }
                }
            }
        }
    }

    private fun startAudioLevelMonitoring(result: MethodChannel.Result) {
        executorService.execute {
            try {
                if (checkSelfPermission(android.Manifest.permission.RECORD_AUDIO) != android.content.pm.PackageManager.PERMISSION_GRANTED) {
                    runOnUiThread {
                        requestPermissions(arrayOf(android.Manifest.permission.RECORD_AUDIO), 100)
                    }
                    result.error("PERMISSION_DENIED", "Microphone permission not granted", null)
                    return@execute
                }

                val sampleRate = 44100
                val channelConfig = android.media.AudioFormat.CHANNEL_IN_MONO
                val audioFormat = android.media.AudioFormat.ENCODING_PCM_16BIT
                val bufferSize = android.media.AudioRecord.getMinBufferSize(
                    sampleRate,
                    channelConfig,
                    audioFormat
                )
                
                audioRecord = android.media.AudioRecord(
                    android.media.MediaRecorder.AudioSource.MIC,
                    sampleRate,
                    channelConfig,
                    audioFormat,
                    bufferSize
                )
                
                try {
                    audioRecord?.startRecording()
                    isRecording = true
                    
                    val buffer = ShortArray(bufferSize / 2)
                    
                    Thread {
                        while (isRecording) {
                            val read = audioRecord?.read(buffer, 0, buffer.size) ?: 0
                            if (read > 0) {
                                var sum = 0.0
                                for (i in 0 until read) {
                                    sum += buffer[i] * buffer[i]
                                }
                                val rms = sqrt(sum / read)
                                val db = 20 * log10(rms / 32767.0)
                            
                                runOnUiThread {
                                    audioLevelSink?.success(db)
                                }
                            }
                            Thread.sleep(100)
                        }
                    }.start()
                    
                    result.success(true)
                } catch (e: Exception) {
                    audioRecord?.release()
                    audioRecord = null
                    println("Exception: ${e.message}")
                    result.error("AUDIO_INIT_FAILED", "Failed to start audio recording: ${e.message}", null)
                }
            } catch (e: Exception) {
                result.error("AUDIO_LEVEL_START_FAILED", e.message, null)
            }
        }
    }
    
    private fun stopAudioLevelMonitoring(result: MethodChannel.Result) {
        executorService.execute {
            try {
                isRecording = false
                audioRecord?.stop()
                audioRecord?.release()
                audioRecord = null
                result.success(true)
            } catch (e: Exception) {
                result.error("AUDIO_LEVEL_STOP_FAILED", e.message, null)
            }
        }
    }
    private fun setSourceLanguage(languages: List<String>?, result: MethodChannel.Result) {
        executorService.execute {
            try {
                if (languages.isNullOrEmpty()) {
                    result.error("SET_SOURCE_FAILED", "At least one source language must be selected", null)
                    return@execute
                }ç
                // Format languages to match BCP-47
                val formattedLanguages = languages.map { lang ->
                    when (lang) {
                        "zh-Hans" -> "zh-CN"
                        "zh-Hant" -> "zh-TW"
                        "en" -> "en-US"
                        "ja" -> "ja-JP"
                        "es" -> "es-ES"
                        "fr" -> "fr-FR"
                        "de" -> "de-DE"
                        "it" -> "it-IT"
                        "ko" -> "ko-KR"
                        "ru" -> "ru-RU"
                        else -> lang
                    }
                }
                
                sourceLanguages = formattedLanguages
                // Update speech config with first language as primary
                speechConfig?.speechRecognitionLanguage = formattedLanguages.firstOrNull()
                
                runOnUiThread {
                    translationSink?.success(mapOf(
                        "type" to "debug",
                        "text" to "Source languages set to: ${formattedLanguages.joinToString()}"
                    ))
                }
                result.success(true)
            } catch (e: Exception) {
                result.error("SET_SOURCE_FAILED", e.message, null)
            }
        }
    }

    private fun setTargetLanguage(language: String?, result: MethodChannel.Result) {
        executorService.execute {
            try {
                // Clear existing targets first
                for (lang in speechConfig?.targetLanguages ?: emptyList()) {
                    speechConfig?.removeTargetLanguage(lang)
                }
                targetLanguage = language
                speechConfig?.addTargetLanguage(language ?: "en")
                result.success(true)
            } catch (e: Exception) {
                result.error("SET_TARGET_FAILED", e.message, null)
            }
        }
    }

    private fun getCurrentSettings(result: MethodChannel.Result) {
        executorService.execute {
            try {
                result.success(mapOf(
                    "sourceLanguage" to speechConfig?.speechRecognitionLanguage,
                    "targetLanguage" to speechConfig?.targetLanguages?.firstOrNull()
                ))
            } catch (e: Exception) {
                result.error("GET_SETTINGS_FAILED", e.message, null)
            }
        }
    }

    private fun startTranslation(result: MethodChannel.Result) {
        if (targetLanguage == null) {
            result.error("NO_TARGET_LANGUAGE", "Target language not set", null)
            return
        }
        executorService.execute {
            // 添加调试日志
            runOnUiThread {
                translationSink?.success(mapOf(
                    "type" to "debug",
                    "text" to "开始启动翻译服务... targetLanguage: ${targetLanguage}"
                ))
            }
            try {
                // 添加调试日志
                runOnUiThread {
                    translationSink?.success(mapOf(
                        "type" to "debug",
                        "text" to "开始创建识别器..."
                    ))
                }
                
                val audioConfig = AudioConfig.fromDefaultMicrophoneInput()
                val autoDetectConfig = AutoDetectSourceLanguageConfig.fromLanguages(sourceLanguages)
                recognizer = TranslationRecognizer(speechConfig, autoDetectConfig, audioConfig)
                println("Recognizer created with fromlanguages: $sourceLanguages, targetLanguage: $targetLanguage")
                
                // 添加识别器创建成功日志
                runOnUiThread {
                    translationSink?.success(mapOf(
                        "type" to "debug",
                        "text" to "识别器创建成功. targetLanguage:${targetLanguage}"
                    ))
                }
                
                recognizer?.recognizing?.addEventListener { _, e ->
                    println("Recognizing Event: ${e.result}")
                    runOnUiThread {
                        translationSink?.success(mapOf(
                            "type" to "debug",
                            "text" to "收到recognizing事件: ${e.result.reason}"
                        ))
                    }
                    
                    when (e.result.reason) {
                        ResultReason.TranslatingSpeech -> {
                            val text = e.result.text
                            val translations = e.result.translations
                            val translation = translations[targetLanguage] ?: ""
                            println("Recognizing Event: $text, Translation: $translation")
                            runOnUiThread {
                                println("Sending recognizing event - text: $text, translation: $translation")
                                translationSink?.success(mapOf<String, Any>(
                                    "event" to "TranslatingSpeech",
                                    "recognition" to text,
                                    "translation" to translation
                                ))
                            }
                        }
                        else -> {
                            // 其他情况不做处理，仅记录日志
                            runOnUiThread {
                                translationSink?.success(mapOf(
                                    "type" to "debug",
                                    "text" to "收到未处理的事件类型: ${e.result.reason}"
                                ))
                            }
                        }
                    }
                }
                
                recognizer?.recognized?.addEventListener { _, e ->
                    println("Recognized Event: ${e.result}")
                    runOnUiThread {
                        translationSink?.success(mapOf(
                            "type" to "debug",
                            "text" to "收到recognized事件: ${e.result.reason}"
                        ))
                    }
                    
                    when (e.result.reason) {
                        ResultReason.TranslatedSpeech -> {
                            val text = e.result.text
                            val translations = e.result.translations
                            val translation = translations[targetLanguage] ?: ""
                            println("Recognized Event: $text, Translation: $translation")
                            runOnUiThread {
                                translationSink?.success(mapOf<String, Any>(
                                    "event" to "TranslatedSpeech",
                                    "recognition" to text,
                                    "translation" to translation
                                ))
                            }
                        }
                        else -> {
                            // 其他情况不做处理，仅记录日志
                            runOnUiThread {
                                translationSink?.success(mapOf(
                                    "type" to "debug",
                                    "text" to "收到未处理的事件类型: ${e.result.reason}"
                                ))
                            }
                        }
                    }
                }
                
                recognizer?.canceled?.addEventListener { _, e ->
                    runOnUiThread {
                        // 打印完整错误对象到控制台
                        try {
                            val fields = e.javaClass.declaredFields
                            val errorInfo = fields.joinToString("\n") { field ->
                                field.isAccessible = true
                                "${field.name}: ${field.get(e)}"
                            }
                            println("完整错误对象信息:\n$errorInfo")
                        } catch (ex: Exception) {
                            println("打印错误对象失败: ${ex.message}")
                        }

                        val errorDetails = mutableMapOf<String, String>().apply {
                            put("reason", e.reason.toString())
                            put("errorCode", e.errorCode.toString())
                            put("errorDetails", e.errorDetails ?: "")
                        }
                        translationSink?.success(mapOf(
                            "type" to "error",
                            "text" to "识别取消: ${e.reason}",
                            "details" to errorDetails
                        ))
                    }
                    result.error(
                        "TRANSLATION_CANCELED",
                        "Reason: ${e.reason}, Code: ${e.errorCode}, Details: ${e.errorDetails}",
                        null
                    )
                }
                
                recognizer?.sessionStopped?.addEventListener { _, _ ->
                    translationSink?.success(mapOf(
                        "type" to "status",
                        "text" to "Session stopped"
                    ))
                }
                
                // 添加开始识别日志
                runOnUiThread {
                    translationSink?.success(mapOf(
                        "type" to "debug",
                        "text" to "开始连续识别..."
                    ))
                }
                
                try {
                    val future = recognizer?.startContinuousRecognitionAsync()
                    future?.get() // Wait for completion
                    
                    runOnUiThread {
                        translationSink?.success(mapOf(
                            "type" to "debug",
                            "text" to "连续识别已成功启动"
                        ))
                    }
                    result.success(true)
                } catch (e: Exception) {
                    runOnUiThread {
                        translationSink?.success(mapOf(
                            "type" to "error",
                            "text" to "启动连续识别失败: ${e.message}"
                        ))
                    }
                    result.error("START_FAILED", e.message, null)
                }
            } catch (e: Exception) {
                runOnUiThread {
                    translationSink?.success(mapOf(
                        "type" to "error",
                        "text" to "启动失败: ${e.message}"
                    ))
                }
                result.error("START_FAILED", e.message, null)
            }
        }
    }

    private fun stopTranslation(result: MethodChannel.Result) {
        executorService.execute {
            try {
                recognizer?.stopContinuousRecognitionAsync()?.get()
                recognizer?.close()
                recognizer = null
                result.success(true)
            } catch (e: Exception) {
                result.error("STOP_FAILED", e.message, null)
            }
        }
    }

    private fun startAudioStream(result: MethodChannel.Result) {
        executorService.execute {
            try {
                val format = AudioStreamFormat.getWaveFormatPCM(16000, 16, 1)
                pushStream = AudioInputStream.createPushStream(format)
                audioConfig = AudioConfig.fromStreamInput(pushStream)
                result.success(true)
            } catch (e: Exception) {
                result.error("AUDIO_START_FAILED", e.message, null)
            }
        }
    }

    private fun stopAudioStream(result: MethodChannel.Result) {
        executorService.execute {
            try {
                pushStream?.close()
                audioConfig?.close()
                pushStream = null
                audioConfig = null
                result.success(true)
            } catch (e: Exception) {
                result.error("AUDIO_STOP_FAILED", e.message, null)
            }
        }
    }

    private fun getSupportedLanguages(result: MethodChannel.Result) {
        executorService.execute {
            try {
                val languages = mapOf(
                    "zh-Hans" to "Chinese (Simplified)",
                    "zh-Hant" to "Chinese (Traditional)",
                    "en" to "English",
                    "ja" to "Japanese",
                    "es" to "Spanish",
                    "fr" to "French",
                    "de" to "German",
                    "it" to "Italian",
                    "ko" to "Korean",
                    "ru" to "Russian"
                )
                result.success(languages)
            } catch (e: Exception) {
                result.error("LANGUAGE_ERROR", e.message, null)
            }
        }
    }
}
