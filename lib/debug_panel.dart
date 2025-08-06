import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

class DebugPanel extends StatefulWidget {
  final double audioLevel;
  final String eventMessage;
  final bool isRecording;
  final bool isTranslating;
  final bool isInitialized;
  final String? selectedTargetLanguage;
  final Map<String, String> languages;

  const DebugPanel({
    super.key,
    required this.audioLevel,
    required this.eventMessage,
    required this.isRecording,
    required this.isTranslating,
    required this.isInitialized,
    required this.selectedTargetLanguage,
    required this.languages,
  });

  @override
  State<DebugPanel> createState() => _DebugPanelState();
}

class _DebugPanelState extends State<DebugPanel> {
  bool _isMinimized = false;
  Offset _position = Offset(16, 16);
  DateTime? _lastTap;

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) return const SizedBox.shrink();

    return Positioned(
      left: _position.dx,
      top: _position.dy,
      child: GestureDetector(
        onPanUpdate: (details) {
          setState(() {
            _position = Offset(
              _position.dx + details.delta.dx,
              _position.dy + details.delta.dy,
            );
          });
        },
        child: MouseRegion(
          cursor: SystemMouseCursors.grab,
          child: Opacity(
            opacity: 0.7,
            child: _isMinimized
                ? GestureDetector(
                    onTap: () {
                      final now = DateTime.now();
                      if (_lastTap != null && 
                          now.difference(_lastTap!) < Duration(milliseconds: 300)) {
                        setState(() {
                          _isMinimized = false;
                        });
                      }
                      _lastTap = now;
                    },
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: Colors.grey[800],
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.expand_more,
                          color: Colors.white, size: 16),
                    ),
                  )
                : GestureDetector(
                    onDoubleTap: () {
                      setState(() {
                        _isMinimized = true;
                      });
                    },
                    child: Container(
                      width: 300,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey[800],
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('调试信息',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold
                                  )),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text('状态: ${widget.eventMessage}',
                              style: const TextStyle(color: Colors.white)),
                          const SizedBox(height: 4),
                          Text('音频等级: ${widget.audioLevel.toStringAsFixed(2)}',
                              style: const TextStyle(color: Colors.white)),
                          const SizedBox(height: 4),
                          Text('录音中: ${widget.isRecording}',
                              style: const TextStyle(color: Colors.white)),
                          const SizedBox(height: 4),
                          Text('翻译中: ${widget.isTranslating}',
                              style: const TextStyle(color: Colors.white)),
                          const SizedBox(height: 4),
                          Text('已初始化: ${widget.isInitialized}',
                              style: const TextStyle(color: Colors.white)),
                          const SizedBox(height: 4),
                          Text('目标语言: ${widget.languages[widget.selectedTargetLanguage]}',
                              style: const TextStyle(color: Colors.white)),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}