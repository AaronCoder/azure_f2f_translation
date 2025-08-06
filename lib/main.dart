import 'dart:async';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:animated_text_kit/animated_text_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';
import 'package:az_speech_f2f/voice_sphere_widget.dart';
import 'package:az_speech_f2f/debug_panel.dart';
import 'package:az_speech_f2f/speech_translation_panel.dart';
import 'package:az_speech_f2f/speech_setting_panel.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  bool _isDarkMode = false;

  static Color getMessageBackgroundColor(BuildContext context, bool isFinal) {
    final brightness = Theme.of(context).brightness;
    if (isFinal) {
      return brightness == Brightness.dark ? Colors.blue[800]! : Colors.blue[100]!;
    } else {
      return brightness == Brightness.dark ? Colors.grey[800]! : Colors.grey[200]!;
    }
  }

  void _toggleTheme() {
    setState(() {
      _isDarkMode = !_isDarkMode;
    });
  }

  @override
  void initState() {
    super.initState();
    _isDarkMode = WidgetsBinding.instance.window.platformBrightness == Brightness.dark;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '语音翻译',
      theme: _isDarkMode
        ? ThemeData.dark().copyWith(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.blue,
              brightness: Brightness.dark,
            ),
          )
        : ThemeData.light().copyWith(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.blue,
              brightness: Brightness.light,
            ),
          ),
      home: TranslationPage(toggleTheme: _toggleTheme),
    );
  }
}

class TranslationPage extends StatefulWidget {
  final VoidCallback toggleTheme;
  
  const TranslationPage({super.key, required this.toggleTheme});

  @override
  State<TranslationPage> createState() => _TranslationPageState();
}

class _TranslationPageState extends State<TranslationPage> {
  static const platform = MethodChannel('com.example.az_speech_f2f/method');
  static const eventChannel = EventChannel('com.example.az_speech_f2f/event');
  static const speechChannel = MethodChannel('com.example.az_speech_f2f/speech_translation');
  static const audioChannel = MethodChannel('com.example.az_speech_f2f/audio');
  static const audioLevelChannel = EventChannel('com.example.az_speech_f2f/audio_level');
  
  double _audioLevel = 0.0;
  final ScrollController _scrollController = ScrollController();
  String _platformVersion = 'Unknown';
  String _eventMessage = '等待连接...';
  String _translationResult = '等待翻译...';
  bool _isTranslating = false;
  bool _isInitialized = false;
  bool _isRecording = false;
  Map<String, String> _languages = {};
  String? _selectedTargetLanguage;
  List<Map<String, dynamic>> _messages = [];
  Timer? _messageTimer;
  late SpeechSettingPanel _speechSettingPanel;

  void _onLanguageSelected(String language) async {
    setState(() {
      _eventMessage = '正在设置目标语言: ${_languages[language]}...';
    });
    await _setTargetLanguage(language);
    setState(() {
      _selectedTargetLanguage = language;
      _eventMessage = '目标语言已设置为: ${_languages[language]}';
    });
  }

  Future<void> _showSettingsDialog() async {
    return _speechSettingPanel.showSettingsDialog(context);
  }

  Future<void> _initPrefsAndSettings() async {
    _prefs = await SharedPreferences.getInstance();
    _speechSettingPanel = SpeechSettingPanel(
      keyController: TextEditingController(),
      regionController: TextEditingController(),
      selectedTargetLanguage: _selectedTargetLanguage,
      speechChannel: speechChannel,
      onLanguageChanged: (language) {
        setState(() {
          _isInitialized = true;
          _eventMessage = '配置已更新并重新初始化';
        });
      },
      prefs: _prefs,
    );
  }

  @override
  void initState() {
    super.initState();
    _initPrefsAndSettings().then((_) {
      eventChannel.receiveBroadcastStream().listen(_onEvent, onError: _onError);
      audioLevelChannel.receiveBroadcastStream().listen((level) {
        setState(() {
          _audioLevel = level;
        });
      });
      _loadSupportedLanguages();
      _getPlatformVersion();
      _requestPermissions().then((_) {
        _initSpeechService();
        _setTargetLanguage(_selectedTargetLanguage ?? 'en');
      });
    });
  }

