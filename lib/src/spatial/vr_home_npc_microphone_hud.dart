import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:vrlizate_scene/vrlizate_scene.dart';

import 'vr_home_spatial_bindings.dart';

/// Replaces the ordinary Home hint while its NPC microphone is in use.
class VrHomeNpcMicrophoneHud extends StatelessWidget {
  const VrHomeNpcMicrophoneHud({
    super.key,
    required this.state,
    required this.onFinish,
    required this.idleChild,
  });

  final ValueListenable<VrHomeNpcMicrophoneState> state;
  final VoidCallback onFinish;
  final Widget idleChild;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<VrHomeNpcMicrophoneState>(
      valueListenable: state,
      child: idleChild,
      builder: (context, phase, child) {
        if (phase == VrHomeNpcMicrophoneState.idle) return child!;
        final listening = phase == VrHomeNpcMicrophoneState.listening;
        final label = listening
            ? 'Escuchando · X para terminar'
            : 'Preparando micrófono…';
        return StereoHudOverlay(
          alignment: const Alignment(0, 0.50),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          builder: (context, eye) {
            return ExcludeSemantics(
              excluding: eye != 0,
              child: Semantics(
                container: true,
                liveRegion: true,
                button: listening,
                label: label,
                onTap: listening ? onFinish : null,
                child: ExcludeSemantics(
                  child: Material(
                    color: const Color(0xFF122238),
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      onTap: listening ? onFinish : null,
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: listening
                                ? const Color(0xFF72E3BC)
                                : const Color(0xFFA9BCD3),
                          ),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              listening ? Icons.mic : Icons.hourglass_top,
                              color: Colors.white,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                label,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
