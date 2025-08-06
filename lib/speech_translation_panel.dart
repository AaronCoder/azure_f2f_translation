import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:animated_text_kit/animated_text_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SpeechTranslationPanel extends StatefulWidget {
  final Map<String, String> languages;
  final String? selectedTargetLanguage;
  final List<Map<String, dynamic>> messages;
  final ScrollController scrollController;
  final Function(String) onLanguageSelected;
  final bool isRecording;
  final double audioLevel;

  const SpeechTranslationPanel({
    super.key,
    required this.languages,
    required this.selectedTargetLanguage,
    required this.messages,
    required this.scrollController,
    required this.onLanguageSelected,
    required this.isRecording,
    required this.audioLevel,
  });

  @override
  State<SpeechTranslationPanel> createState() => _SpeechTranslationPanelState();
}

class _SpeechTranslationPanelState extends State<SpeechTranslationPanel> {
  final Map<String, String> _lastMessages = {};
  List<String> _selectedSourceLanguages = [];
  late SharedPreferences _prefs;
  static const int maxSourceLanguages = 10;

  Color _getMessageBackgroundColor(BuildContext context, bool isFinal) {
    final brightness = Theme.of(context).brightness;
    if (isFinal) {
      return brightness == Brightness.dark ? Colors.blue[800]! : Colors.blue[100]!;
    } else {
      return brightness == Brightness.dark ? Colors.grey[800]! : Colors.grey[200]!;
    }
  }

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    _prefs = await SharedPreferences.getInstance();
    final savedLanguages = _prefs.getStringList('sourceLanguages');
    if (savedLanguages != null && savedLanguages.isNotEmpty) {
      setState(() {
        _selectedSourceLanguages = savedLanguages.toList();
      });
      MethodChannel('com.example.az_speech_f2f/speech_translation')
          .invokeMethod('setSourceLanguage', {'languages':_selectedSourceLanguages});
    }
  }

  String _getSourceLanguageButtonText() {
    if (_selectedSourceLanguages.isEmpty) {
      return '选择源语言';
    } else if (_selectedSourceLanguages.length == 1) {
      final langCode = _selectedSourceLanguages.first;
      return widget.languages[langCode] ?? langCode;
    } else {
      return '${_selectedSourceLanguages.length}种语言';
    }
  }

  Future<void> _savePreferences(List<String> languages) async {
    await _prefs.setStringList('sourceLanguages', languages);
  }

  int _diffText(String? oldText, String newText) {
    if (oldText == null) return 0;
    final minLength = oldText.length < newText.length ? oldText.length : newText.length;
    for (var i = 0; i < minLength; i++) {
      if (oldText[i] != newText[i]) return i;
    }
    return minLength;
  }

  Widget _buildDiffAnimation(String key, String oldText, String newText, TextStyle style) {
    if (newText.isEmpty) return const SizedBox();

    final diffIndex = _diffText(oldText, newText);
    final commonPrefix = newText.substring(0, diffIndex);
    final newSuffix = newText.substring(diffIndex);

    final textStyle = style.copyWith(
      height: 1.4,  // 统一行高
      fontSize: 16,
      leadingDistribution: TextLeadingDistribution.even,  // 均匀分布行间距
    );

    return SizedBox(
      width: double.infinity,
      child: DefaultTextStyle(
        style: textStyle,
        maxLines: 10,
        overflow: TextOverflow.ellipsis,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (commonPrefix.isNotEmpty)
              Text(commonPrefix),
            if (newSuffix.isNotEmpty)
              AnimatedTextKit(
                key: ValueKey('${key}_add'),
                animatedTexts: [
                  TyperAnimatedText(
                    newSuffix,
                    speed: const Duration(milliseconds: 1200),
                    textStyle: textStyle,
                  ),
                ],
                totalRepeatCount: 1,
                isRepeatingAnimation: false,
                displayFullTextOnTap: true,
              ),
          ],
        ),
      ),
    );
  }

  bool _shouldUpdateMessage(int index, String type, String newText) {
    final key = '$index-$type';
    final lastText = _lastMessages[key];
    
    // Don't update if text is the same
    if (lastText == newText) {
      return false;
    }
    
    // Don't update if new text is empty
    if (newText.isEmpty) {
      return false;
    }
    
    // Update if last text is null or different
    if (lastText == null || lastText != newText) {
      _lastMessages[key] = newText;
      return true;
    }
    
    return false;
  }

  void _showTargetLanguageDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('选择目标语言'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: widget.languages.length,
              itemBuilder: (context, index) {
                final entry = widget.languages.entries.elementAt(index);
                return ListTile(
                  title: Text(entry.value),
                  onTap: () {
                    Navigator.pop(context);
                    widget.onLanguageSelected(entry.key);
                  },
                );
              },
            ),
          ),
        );
      },
    );
  }

  void _showSourceLanguageDialog() {
    final selectedLanguages = <String>{..._selectedSourceLanguages};
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text('选择源语言 (最多$maxSourceLanguages种)'),
              content: SizedBox(
                width: double.maxFinite,
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: widget.languages.length,
                  itemBuilder: (context, index) {
                    final entry = widget.languages.entries.elementAt(index);
                    return CheckboxListTile(
                      title: Text(entry.value),
                      value: selectedLanguages.contains(entry.key),
                      onChanged: (bool? value) {
                        if (value == true && selectedLanguages.length >= maxSourceLanguages) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('最多只能选择$maxSourceLanguages种语言'))
                          );
                          return;
                        }
                        setState(() {
                          if (value == true) {
                            selectedLanguages.add(entry.key);
                          } else {
                            selectedLanguages.remove(entry.key);
                          }
                        });
                      },
                    );
                  },
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('取消'),
                ),
                TextButton(
                  onPressed: () async {
                    if (selectedLanguages.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('请至少选择一种语言'))
                      );
                      return;
                    }
                    final languages = selectedLanguages.toList();
                    Navigator.pop(context);
                    if (mounted) {
                      setState(() {
                        _selectedSourceLanguages = languages;
                        debugPrint('更新源语言: ${languages.join(',')}');
                      });
                      _savePreferences(languages);
                      MethodChannel('com.example.az_speech_f2f/speech_translation')
                          .invokeMethod('setSourceLanguage', {'languages':_selectedSourceLanguages});
                    }
                  },
                  child: const Text('确定'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  String _formatTimestamp(DateTime timestamp) {
    final now = DateTime.now();
    final difference = now.difference(timestamp);
    
    if (difference.inSeconds < 5) {
      return '刚刚';
    } else if (difference.inMinutes < 1) {
      return '${difference.inSeconds}秒前';
    } else if (difference.inHours < 1) {
      return '${difference.inMinutes}分钟前';
    } else if (difference.inDays < 1) {
      return '${difference.inHours}小时前';
    } else {
      return '${timestamp.year}-${timestamp.month}-${timestamp.day} ${timestamp.hour}:${timestamp.minute}';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        children: [
          if (!widget.isRecording) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                OutlinedButton(
                  onPressed: _showSourceLanguageDialog,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  ),
                  child: Text(
                    _getSourceLanguageButtonText(),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                OutlinedButton(
                  onPressed: _showTargetLanguageDialog,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  ),
                  child: Text(widget.languages[widget.selectedTargetLanguage] ?? '选择目标语言'),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
          Expanded(
            child: ListView.builder(
              controller: widget.scrollController,
              reverse: true,
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: widget.messages.length,
              itemBuilder: (context, index) {
                final message = widget.messages[widget.messages.length - 1 - index];
                final isFinal = message['isFinal'] as bool;
                final recognition = message['recognition'] as String;
                final translation = message['translation'] as String;
                final timestamp = message['timestamp'] as DateTime;
                final language = message['language'] as String?;
                
                return Column(
                  key: ValueKey('message_${message['timestamp']}_${index}'),
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (isFinal)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          _formatTimestamp(timestamp),
                          style: TextStyle(
                            fontSize: 10,
                            color: const Color.fromARGB(255, 29, 29, 29),
                          ),
                        ),
                      ),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.8,
                      ),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        constraints: const BoxConstraints(
                          minHeight: 60,  // 添加固定最小高度
                        ),
                        decoration: BoxDecoration(
                          color: _getMessageBackgroundColor(context, isFinal),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withAlpha((0.1 * 255).toInt()),
                              blurRadius: 6,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: double.infinity,
                            minHeight: 60,  // 保持与外部容器一致
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _shouldUpdateMessage(index, 'recognition', recognition)
                                ? _buildDiffAnimation(
                                    'recognition_$index',
                                    _lastMessages['$index-recognition'] ?? '',
                                    recognition,
                                    TextStyle(
                                      fontSize: 16,
                                      letterSpacing: 0.2,
                                      color: Theme.of(context).colorScheme.secondary,
                                    ),
                                  )
                                : SizedBox(
                                    width: double.infinity,
                                    child: DefaultTextStyle(
                                      style: TextStyle(
                                        fontSize: 16,
                                        height: 1.4,  // 统一行高
                                        letterSpacing: 0.2,
                                        color: Theme.of(context).colorScheme.secondary,
                                        leadingDistribution: TextLeadingDistribution.even,  // 均匀分布行间距
                                      ),
                                      maxLines: 10,
                                      overflow: TextOverflow.ellipsis,
                                      child: Text(recognition),
                                    ),
                                  ),
                              const SizedBox(height: 8),  // 统一间距
                              Container(
                                height: 1,
                                margin: const EdgeInsets.symmetric(vertical: 4),  // 添加垂直边距
                                color: Theme.of(context).disabledColor,
                              ),
                              const SizedBox(height: 8),  // 统一间距
                              _shouldUpdateMessage(index, 'translation', translation)
                                ? _buildDiffAnimation(
                                    'translation_$index',
                                    _lastMessages['$index-translation'] ?? '',
                                    translation,
                                    TextStyle(
                                      fontSize: 16,
                                      height: 1.4,  // 统一行高
                                      letterSpacing: 0.2,
                                      color: Theme.of(context).colorScheme.primary,
                                      leadingDistribution: TextLeadingDistribution.even,  // 均匀分布行间距
                                    ),
                                  )
                                : DefaultTextStyle(
                                    style: TextStyle(
                                      fontSize: 16,
                                      letterSpacing: 0.2,
                                      color: Theme.of(context).colorScheme.primary,
                                    ),
                                    maxLines: 10,
                                    overflow: TextOverflow.ellipsis,
                                    child: Text(translation),
                                  ),
                              if (language != null) ...[
                                const SizedBox(height: 6),
                                Text(
                                  widget.languages[language] ?? language,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey[900],
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}