  late final SharedPreferences _prefs;
  
  Future<void> _initSpeechService() async {
    try {
      debugPrint('初始化SpeechService使用的prefs实例: ${_prefs.hashCode}');
      final key = _prefs.getString('azure_key');
      final region = _prefs.getString('azure_region');
      
      debugPrint('读取配置: key=$key, region=$region');
      if (key == null || region == null) {
        debugPrint('未找到持久化配置，可能原因:');
        debugPrint('1. 首次运行未保存配置');
        debugPrint('2. SharedPreferences未正确初始化');
        debugPrint('3. 使用了不同的prefs实例');
      }
      
      // 首次安装或未配置
      if (key == null || region == null) {
        setState(() {
          _eventMessage = '请先配置Speech服务Key和Region';
        });
        await _speechSettingPanel.showSettingsDialog(context);
        return;
      }
      
      _speechSettingPanel.keyController.text = key;
      _speechSettingPanel.regionController.text = region;
      
      await speechChannel.invokeMethod('initSpeechService', {
        'key': key,
        'region': region,
        'targetLanguage': _selectedTargetLanguage ?? 'en'
      });
      setState(() {
        _isInitialized = true;
        _eventMessage = 'Speech服务初始化成功';
      });
    } on PlatformException catch (e) {
      setState(() {
        _eventMessage = '初始化失败: ${e.message}';
      });
      await _speechSettingPanel.showSettingsDialog(context);
    }
  }

  Future<void> _setTargetLanguage(String? language) async {
    if (language == null) return;
    try {
      if (_isTranslating) {
        await speechChannel.invokeMethod('stopTranslation');
      }
      
      await speechChannel.invokeMethod('setTargetLanguage', {
        'language': language
      });
      
      final settings = await speechChannel.invokeMethod<Map<dynamic, dynamic>>('getCurrentSettings');
      
      setState(() {
        _selectedTargetLanguage = settings?['targetLanguage']?.toString();
        _eventMessage = '目标语言已更新为: ${_languages[_selectedTargetLanguage]} (${_selectedTargetLanguage})';
      });
    } on PlatformException catch (e) {
      setState(() {
        _eventMessage = '设置目标语言失败: ${e.message}';
      });
    }
  }

  Future<void> _loadSupportedLanguages() async {
    try {
      final languages = await platform.invokeMethod<Map<dynamic, dynamic>>('getSupportedLanguages');
      setState(() {
        _languages = {
          'en': 'English',
          ...?languages?.cast<String, String>()
        };
        _selectedTargetLanguage = 'en';
      });
    } on PlatformException catch (e) {
      debugPrint("Failed to get languages: '${e.message}'.");
    }
  }

  Future<void> _toggleRecording() async {
    try {
      if (_isRecording) {
        await audioChannel.invokeMethod('stopAudioStream');
        await audioChannel.invokeMethod('stopAudioLevelMonitoring');
        await speechChannel.invokeMethod('stopTranslation');
        setState(() {
          _isRecording = false;
          _isTranslating = false;
          _eventMessage = '已停止录音和翻译';
          _audioLevel = 0.0;
        });
      } else {
        if (!_isInitialized || _selectedTargetLanguage == null) {
          setState(() {
            _eventMessage = '请先初始化并选择源语言和目标语言';
          });
          return;
        }
        
        await audioChannel.invokeMethod('startAudioStream');
        await audioChannel.invokeMethod('startAudioLevelMonitoring');
        await speechChannel.invokeMethod('startTranslation');
        setState(() {
          _isRecording = true;
          _isTranslating = true;
          _eventMessage = '已开始录音和翻译';
        });
      }
    } on PlatformException catch (e) {
      setState(() {
        _isRecording = false;
        _isTranslating = false;
        _eventMessage = '操作失败: ${e.message}';
      });
    }
  }

