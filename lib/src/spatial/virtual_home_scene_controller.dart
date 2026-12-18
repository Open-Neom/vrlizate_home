import 'package:flutter/scheduler.dart';
import 'package:sint/sint.dart';
import 'package:vrlizate_commons/vrlizate_commons.dart' show VrSintController;
import 'package:vrlizate_scene/vrlizate_scene.dart'
    show VrLook, VrQualityPreset;

/// Reactive SINT controller for [VirtualHomeScene] HUD, modal, and render state.
///
/// Decouples frequent status banners, zone names, hover messages, and overlay
/// transitions from the 3D [StereoSceneView] widget subtree using granular
/// [Obx] islands. When the visor HUD is hidden, status message writes trigger
/// zero Flutter widget rebuilds.
class VirtualHomeSceneController extends VrSintController {
  VirtualHomeSceneController({
    required VrLook initialLook,
    required String initialLookName,
    required VrQualityPreset initialQuality,
    required bool initialHudHidden,
    required bool initialFlatConsole,
  }) : currentLook = Rx<VrLook>(initialLook),
       lookName = initialLookName.obs,
       qualityPreset = Rx<VrQualityPreset>(initialQuality),
       hudHidden = initialHudHidden.obs,
       flatConsole = initialFlatConsole.obs;

  /// Active color grading / visual preset passed to [StereoSceneView].
  final Rx<VrLook> currentLook;

  /// Display name of [currentLook] shown in the top quick controls.
  final RxString lookName;

  /// Active GPU quality tier for [StereoSceneView] and quick controls.
  final Rx<VrQualityPreset> qualityPreset;

  /// Whether 2D preparation controls are hidden (visor/headset interaction mode).
  final RxBool hudHidden;

  /// Mirrors `vrHandheldConsoleMode` for flat console vs. stereo visor HUDs.
  final RxBool flatConsole;

  /// True while a child experience, pairing route, or catalog route is active.
  final RxBool isDemoActive = false.obs;

  /// True during the brief fade-out veil when launching a world/experience.
  final RxBool isEnteringDemo = false.obs;

  /// True while smooth teleport/jump locomotion veil is active.
  final RxBool isJumping = false.obs;

  /// True during the brief splash transition returning from controller pairing.
  final RxBool isReturningFromPairing = false.obs;

  /// True when a paired 2nd smartphone / remote controller is connected.
  final RxBool isRemoteConnected = false.obs;

  /// True when the remote controller laser pointer mode is active.
  final RxBool remoteLaserMode = false.obs;

  /// True when the remote laser ray currently intersects an interactive target.
  final RxBool remoteLaserHitsTarget = false.obs;

  /// True while hiding reticle & panels for an assistant vision frame capture.
  final RxBool assistantCapturing = false.obs;

  /// True when gamepad pointer mode is active on the scene reticle.
  final RxBool pointerActive = false.obs;

  /// True when [VrInputArbiter] currently suppresses gaze auto-selection.
  final RxBool gazeSuppressed = false.obs;

  /// True when any world-anchored 3D modal (room, options, assistant, NPC) is open.
  final RxBool hasWorldModal = false.obs;

  /// True when the open world-anchored 3D modal mesh has finished rasterizing.
  final RxBool worldModalReady = false.obs;

  /// Current plaza/room zone label displayed in the monoscopic center HUD.
  final RxString currentZoneName = 'Biblioteca'.obs;

  /// Contextual status message displayed in the monoscopic preparation HUD.
  final RxString statusMessage =
      'Usa el mando para caminar y enfocar un lugar o personaje.'.obs;

  bool get _inBuildPhase =>
      SchedulerBinding.instance.schedulerPhase ==
      SchedulerPhase.persistentCallbacks;

  /// Executes [action] in a synchronous [Sint.batch], automatically deferring
  /// notifications via [Sint.frameBatch] when invoked during Flutter's build
  /// phase (`didUpdateWidget` / `didChangeDependencies`) or when [immediate] is
  /// `false`.
  void runBatch(VoidCallback action, {bool immediate = true}) {
    if (isClosed) return;
    if (!immediate || _inBuildPhase) {
      Sint.frameBatch(action);
    } else {
      Sint.batch(action);
    }
  }

  /// Safely updates a reactive signal without triggering `markNeedsBuild`
  /// during Flutter's build phase or after controller teardown.
  void setRx<T>(Rx<T> rx, T value, {bool immediate = true}) {
    if (isClosed || rx.peek == value) return;
    if (!immediate || _inBuildPhase) {
      Sint.frameBatch(() => rx.value = value);
    } else {
      rx.value = value;
    }
  }

  /// Synchronizes modal open & readiness flags atomically.
  void syncWorldModal({
    required bool open,
    required bool ready,
    bool immediate = true,
  }) {
    runBatch(() {
      hasWorldModal.value = open;
      worldModalReady.value = ready;
    }, immediate: immediate);
  }

  /// Synchronizes pointer/gaze suppression flags with O(1) no-op fast path.
  void syncPointerInput({
    required bool isPointerActive,
    required bool isGazeSuppressed,
  }) {
    if (isClosed) return;
    if (pointerActive.peek == isPointerActive &&
        gazeSuppressed.peek == isGazeSuppressed) {
      return;
    }
    runBatch(() {
      pointerActive.value = isPointerActive;
      gazeSuppressed.value = isGazeSuppressed;
    });
  }
}
