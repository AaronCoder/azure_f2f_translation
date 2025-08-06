import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SpeechSettingPanel {
  final TextEditingController keyController;
  final TextEditingController regionController;
  final String? selectedTargetLanguage;
  final MethodChannel speechChannel;
  final Function(String?) onLanguageChanged;
  final SharedPreferences prefs;
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  bool _isKeyVisible = false;

  SpeechSettingPanel({
    required this.keyController,
    required this.regionController,
    required this.selectedTargetLanguage,
    required this.speechChannel,
    required this.onLanguageChanged,
    required this.prefs,
  });

  Future<void> showSettingsDialog(BuildContext context) async {
    final currentKey = keyController.text;
    final currentRegion = regionController.text;
    
    return showDialog(
      context: context,
      builder: (context) {
        keyController.text = currentKey;
        regionController.text = currentRegion;
        
        return StatefulBuilder(
          builder: (context, setState) {
            bool isKeyVisible = _isKeyVisible;
            
            return AlertDialog(
              title: const Text('Speech服务配置'),
              content: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: keyController,
                            decoration: InputDecoration(
                              labelText: 'Azure Speech Service Key',
                              contentPadding: EdgeInsets.zero,
                            ),
                            obscureText: !isKeyVisible,
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return '请输入有效的Key';
                              }
                              return null;
                            },
                          ),
                        ),
                        IconButton(
                          icon: Icon(
                            isKeyVisible ? Icons.visibility_off : Icons.visibility,
                            color: Theme.of(context).primaryColorDark,
                          ),
                          onPressed: () {
                            setState(() {
                              _isKeyVisible = !_isKeyVisible;
                              isKeyVisible = _isKeyVisible;
                            });
                          },
                        ),
                      ],
                    ),
                    TextFormField(
                      controller: regionController,
                      decoration: const InputDecoration(labelText: 'Region'),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return '请输入有效的Region';
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('取消'),
                ),
                TextButton(
                  onPressed: () async {
                    if (_formKey.currentState?.validate() ?? false) {
                      try {
                        debugPrint('正在保存配置: key=${keyController.text}, region=${regionController.text}');
                        debugPrint('使用的prefs实例: ${prefs.hashCode}');
                        await prefs.setString('azure_key', keyController.text);
                        await prefs.setString('azure_region', regionController.text);
                        final savedKey = await prefs.getString('azure_key');
                        final savedRegion = await prefs.getString('azure_region');
                        debugPrint('配置保存成功，验证读取: key=$savedKey, region=$savedRegion');
                        
                        // 先停止当前服务
                        try {
                          await speechChannel.invokeMethod('stopTranslation');
                        } catch (e) {
                          debugPrint('停止翻译服务失败: $e');
                        }
                        
                        // 重新初始化服务
                        await speechChannel.invokeMethod('initSpeechService', {
                          'key': keyController.text,
                          'region': regionController.text,
                          'targetLanguage': selectedTargetLanguage ?? 'en'
                        });
                        
                        onLanguageChanged(selectedTargetLanguage);
                        
                        Navigator.pop(context);
                      } on PlatformException catch (e) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('保存失败: ${e.message}'))
                        );
                      } catch (e) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('保存失败: $e'))
                        );
                      }
                    }
                  },
                  child: const Text('保存'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}