  void _onEvent(dynamic event) {
    if (event is Map<dynamic, dynamic>) {
      final eventType = event['event'] as String?;
      final isFinal = eventType == 'TranslatedSpeech';
      final recognition = event['recognition'] is String ? event['recognition'] as String? : null;
      final translation = event['translation'] is String ? event['translation'] as String? : null;
      
      if (eventType == 'TranslatingSpeech' || eventType == 'TranslatedSpeech') {
        if (recognition == null && translation == null)
          return;
        if (recognition?.trim().isEmpty == true && translation?.trim().isEmpty == true)
          return;
        
        setState(() {
          final now = DateTime.now();
          
          if ( _messages.isNotEmpty && !_messages.last['isFinal']) {
            // 更新最后一条非final消息
            final lastMessage = _messages.last;
            if (recognition != null) lastMessage['recognition'] = recognition;
            if (translation != null) lastMessage['translation'] = translation;
            lastMessage['timestamp'] = now;
            lastMessage['isFinal'] = isFinal;
          } else {
            // 添加新消息
            _messages.add({
              'recognition': recognition,
              'translation': translation,
              'timestamp': now,
              'isFinal': isFinal
            });
          }
          
          _eventMessage = isFinal ? '翻译完成' : '正在翻译...';
          _scheduleUIUpdate(immediate: true);
        });
      } 
      else if (eventType == 'AudioLevel') {
        setState(() {
          _audioLevel = event['level'] as double;
        });
      }
      else if (eventType == 'Error') {
        _onError(event['error']);
      }
      else if (eventType == 'SpeechRecognitionStarted') {
        setState(() {
          _isRecording = true;
          _eventMessage = '语音识别已开始';
        });
      }
      else if (eventType == 'SpeechRecognitionStopped') {
        setState(() {
          _isRecording = false;
          _eventMessage = '语音识别已停止';
        });
      }
    }
  }

  void _scheduleUIUpdate({bool immediate = false}) {
    _messageTimer?.cancel();
    setState(() {});
    
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        if (immediate) {
          _scrollController.jumpTo(0);
        } else {
          _scrollController.animateTo(
            0,
            duration: const Duration(milliseconds: 100),
            curve: Curves.easeOut,
          );
        }
      }
    });
  }

  Future<bool> _requestPermissions() async {
    try {
      final status = await Permission.microphone.request();
      if (status.isGranted) {
        return true;
      } else if (status.isPermanentlyDenied) {
        setState(() {
          _eventMessage = '麦克风权限被永久拒绝，请前往设置中手动开启';
        });
        await openAppSettings();
      } else {
        setState(() {
          _eventMessage = '麦克风权限被拒绝';
        });
      }
      return false;
    } catch (e) {
      setState(() {
        _eventMessage = '权限请求失败: $e';
      });
      return false;
    }
  }

  void _onError(Object error) {
    setState(() {
      _eventMessage = '错误: ${error.toString()}';
    });
  }

  Future<void> _getPlatformVersion() async {
    String platformVersion;
    try {
      platformVersion = await platform.invokeMethod('getPlatformVersion');
    } on PlatformException catch (e) {
      platformVersion = '获取平台版本失败: ${e.message}';
    }

    setState(() {
      _platformVersion = platformVersion;
    });
  }

  @override
  void dispose() {
    _messageTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _isRecording ? null : AppBar(
        title: const Text('Azure面对面语音翻译'),
        actions: [
          IconButton(
            icon: const Icon(Icons.brightness_4),
            onPressed: widget.toggleTheme,
          ),
          IconButton(
            icon: const Icon(Icons.vpn_key),
            onPressed: _showSettingsDialog,
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: SpeechTranslationPanel(
                  languages: _languages,
                  selectedTargetLanguage: _selectedTargetLanguage,
                  messages: _messages,
                  scrollController: _scrollController,
                  onLanguageSelected: _onLanguageSelected,
                  isRecording: _isRecording,
                  audioLevel: _audioLevel,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 40),
                child: Center(
                  child: GestureDetector(
                    onTap: _toggleRecording,
                    child: VoiceSphereWidget(
                      volume: (_audioLevel.clamp(-60.0, 0.0) + 60) / 60,
                      size: const Size(60, 60),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (kDebugMode)
            DebugPanel(
              audioLevel: _audioLevel,
              eventMessage: _eventMessage,
              isRecording: _isRecording,
              isTranslating: _isTranslating,
              isInitialized: _isInitialized,
              selectedTargetLanguage: _selectedTargetLanguage,
              languages: _languages,
            ),
        ],
      ),
    );
  }
}