import 'package:flutter/material.dart';
import 'dart:math' as math;

class VoiceSphereWidget extends StatefulWidget {
  final double volume; // 0.0 ~ 1.0
  final Size size;
  final double glowIntensityFactor; // New parameter for glow intensity

  const VoiceSphereWidget({
    Key? key,
    required this.volume,
    this.size = const Size(280, 280),
    this.glowIntensityFactor = 1.0, // Default factor is 1.0
  }) : super(key: key);

  @override
  _VoiceSphereWidgetState createState() => _VoiceSphereWidgetState();
}

class _VoiceSphereWidgetState extends State<VoiceSphereWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  double _smoothedVolume = 0.0;
  final List<LightLayer> _layers = [];
  late Color _baseSphereColor;
  late Color _glowColor;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    )..repeat();

    _layers.addAll([
      LightLayer(
        color: const Color(0xFF00C8FF).withAlpha((0.7 * 255).toInt()),
        speed: 0.0012,
        radius: 0.8,
        baseSize: 1.4,
        rotationSpeed: 0.0005,
      ),
      LightLayer(
        color: const Color(0xFF64FFC8).withAlpha((0.6 * 255).toInt()),
        speed: -0.0015,
        radius: 0.7,
        baseSize: 1.3,
        rotationSpeed: -0.0004,
      ),
      LightLayer(
        color: const Color(0xFFFF9632).withAlpha((0.5 * 255).toInt()),
        speed: 0.0018,
        radius: 0.6,
        baseSize: 1.2,
        rotationSpeed: 0.0006,
      ),
      LightLayer(
        color: const Color(0xFFC864FF).withAlpha((0.6 * 255).toInt()),
        speed: -0.0012,
        radius: 0.5,
        baseSize: 1.1,
        rotationSpeed: -0.0005,
      ),
    ]);
  }

  void _updateColorsBasedOnTheme() {
    final brightness = Theme.of(context).brightness;
    _baseSphereColor = brightness == Brightness.dark
        ? const Color(0xFF1E1E32).withAlpha((0.6 * 255).toInt())
        : const Color(0xFFF0F0F0).withAlpha((0.8 * 255).toInt());

    _glowColor = brightness == Brightness.dark
        ? const Color(0xFF64B4FF)
        : const Color(0xFF4285F4);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateColorsBasedOnTheme();
  }

  @override
  void didUpdateWidget(VoiceSphereWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.volume != oldWidget.volume) {
      _smoothedVolume = _easeInOutCubic(widget.volume);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _easeInOutCubic(double t) {
    return t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;
  }

  @override
  Widget build(BuildContext context) {
    final glowIntensity = _smoothedVolume * 0.8 * widget.glowIntensityFactor;
    final sphereSize = Size(widget.size.width * 0.85, widget.size.height * 0.85);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final time = DateTime.now().millisecondsSinceEpoch;

        return SizedBox(
          width: widget.size.width,
          height: widget.size.height,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Outer glow (not clipped)
              if (glowIntensity > 0)
                Container(
                  width: sphereSize.width * (1 + glowIntensity * 0.5),
                  height: sphereSize.height * (1 + glowIntensity * 0.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: _glowColor
                            .withAlpha((150 * glowIntensity).toInt()),
                        blurRadius:
                            40 * glowIntensity * widget.glowIntensityFactor,
                        spreadRadius:
                            10 * glowIntensity * widget.glowIntensityFactor,
                      ),
                    ],
                  ),
                ),

              // Main sphere with clipping
              ClipOval(
                child: Container(
                  width: sphereSize.width,
                  height: sphereSize.height,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _baseSphereColor,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.white.withAlpha(
                            (0.05 + glowIntensity * 0.05) * 255 ~/ 1),
                        blurRadius: 15,
                        spreadRadius: 0,
                      ),
                      BoxShadow(
                        color: _glowColor.withAlpha(
                            (0.3 + glowIntensity * 0.4) * 255 ~/ 1),
                        blurRadius: 40 +
                            glowIntensity * 50 * widget.glowIntensityFactor,
                        spreadRadius: 0,
                      ),
                    ],
                    border: Border.all(
                      color: Colors.white.withAlpha((0.05 * 255).toInt()),
                      width: 1,
                    ),
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // Light layers
                      ..._layers.map((layer) {
                        final angle = time * layer.speed;
                        final x = 50 + math.cos(angle) * layer.radius * 20;
                        final y = 50 + math.sin(angle * 0.9) * layer.radius * 20;
                        final scale =
                            layer.baseSize * (0.85 + _smoothedVolume * 0.3);
                        final opacity = 0.3 + _smoothedVolume * 0.6;

                        return Positioned(
                          left: x / 100 * sphereSize.width -
                              sphereSize.width * scale / 2,
                          top: y / 100 * sphereSize.height -
                              sphereSize.height * scale / 2,
                          child: Transform.rotate(
                            angle: time * layer.rotationSpeed,
                            child: Opacity(
                              opacity: opacity *
                                  (0.9 - _layers.indexOf(layer) * 0.15),
                              child: Container(
                                width: sphereSize.width * scale,
                                height: sphereSize.height * scale,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(
                                    colors: [
                                      layer.color,
                                      Colors.transparent,
                                    ],
                                    stops: const [0.6, 1.0],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),

                      // Frosted glass effect
                      Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            center: const Alignment(-0.4, -0.4),
                            colors: [
                              Colors.white.withAlpha((0.1 * 255).toInt()),
                              Colors.transparent,
                            ],
                            stops: const [0.7, 1.0],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class LightLayer {
  final Color color;
  final double speed;
  final double radius;
  final double baseSize;
  final double rotationSpeed;

  LightLayer({
    required this.color,
    required this.speed,
    required this.radius,
    required this.baseSize,
    required this.rotationSpeed,
  });
}