import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:vrlizate_avatar/vrlizate_avatar.dart';
import 'package:flutter/material.dart';
import 'package:sint/sint.dart';
import 'package:vrlizate_commons/vrlizate_commons.dart'
    show VrDependencyBinder, VrTranslationRegistry;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;
import 'package:vrlizate_joystick/vrlizate_joystick.dart'
    show VrHapticHand, VrHapticPattern, VrKs31Haptics, VrMiniControllerSettings;
import 'package:vrlizate_scene/vrlizate_scene.dart';
import 'package:vrlizate/vrlizate.dart' show VrSpatialInputState;

import '../../utils/constants/vr_home_constants.dart';
import '../../utils/constants/vr_home_translation_constants.dart';
import 'laser_pointer_node.dart';
import 'demo_preview_data.dart';
import 'home_ecosystem_layout.dart';
import 'home_lobby_layout.dart';
import 'home_peer_presence.dart';
import 'home_plaza_crowd.dart';
import 'home_visual_style.dart';
import 'home_room_portal_immersion.dart';
import 'vr_home_plaza_tutorial.dart';
import 'home_spatial_metrics.dart';
import 'home_walk_space.dart';
import 'home_wall_mural.dart';
import 'home_world_interaction.dart';
import 'home_showcase.dart';
import 'portal_gaze_rearm.dart';
import 'virtual_home_hud_coordinator.dart';
import 'virtual_home_locomotion_controller.dart';
import 'virtual_home_models.dart';
import 'virtual_home_scene_controller.dart';
import 'virtual_home_world_builder.dart';
import 'vr_demo_library_model.dart';
import 'vr_demo_library_panel.dart';
import 'vr_home_input_policy.dart';
import 'vr_home_panel_input.dart';
import 'vr_home_library_drag.dart';
import 'vr_home_loading_splash_overlay.dart';
import 'vr_home_npc_microphone_hud.dart';
import 'vr_home_spatial_bindings.dart';
import 'vr_home_room_panel.dart';
import '../ecosystem/vr_home_room_controller.dart';
import '../ecosystem/vr_home_room_presentation.dart';
import '../theme/vr_home_theme.dart';
import '../theme/vr_home_lighting.dart';
import '../ecosystem/vr_home_ecosystem_room.dart';
import 'package:vrlizate_joystick/vrlizate_joystick.dart';

/// Compact readable assistant output; never allocate an unbounded text texture.
String vrHomeAssistantDescription(String text) {
  final compact = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (compact.isEmpty) {
    return 'Habla con el asistente, pregunta qué estás viendo o pide ayuda aquí.';
  }
  final characters = compact.runes.take(701).toList(growable: false);
  return characters.length <= 700
      ? String.fromCharCodes(characters)
      : '${String.fromCharCodes(characters.take(699))}…';
}

enum _HomeBackAction {
  silence('Callar'),
  cancelTravel('Detener'),
  close('Cerrar'),
  hide('Ocultar'),
  stand('Levantarse'),
  jump('Saltar');

  const _HomeBackAction(this.caption);
  final String caption;
}

/// A JSON-only snapshot in Home world units; orientation is explicitly radians.
/// No Flutter/scene nodes, controller objects or device identifiers cross the
/// host assistant boundary.
Map<String, Object?> vrHomeAssistantContext({
  required String zone,
  required vm.Vector3 eye,
  required vm.Vector3 forward,
  required double yaw,
  required double pitch,
  Map<String, String>? target,
  String? buttonId,
  String? buttonLabel,
}) {
  double finite(double value) => value.isFinite ? value : 0;
  Map<String, Object?> vector(vm.Vector3 value) => {
    'x': finite(value.x),
    'y': finite(value.y),
    'z': finite(value.z),
  };
  return {
    'experience': 'home',
    'zone': zone,
    'camera': {
      'position': vector(eye),
      'forward': vector(forward),
      'orientation': {
        'yaw': finite(yaw),
        'pitch': finite(pitch),
        'unit': 'radians',
      },
    },
    if (target != null) 'target': Map<String, String>.of(target),
    if (buttonId != null)
      'button': {'id': buttonId, if (buttonLabel != null) 'label': buttonLabel},
  };
}

/// Host-independent spatial presentation. The callbacks are also the input
/// targets for gaze, the controller's A button and the laser.
Future<VrWorldActionPanel3D> createVrHomeAssistantPanel({
  required VrHomeSpatialBindings bindings,
  required VrWorldPose pose,
  required String text,
  required bool busy,
  required bool listening,
  required void Function(String) onAction,
  required void Function(VrHomePrompt) onPrompt,
  required VoidCallback onClose,
  required VoidCallback onTogglePrompts,
  bool showPrompts = false,
  VrHomeThemeData theme = VrHomeThemeData.aurora,
  VrControlMeshBuilder? meshBuilder,
  VrWorldTextNodeBuilder? textNodeBuilder,
}) {
  final hasAssistant = bindings.onAssistantAction != null;
  final shortcutPage = hasAssistant && showPrompts;
  final actions = <VrWorldAction>[
    if (hasAssistant && !shortcutPage) ...[
      VrWorldAction(
        id: 'assistant:listen',
        label: listening ? 'Terminar voz' : 'Hablar',
        enabled: !busy || listening,
        onPressed: () => onAction('listen'),
      ),
      VrWorldAction(
        id: 'assistant:vision',
        label: 'Qué estoy viendo',
        enabled: !busy && !listening,
        onPressed: () => onAction('vision'),
      ),
      VrWorldAction(
        id: 'assistant:help',
        label: 'Ayuda aquí',
        enabled: !busy && !listening,
        onPressed: () => onAction('help'),
      ),
      VrWorldAction(
        id: 'assistant:cancel',
        label: 'Detener',
        onPressed: () => onAction('cancel'),
      ),
    ],
    if (!hasAssistant || shortcutPage)
      for (final prompt in bindings.prompts)
        VrWorldAction(
          id: 'prompt:${prompt.id}',
          label: prompt.displayLabel,
          color: prompt.isCloseAction ? theme.muted : theme.accent,
          onPressed: () => onPrompt(prompt),
        ),
    if (hasAssistant && bindings.prompts.isNotEmpty)
      VrWorldAction(
        id: 'assistant:shortcuts',
        label: shortcutPage ? 'Conversar' : 'Accesos rápidos',
        onPressed: onTogglePrompts,
      ),
    if ((hasAssistant && !shortcutPage) ||
        !bindings.prompts.any((prompt) => prompt.isCloseAction))
      VrWorldAction(
        id: 'close',
        label: 'Cerrar · B',
        color: theme.muted,
        onPressed: onClose,
      ),
  ];
  return VrWorldActionPanel3D.create(
    name: 'itzli',
    pose: pose,
    title: bindings.assistantTitle,
    subtitle: shortcutPage
        ? 'ACCESOS RÁPIDOS · ELIGE CON EL MANDO'
        : listening
        ? 'ESCUCHANDO · TERMINAR VOZ PARA ENVIAR'
        : busy
        ? 'PENSANDO · PUEDES DETENER'
        : 'ELIGE CON MIRADA, LÁSER O JOYSTICK',
    description: hasAssistant ? '' : 'Este panel queda fijo en el mundo.',
    content: hasAssistant && !shortcutPage
        ? VrWidgetSurface3D(
            name: 'itzli_response',
            availableWidth: 1.72,
            maxHeight: .74,
            logicalSize: const Size(1120, 450),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: ColoredBox(
                color: const Color(0xFF080816),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  // Keep short answers near the panel's middle when the viewer
                  // tilts down and the top of this world-anchored card leaves FOV.
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      vrHomeAssistantDescription(text),
                      maxLines: 11,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFE2E8F0),
                        fontFamily: 'Roboto',
                        fontSize: 30,
                        height: 1.24,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          )
        : null,
    actions: actions,
    columns: actions.length > 1 ? 2 : 1,
    width: 1.48,
    buttonHeight: .14,
    actionSpacing: .034,
    columnSpacing: .056,
    accentColor: theme.accent,
    meshBuilder: meshBuilder,
    textNodeBuilder: textNodeBuilder,
  );
}

/// Spatial 3D Options & Quick Menu panel summonable from anywhere in the Mall
/// via the Joystick (`R` button or `Opciones` dock action).
Future<VrWorldActionPanel3D> createVrHomeOptionsPanel({
  required VrHomeSpatialBindings bindings,
  required VrWorldPose pose,
  required String lookName,
  required VrQualityPreset qualityPreset,
  required bool hasMallPortals,
  required void Function(String actionId) onAction,
  required VoidCallback onClose,
  VrHomeThemeData theme = VrHomeThemeData.aurora,
  VrControlMeshBuilder? meshBuilder,
  VrWorldTextNodeBuilder? textNodeBuilder,
}) {
  final actions = <VrWorldAction>[
    VrWorldAction(
      id: VrHomeConstants.lookActionId,
      label: '${VrHomeTranslationConstants.optionsLookPrefix}$lookName',
      onPressed: () => onAction(VrHomeConstants.lookActionId),
    ),
    VrWorldAction(
      id: VrHomeConstants.qualityActionId,
      label:
          '${VrHomeTranslationConstants.optionsQualityPrefix}${qualityPreset.tier.name.toUpperCase()}',
      onPressed: () => onAction(VrHomeConstants.qualityActionId),
    ),
    VrWorldAction(
      id: VrHomeConstants.recenterActionId,
      label: VrHomeTranslationConstants.optionsRecenterLabel,
      onPressed: () => onAction(VrHomeConstants.recenterActionId),
    ),
    if (hasMallPortals)
      VrWorldAction(
        id: 'rooms',
        label: VrHomeTranslationConstants.optionsMallPlazaLabel,
        onPressed: () => onAction('rooms'),
      ),
    for (final (extraId, extraLabel) in bindings.extraDockActions)
      VrWorldAction(
        id: extraId,
        label: extraLabel,
        onPressed: () => onAction(extraId),
      ),
    if (bindings.onOpenSpatialSettings != null)
      VrWorldAction(
        id: VrHomeConstants.spatialSettingsActionId,
        label: VrHomeTranslationConstants.optionsSpatialSensorsLabel,
        onPressed: () => onAction(VrHomeConstants.spatialSettingsActionId),
      ),
    if (bindings.onOpenCastSettings != null)
      VrWorldAction(
        id: 'cast',
        label: VrHomeTranslationConstants.optionsCastLabel,
        onPressed: () => onAction('cast'),
      ),
    if (bindings.onPair != null)
      VrWorldAction(
        id: 'pair',
        label: VrHomeTranslationConstants.optionsPairLabel,
        onPressed: () => onAction('pair'),
      ),
    if (bindings.calibrationExperienceId != null)
      VrWorldAction(
        id: 'calibrate',
        label: VrHomeTranslationConstants.optionsCalibrateLensesLabel,
        onPressed: () => onAction('calibrate'),
      ),
    VrWorldAction(
      id: 'close',
      label: 'Cerrar · B',
      color: theme.muted,
      onPressed: onClose,
    ),
  ];
  return VrWorldActionPanel3D.create(
    name: VrHomeConstants.optionsPanelName,
    pose: pose,
    title: VrHomeTranslationConstants.optionsPanelTitle,
    subtitle: VrHomeTranslationConstants.optionsPanelSubtitle,
    description: VrHomeTranslationConstants.optionsPanelDescription,
    actions: actions,
    columns: 2,
    width: 1.50,
    buttonHeight: .14,
    actionSpacing: .034,
    columnSpacing: .056,
    accentColor: theme.accent,
    meshBuilder: meshBuilder,
    textNodeBuilder: textNodeBuilder,
  );
}

/// Spatial 3D NPC conversation panel showing readable text generated by the
/// embedded spatial AI (SAIA `1D`/`2D`/`3D`) plus an explicit optional TTS
/// button (`Leer en voz` / `Callar voz`), quick in-character prompts, and mic.
Future<VrWorldActionPanel3D> createVrHomeNpcDialoguePanel({
  required VrHomeNpcDescriptor npc,
  required VrWorldPose pose,
  required String text,
  required bool busy,
  required bool listening,
  required bool speakingTts,
  required void Function(String actionId) onAction,
  required VoidCallback onClose,
  String? subtitleOverride,
  bool enableWriteAction = false,
  VrHomeThemeData theme = VrHomeThemeData.aurora,
  VrControlMeshBuilder? meshBuilder,
  VrWorldTextNodeBuilder? textNodeBuilder,
}) {
  final displayBody = text.trim().isEmpty ? npc.ambientComment : text;
  final idleSubtitle =
      (subtitleOverride != null && subtitleOverride.trim().isNotEmpty)
      ? subtitleOverride.trim()
      : 'IA EMBEBIDA · OPCIONAL LEER EN VOZ (TTS)';
  final actions = <VrWorldAction>[
    if (VrHomePlazaTutorial.isGuide(npc.id))
      VrWorldAction(
        id: 'npc:tutorial_next',
        label: VrHomePlazaTutorial.advancePanelLabel(displayBody),
        enabled: !busy && !listening,
        onPressed: () => onAction('tutorial_next'),
      )
    else if (VrHomeExperienceGuides.isExperienceGuide(npc.id))
      VrWorldAction(
        id: 'npc:guide_next',
        label: VrHomeExperienceGuides.advancePanelLabel(
          npc.guideSteps,
          displayBody,
        ),
        enabled: !busy && !listening,
        onPressed: () => onAction('guide_next'),
      ),
    VrWorldAction(
      id: 'npc:recommend',
      label: 'Recomiéndame algo',
      enabled: !busy && !listening,
      onPressed: () => onAction('recommend'),
    ),
    VrWorldAction(
      id: 'npc:about_place',
      label: 'Sobre este lugar',
      enabled: !busy && !listening,
      onPressed: () => onAction('about_place'),
    ),
    VrWorldAction(
      id: 'npc:surprise',
      label: 'Sorpréndeme',
      enabled: !busy && !listening,
      onPressed: () => onAction('surprise'),
    ),
    VrWorldAction(
      id: 'npc:listen',
      label: listening ? 'Terminar voz' : 'Hablar (Voz)',
      enabled: !busy || listening,
      onPressed: () => onAction('listen'),
    ),
    if (enableWriteAction)
      VrWorldAction(
        id: 'npc:write',
        label: 'Escribir (WordSphere)',
        enabled: !busy && !listening,
        onPressed: () => onAction('write'),
      ),
    VrWorldAction(
      id: 'npc:tts',
      label: speakingTts ? 'Callar voz (TTS)' : 'Leer en voz (TTS)',
      enabled: speakingTts || (!busy && !listening && displayBody.trim().isNotEmpty),
      color: speakingTts ? theme.secondary : theme.accent,
      onPressed: () => onAction('tts'),
    ),
    VrWorldAction(
      id: 'close',
      label: 'Cerrar · B',
      color: theme.muted,
      onPressed: onClose,
    ),
  ];
  return VrWorldActionPanel3D.create(
    name: 'npc_dialogue',
    pose: pose,
    title: '${npc.displayName} · ${npc.role}',
    subtitle: listening
        ? 'ESCUCHANDO TU VOZ · TERMINAR VOZ PARA ENVIAR'
        : busy
        ? 'IA EMBEBIDA RESPONDIENDO EN PERSONAJE…'
        : speakingTts
        ? 'LEYENDO EN VOZ ALTA (TTS) · PULSA CALLAR VOZ'
        : idleSubtitle,
    description: '',
    content: VrWidgetSurface3D(
      name: 'npc_saia_response',
      availableWidth: 1.76,
      maxHeight: .74,
      logicalSize: const Size(1120, 450),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: ColoredBox(
          color: const Color(0xFF080D1A),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                vrHomeAssistantDescription(displayBody),
                maxLines: 11,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFFE2E8F0),
                  fontFamily: 'Roboto',
                  fontSize: 30,
                  height: 1.24,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
    actions: actions,
    columns: 2,
    width: 1.48,
    buttonHeight: .14,
    actionSpacing: .034,
    columnSpacing: .056,
    accentColor: theme.accent,
    meshBuilder: meshBuilder,
    textNodeBuilder: textNodeBuilder,
  );
}

/// Reusable stereoscopic lobby with world-anchored catalog and navigation.
///
/// The host supplies experiences and optional controller/assistant capabilities.
/// This scene owns rendering, collision, locomotion and its input subscriptions;
/// permissions, transport startup, inference and route construction stay outside.
class VirtualHomeScene extends StatefulWidget {
  const VirtualHomeScene({
    super.key,
    required this.bindings,
    this.theme = VrHomeThemeData.aurora,
    this.visualStyle = VrHomeVisualStyle.original,
    this.lighting,
    this.openPairingOnStart = false,
    this.startInHeadsetMode = false,
  });

  final VrHomeSpatialBindings bindings;
  final VrHomeThemeData theme;
  final VrHomeVisualStyle visualStyle;
  /// Omit to retain the lighting authored by the theme.
  final VrHomeLighting? lighting;

  final bool openPairingOnStart;

  /// Enter stereoscopic interaction immediately; hosts can prepare pairing first.
  final bool startInHeadsetMode;

  @override
  State<VirtualHomeScene> createState() => _VirtualHomeSceneState();
}

class _VirtualHomeSceneState extends State<VirtualHomeScene>
    with WidgetsBindingObserver {
  late final String _controllerTag =
      'virtual_home_scene_${identityHashCode(this)}';
  late final VirtualHomeSceneController _ui;
  bool _disposing = false;

  late final Scene _scene;
  late final StereoHeadRig _rig;

  // Visual Quality & Looks (backed by VirtualHomeSceneController)
  VrLook get _currentLook => _ui.currentLook.peek;
  set _currentLook(VrLook value) => _ui.setRx(_ui.currentLook, value);
  String get _lookName => _ui.lookName.peek;
  set _lookName(String value) => _ui.setRx(_ui.lookName, value);
  VrQualityPreset get _qualityPreset => _ui.qualityPreset.peek;
  set _qualityPreset(VrQualityPreset value) =>
      _ui.setRx(_ui.qualityPreset, value);

  void _batchUi(VoidCallback fn, {bool immediate = true}) {
    if (_disposing) return;
    _ui.runBatch(fn, immediate: immediate);
  }

  void _syncWorldModalUi({bool immediate = true}) {
    if (_disposing) return;
    _ui.syncWorldModal(
      open: _hasWorldModal,
      ready: _worldModalReady,
      immediate: immediate,
    );
  }

  // Modular Subsystems
  late VirtualHomeWorldBuilder _worldBuilder;
  Timer? _homeLightTimer;
  bool _wasInheritingFog = false;

  void _syncHomeLighting() {
    _homeLightTimer?.cancel();
    _worldBuilder.setLighting(widget.lighting);
    if (_foreground && widget.lighting == VrHomeLighting.automatic) {
      // A clock or timezone change is reflected within one minute while active.
      _homeLightTimer = Timer.periodic(const Duration(minutes: 1), (_) {
        final previous = _worldBuilder.resolveHubLook(_currentLook);
        _worldBuilder.setLighting(widget.lighting);
        if (mounted && previous != _worldBuilder.resolveHubLook(_currentLook)) {
          setState(() {});
        }
      });
    }
  }

  final VirtualHomeLocomotionController _locomotion =
      VirtualHomeLocomotionController();
  late HomeWalkSpace _walkSpace;
  HomeInteractiveSeat? _seatedSeat;
  HomeInteractiveSeat? _focusedSeat;
  double? _focusedSeatDistance;
  HomeInteractiveTarget? _focusedTarget;
  Node? _hoveredNode;
  double? _hoveredHitDistance;
  HomeExhibit? _hoveredExhibit;
  ValueListenable<List<HomeWallMural>>? _wallMuralsListenable;
  VrHomeEcosystemRoom? _hoveredRoom;
  bool _hoveredLibrary = false;
  vm.Vector3? _lastSafePosition;
  VrSpatialInputState get _gamepadMotion => _homeGamepad.motion;
  double _swimMoveX = 0.0;
  double _swimMoveY = 0.0;
  double _mudraLookX = 0.0;
  double _mudraLookY = 0.0;
  final PortalGazeRearm _portalRearm = PortalGazeRearm();
  VrDemoLibraryPanel? _library;
  int _libraryGeneration = 0;
  int _hostGeneration = 0;

  // Hardware Computer Vision, Voice & 2nd Phone Controller Services
  VrHomeSpatialBindings get _bindings => widget.bindings;
  VrRemoteControllerService get _remoteController => _bindings.remoteController;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  bool _gamepadAttached = false;
  late final LaserPointerNode _laserPointer;
  bool _gamepadLaserActive = false;
  bool _gamepadTriggerVisualHeld = false;
  vm.Ray? _lastGamepadLaserRay;
  String? _lastLaserHoverKey;

  /// Farthest surface the laser reticle lands on; beyond it only the stub
  /// shows, as with an empty room on Quest.
  static const double _laserReticleRange = 40.0;
  final VrHomeRemotePointer _remotePointer = VrHomeRemotePointer();
  final _panelInput = VrHomePanelInput();
  final _libraryDrag = VrHomeLibraryDrag();
  final VrHomeGamepadPolicy _homeGamepad = VrHomeGamepadPolicy();
  late final VrInputArbiter _arbiter;
  late final VrGamepadDriver _gamepadDriver;
  bool _remotePrimaryDown = false;
  double _remoteAHoldSeconds = 0.0;
  bool _remoteBackDown = false;
  bool _remoteXDown = false, _remoteYDown = false;
  bool _remoteMenuDown = false;
  bool _remoteJumpDown = false;
  bool _remoteLrChordLatched = false;
  bool _libraryHiddenByUser = false;
  bool _modalLaserTriggerQueued = false;
  Node? _modalLaserTarget;
  bool get _isDemoActive => _ui.isDemoActive.peek;
  set _isDemoActive(bool value) => _ui.setRx(_ui.isDemoActive, value);
  bool get _isEnteringDemo => _ui.isEnteringDemo.peek;
  set _isEnteringDemo(bool value) => _ui.setRx(_ui.isEnteringDemo, value);
  // The optical frame and remote overlay can both reparent the viewport
  // during controller calibration. Move its element with them, including the
  // GPU view and the current rig, instead of starting a second renderer.
  final _viewportKey = GlobalKey(debugLabel: 'home-viewport');
  bool _routeVisible = true;
  bool _modalNavigationLatched = false;
  final VrDpadLatch _libraryDpadLatch = VrDpadLatch();
  bool _libraryDpadFocusActive = false;

  bool get _isRemoteConnected => _ui.isRemoteConnected.peek;
  set _isRemoteConnected(bool value) =>
      _ui.setRx(_ui.isRemoteConnected, value);
  bool get _remoteLaserMode => _ui.remoteLaserMode.peek;
  set _remoteLaserMode(bool value) => _ui.setRx(_ui.remoteLaserMode, value);
  bool get _remoteLaserHitsTarget => _ui.remoteLaserHitsTarget.peek;
  set _remoteLaserHitsTarget(bool value) =>
      _ui.setRx(_ui.remoteLaserHitsTarget, value);
  bool _lastRemoteRecenter = false;

  // Interaction State
  FloorWaypoint? _hoveredWaypoint;
  PortalPedestal? _hoveredPedestal;
  DemoPreviewData? _demoAfterJump;
  late VrHomeRoomController _roomController;
  VrWorldActionPanel3D? _roomPanel;
  VrWorldPose? _roomPose;
  VrHomeRoomPresentation? _roomPresentation;
  int _roomPanelGeneration = 0;
  int _roomPage = 0;
  bool _suppressRoomRebuild = false;
  bool _foreground = true;
  bool _homeProducersSuspended = false;
  VrWorldActionPanel3D? _itzliPanel;
  bool _itzliOpen = false;
  int _itzliGeneration = 0;
  int _assistantSession = 0;
  VrWorldPose? _itzliPose;
  VrWorldActionPanel3D? _optionsPanel;
  bool _optionsOpen = false;
  int _optionsGeneration = 0;
  VrWorldPose? _optionsPose;
  VrWorldActionPanel3D? _npcPanel;
  bool _npcOpen = false;
  int _npcGeneration = 0;
  int _npcSession = 0;
  VrWorldPose? _npcPose;
  VrHomeNpcDescriptor? _activeNpc;
  VrHomeNpcDescriptor? _nativeTalkingNpc;
  final _npcMicrophone = ValueNotifier(VrHomeNpcMicrophoneState.idle);
  String? _focusedNpcId;
  int _npcPromptCycleIndex = 0;
  final ValueNotifier<String?> _contextualActionPrompt = ValueNotifier<String?>(
    null,
  );
  final ValueNotifier<HomeRoomPortalImmersionSnapshot?> _portalImmersion =
      ValueNotifier<HomeRoomPortalImmersionSnapshot?>(null);
  String? _autoPortalCooldownRoomId;
  String? _lastImmersionSoundRoomId;
  double _portalCoreDwellSeconds = 0.0;
  Listenable? _npcChanges;
  Timer? _npcRefreshTimer;
  bool _npcPanelBuilding = false;
  bool _npcRebuildQueued = false;
  (String, bool, bool, bool, String, String)? _npcPanelSnapshot;
  String? _npcError;
  Listenable? _assistantChanges;
  ValueListenable<VrAvatarAppearance?>? _avatarAppearance;

  List<VrHomeEcosystemRoom> get _expandedEcosystemRooms =>
      VrHomeEcosystemRoom.expandWithWorldCatalog(
        _bindings.ecosystemRooms,
        _bindings.catalog.entries,
      );

  void _bindAvatarAppearance() {
    _avatarAppearance?.removeListener(_avatarAppearanceChanged);
    _avatarAppearance = _bindings.avatarAppearance;
    _avatarAppearance?.addListener(_avatarAppearanceChanged);
    _avatarAppearanceChanged();
  }

  void _avatarAppearanceChanged() {
    _worldBuilder.setAvatarAppearance(_avatarAppearance?.value);
  }

  @override
  void didHaveMemoryPressure() => HomeShowcase.clearAssetCache();
  Timer? _assistantRefreshTimer;
  bool _assistantPanelBuilding = false;
  bool _assistantRebuildQueued = false;
  bool get _assistantCapturing => _ui.assistantCapturing.peek;
  set _assistantCapturing(bool value) =>
      _ui.setRx(_ui.assistantCapturing, value);
  (String, bool, bool, bool)? _assistantPanelSnapshot;
  bool _assistantShowPrompts = false;
  String? _assistantError;
  Map<String, String>? _assistantTarget;
  bool get _hasAssistant =>
      _bindings.prompts.isNotEmpty || _bindings.onAssistantAction != null;
  String get _currentZoneName => _ui.currentZoneName.peek;
  set _currentZoneName(String value) => _ui.setRx(_ui.currentZoneName, value);
  double _time = 0.0;
  double _lastPosePublishTime = -99.0;
  double _lastPosePublishX = double.nan;
  double _lastPosePublishZ = double.nan;
  double _lastPosePublishYaw = double.nan;
  String? _lastPosePublishZone;
  String? _lastPosePublishRoomId;
  String get _statusMessage => _ui.statusMessage.peek;
  set _statusMessage(String value) => _ui.setRx(_ui.statusMessage, value);
  // Open in touch-only preparation; hiding controls enters headset interaction.
  bool get _hudHidden => _ui.hudHidden.peek;
  set _hudHidden(bool value) => _ui.setRx(_ui.hudHidden, value);

  bool get _hasWorldModal =>
      _itzliOpen || _roomController.isOpen || _optionsOpen || _npcOpen;
  bool get _worldModalReady =>
      _itzliPanel != null ||
      _roomPanel != null ||
      _optionsPanel != null ||
      _npcPanel != null;

  ({String a, String b, String x, String y, String l, String r})?
  _lastControllerCaptions;
  String? _hoveredAction;
  String? _controllerRoomId;
  bool _insideActionRoom = false;
  @override
  void initState() {
    super.initState();
    VrDependencyBinder.ensureNavigationRegistered();
    VrHomeTranslationConstants.registerTranslations();
    VrTranslationRegistry.ensureBaseLoaded();
    _ui = Sint.put(
      VirtualHomeSceneController(
        initialLook: VirtualHomeWorldBuilder.defaultLookForTheme(widget.theme),
        initialLookName: VirtualHomeWorldBuilder.defaultLookNameForTheme(
          widget.theme,
        ),
        initialQuality: _bindings.initialQuality,
        initialHudHidden: widget.startInHeadsetMode,
        initialFlatConsole: vrHandheldConsoleMode.value,
      ),
      tag: _controllerTag,
    );
    _libraryHiddenByUser = _bindings.startWithLibraryHidden;
    _worldBuilder = VirtualHomeWorldBuilder(
      exhibits: _bindings.exhibits,
      wallMurals: _bindings.wallMuralsListenable?.value ?? _bindings.wallMurals,
      ecosystemRooms: _expandedEcosystemRooms,
      worldObjects: _bindings.worldObjects,
      plazaTopology: _bindings.plazaTopology,
      customEcosystemLayout: _bindings.customEcosystemLayout,
      includeLobbyBackdrop: _bindings.includeLobbyBackdrop,
      plazaBannerText: _bindings.plazaBannerText,
      lighting: widget.lighting,
      theme: widget.theme,
      visualStyle: widget.visualStyle,
    );
    _attachWallMuralsListenable(_bindings.wallMuralsListenable);
    _walkSpace = _worldBuilder.createWalkSpace();
    _scene = Scene();
    _createRoomController();
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    final initialEye =
        _bindings.initialEyePosition?.clone() ?? vm.Vector3(0, 1.60, 0);
    _rig = StereoHeadRig(eyeCenter: initialEye);
    _locomotion.snapBaseEyeY(initialEye.y);
    _arbiter = VrInputArbiter();

    // 0. Attach Reference Gamepad Driver & Physical Hardware Adapter
    _gamepadDriver = VrGamepadDriver();
    _arbiter.attachDriver(_gamepadDriver);
    _setGamepadAttached(true);

    _arbiter.addListener((event) {
      if (!_foreground ||
          _homeProducersSuspended ||
          _isDemoActive ||
          !(ModalRoute.of(context)?.isCurrent ?? true)) {
        return;
      }
      if (event.source == VrInputSource.gamepad) {
        if (event.handled) return;
        if (event.type == VrInputType.select ||
            (event.type == VrInputType.trigger &&
                (event.data?[VrGamepadDriver.buttonKey] == VrGamepadButton.r2 ||
                    event.data?[VrGamepadDriver.buttonKey] == 'r2'))) {
          _gamepadTriggerVisualHeld = event.active;
        }
        final wasPointing = _gamepadMotion.pointerActive;
        final action = _homeGamepad.handle(event);
        if (wasPointing != _gamepadMotion.pointerActive && mounted) {
          // Rebuild only on acquisition/release. StereoSceneView tracks motion.
          _ui.syncPointerInput(
            isPointerActive: _gamepadMotion.pointerActive,
            isGazeSuppressed: _arbiter.isGazeSuppressed,
          );
        }
        if (_libraryDrag.active) {
          if (!_libraryDrag.byPhone &&
              (action == VrHomeGamepadAction.primary ||
                  action == VrHomeGamepadAction.back)) {
            _placeLibrary();
          }
          return;
        }
        switch (action) {
          case VrHomeGamepadAction.back:
            _handleBackAction();
          case VrHomeGamepadAction.primary:
            final ray = _lastGamepadLaserRay ?? _homeGamepad.pointerRay(_rig);
            if (ray != null) {
              _selectPointedRay(ray, gamepad: true);
            } else if (_hasWorldModal) {
              _activateWorldModalFocused();
            } else {
              _handleRemoteTrigger(controller: VrInputSource.gamepad);
            }
          case VrHomeGamepadAction.previousCategory:
            if (!_hasWorldModal) _cycleLibraryCategory(-1);
          case VrHomeGamepadAction.nextCategory:
            if (!_hasWorldModal) _cycleLibraryCategory(1);
          case VrHomeGamepadAction.toggleMainMenu:
            _summonOrToggleMainMenu(toggleIfAlreadyHere: true);
          case VrHomeGamepadAction.scrollUp:
            if (!_hasWorldModal) {
              unawaited(_library?.moveFocus(VrLibraryDirection.up));
            }
          case VrHomeGamepadAction.scrollDown:
            if (!_hasWorldModal) {
              unawaited(_library?.moveFocus(VrLibraryDirection.down));
            }
          case VrHomeGamepadAction.togglePassthrough:
            _bindings.onTogglePassthrough?.call();
          case VrHomeGamepadAction.none:
            break;
        }
        if (event.type == VrInputType.navigate) {
          final x = (event.data?['x'] as num?)?.toDouble() ?? 0.0;
          final y = (event.data?['y'] as num?)?.toDouble() ?? 0.0;
          if (_hasWorldModal && event.data?['stick'] != VrGamepadStick.right) {
            _handleWorldModalNavigation(x, y);
          }
        }
      } else if (event.source == VrInputSource.cameraHand &&
          event.type == VrInputType.navigate &&
          (event.data?['swimLocomotion'] == true ||
              event.data?['mudraLocomotion'] == true)) {
        _swimMoveX = ((event.data?['x'] as num?)?.toDouble() ?? 0.0).clamp(
          -1.15,
          1.15,
        );
        _swimMoveY = ((event.data?['y'] as num?)?.toDouble() ?? 0.0).clamp(
          -1.15,
          1.25,
        );
      } else if (event.source == VrInputSource.cameraHand &&
          event.type == VrInputType.navigate &&
          event.data?['mudraLook'] == true) {
        _mudraLookX = ((event.data?['x'] as num?)?.toDouble() ?? 0.0).clamp(
          -1.0,
          1.0,
        );
        _mudraLookY = ((event.data?['y'] as num?)?.toDouble() ?? 0.0).clamp(
          -1.0,
          1.0,
        );
      } else if (event.source == VrInputSource.cameraHand &&
          event.data?['anjaliGreet'] == true) {
        event.consume();
        _worldBuilder.reactCrowdToEvent(
          vm.Vector3(_rig.eyeCenter.x, 1.5, _rig.eyeCenter.z),
          reactionComment: '🙏 ¡Namaste! Paz y luz en la Gran Plaza.',
        );
        if (mounted) {
          _batchUi(
            () => _statusMessage =
                '🙏 Anjali · Namaste enviado — los visitantes de la plaza responden tu saludo',
          );
        }
      } else if (event.source == VrInputSource.cameraHand &&
          event.type == VrInputType.recenter) {
        event.consume();
        _recenterView();
      } else if (event.source == VrInputSource.cameraHand &&
          event.type == VrInputType.buttonB &&
          event.data?['mudraJump'] == true) {
        event.consume();
        if (_locomotion.triggerHop()) {
          HapticFeedback.lightImpact();
          _bindings.onSound?.call(VrHomeSound.hover);
        }
      } else if (event.type == VrInputType.select &&
          !event.handled &&
          (event.source == VrInputSource.externalPeripheral ||
              event.source == VrInputSource.cameraHand)) {
        // Direct hand Pinch Tap activates the hovered/focused tile on the
        // Giant 3D Screen Menu (categories, experience cards, dock, or modals).
        event.consume();
        if (_hasWorldModal) {
          _activateWorldModalFocused();
        } else {
          final hovered = _hoveredNode;
          if (hovered != null && _library?.owns(hovered) == true) {
            _onSelect(hovered);
          } else {
            _handleRemoteTrigger();
          }
        }
      }
    });

    // 1. Build the 3D Virtual Home World
    final enableShadows =
        _qualityPreset.tier == VrQualityTier.high ||
        _qualityPreset.tier == VrQualityTier.ultra;
    _worldBuilder.build(
      _scene,
      enableShadows: enableShadows,
      shadowMapResolution: _qualityPreset.shadowMapResolution,
      bakedArchitecture: _qualityPreset.tier == VrQualityTier.low,
    );
    _syncHomeLighting();
    _bindAvatarAppearance();
    _buildLibrary();
    _bindings.onRegisterSpatialMenuToggle?.call(
      () => _summonOrToggleMainMenu(toggleIfAlreadyHere: true),
    );

    // 2. Initialize 3D Laser Pointer for 2nd Phone Remote Controller
    _laserPointer = LaserPointerNode();
    _laserPointer.controllerMeshNode.visible = true;
    _scene.add(_laserPointer.rootNode);

    // 4. Initialize Hardware Services
    _pendingInitialPairing = widget.openPairingOnStart;
    _bindHost(openPairing: widget.openPairingOnStart, initial: true);
    vrHandheldConsoleMode.addListener(_onHandheldModeChanged);

    // The shared VrViewerProfileScope is the single optical profile owner.
  }

  bool _pendingInitialPairing = false;
  bool get _isReturningFromPairing => _ui.isReturningFromPairing.peek;
  set _isReturningFromPairing(bool value) =>
      _ui.setRx(_ui.isReturningFromPairing, value);
  int _postPairingFrames = 0;
  Timer? _pairingSplashTimer;

  void _onHandheldModeChanged() {
    if (!mounted) return;
    _batchUi(() {
      _ui.flatConsole.value = vrHandheldConsoleMode.value;
      if (vrHandheldConsoleMode.value) {
        _hudHidden = true;
      }
    });
  }

  @override
  void didUpdateWidget(covariant VirtualHomeScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.lighting != oldWidget.lighting) _syncHomeLighting();
    if (!oldWidget.openPairingOnStart && widget.openPairingOnStart) {
      _pendingInitialPairing = true;
    }
    final bindingsChanged = !identical(oldWidget.bindings, widget.bindings);
    final themeChanged = !identical(oldWidget.theme, widget.theme);
    final coreHostChanged =
        bindingsChanged &&
        (!identical(
              oldWidget.bindings.remoteController,
              widget.bindings.remoteController,
            ) ||
            !identical(
              oldWidget.bindings.assistantChanges,
              widget.bindings.assistantChanges,
            ) ||
            !identical(
              oldWidget.bindings.npcChanges,
              widget.bindings.npcChanges,
            ) ||
            !identical(
              oldWidget.bindings.roomChanges,
              widget.bindings.roomChanges,
            ) ||
            !identical(oldWidget.bindings.exhibits, widget.bindings.exhibits) ||
            !identical(
              oldWidget.bindings.customEcosystemLayout,
              widget.bindings.customEcosystemLayout,
            ) ||
            oldWidget.bindings.plazaTopology != widget.bindings.plazaTopology ||
            oldWidget.bindings.plazaBannerText !=
                widget.bindings.plazaBannerText ||
            oldWidget.bindings.ecosystemRooms.length !=
                widget.bindings.ecosystemRooms.length ||
            oldWidget.bindings.catalog.entries.length !=
                widget.bindings.catalog.entries.length ||
            oldWidget.bindings.worldObjects?.length !=
                widget.bindings.worldObjects?.length);

    if (!identical(
      oldWidget.bindings.wallMuralsListenable,
      widget.bindings.wallMuralsListenable,
    )) {
      _attachWallMuralsListenable(widget.bindings.wallMuralsListenable);
      if (_bindings.wallMuralsListenable != null) {
        _worldBuilder.updateWallMurals(_bindings.wallMuralsListenable!.value);
      }
    }
    if (coreHostChanged) {
      _assistantChanges?.removeListener(_assistantStateChanged);
      _assistantChanges = null;
      _npcChanges?.removeListener(_npcStateChanged);
      _npcChanges = null;
      _dismissItzliPanel(
        announce: false,
        haptic: false,
        cancelAssistant: false,
        rebuild: false,
      );
      _dismissNpcPanel(
        announce: false,
        haptic: false,
        cancelNpc: false,
        rebuild: false,
      );
      _dismissOptionsPanel(announce: false, haptic: false, rebuild: false);
      final hadRoom = _roomController.isOpen;
      _closeRoomPanel(rebuild: false, notifyHost: false);
      _roomController.dispose();
      if (hadRoom) oldWidget.bindings.onRoomClosed?.call();
      _createRoomController();
      if (_gamepadAttached) {
        oldWidget.bindings.onGamepadConnectionChanged?.call(
          _gamepadDriver,
          false,
        );
        _gamepadAttached = false;
      }
      for (final subscription in _subscriptions) {
        unawaited(subscription.cancel());
      }
      _subscriptions.clear();
      _worldBuilder.dispose();
      _worldBuilder = VirtualHomeWorldBuilder(
        exhibits: _bindings.exhibits,
        wallMurals:
            _bindings.wallMuralsListenable?.value ?? _bindings.wallMurals,
        ecosystemRooms: _expandedEcosystemRooms,
        worldObjects: _bindings.worldObjects,
        plazaTopology: _bindings.plazaTopology,
        customEcosystemLayout: _bindings.customEcosystemLayout,
        includeLobbyBackdrop: _bindings.includeLobbyBackdrop,
        plazaBannerText: _bindings.plazaBannerText,
        lighting: widget.lighting,
        theme: widget.theme,
        visualStyle: widget.visualStyle,
      );
      _attachWallMuralsListenable(_bindings.wallMuralsListenable);
      _walkSpace = _worldBuilder.createWalkSpace();
      _seatedSeat = null;
      _focusedSeat = null;
      final customChanged = !identical(
        oldWidget.bindings.customEcosystemLayout,
        widget.bindings.customEcosystemLayout,
      );
      if (customChanged && _bindings.initialEyePosition != null) {
        _rig.eyeCenter = _bindings.initialEyePosition!.clone();
        _locomotion.cancelJump();
        _locomotion.snapBaseEyeY(_rig.eyeCenter.y);
      } else if (!_walkSpace.canStand(_rig.eyeCenter.x, _rig.eyeCenter.z)) {
        _rig.eyeCenter =
            _bindings.initialEyePosition?.clone() ?? vm.Vector3(0, 1.6, 0);
        _locomotion.cancelJump();
        _locomotion.snapBaseEyeY(_rig.eyeCenter.y);
      }
      _bindHost(openPairing: _pendingInitialPairing);
      if (!_isDemoActive) _resumeHomeProducers();
    }
    if (!coreHostChanged && widget.visualStyle != oldWidget.visualStyle) {
      _worldBuilder.setVisualStyle(widget.visualStyle);
    }
    if (coreHostChanged || themeChanged) {
      _assistantPanelSnapshot = null;
      _assistantStateChanged();
      _worldBuilder.theme = widget.theme;
      _worldBuilder.build(
        _scene,
        enableShadows:
            _qualityPreset.tier == VrQualityTier.high ||
            _qualityPreset.tier == VrQualityTier.ultra,
        shadowMapResolution: _qualityPreset.shadowMapResolution,
        bakedArchitecture: _qualityPreset.tier == VrQualityTier.low,
      );
      _bindAvatarAppearance();
      _hoveredWaypoint = null;
      _hoveredPedestal = null;
      // Keep the same rig, view pose, page and manually placed library transform.
      // An old in-flight rasterization is invalidated before the replacement.
      _buildLibrary();
      if (_roomController.isOpen) _roomStateChanged();
    } else if (bindingsChanged) {
      _buildLibrary();
      if (_roomController.isOpen) _roomStateChanged();
    }
  }

  Future<void> _buildLibrary() async {
    final generation = ++_libraryGeneration;
    final previous = _library;
    final previousState = previous?.state;
    final catalog = _bindings.catalog;
    final theme = widget.theme;
    try {
      await Scene.initializeStaticResources();
      if (!Scene.isReadyToRender) throw StateError('GPU resources unavailable');
      if (!mounted || generation != _libraryGeneration) return;
      final panel = await VrDemoLibraryPanel.create(
        catalog: catalog,
        theme: theme,
        initialState: previousState == null
            ? null
            : VrDemoLibraryState(
                catalog: catalog,
                category: previousState.category,
                query: previousState.query,
                pageIndex: previousState.pageIndex,
                focusedId: previousState.focusedId,
              ),
        dockActions: [
          ('library', 'Biblioteca'),
          if (_worldBuilder.ecosystemLayout.portals.isNotEmpty)
            ('rooms', 'Salas'),
          ..._bindings.extraDockActions,
          (
            VrHomeConstants.optionsActionId,
            VrHomeTranslationConstants.optionsDockLabel,
          ),
          if (_bindings.onPair != null) ('pair', 'Mando QR'),
          if (_bindings.onOpenCastSettings != null) ('cast', 'Compartir vista'),
          if (_bindings.calibrationExperienceId != null)
            ('calibrate', 'Lentes'),
          ('place', 'Colocar'),
          if (_hasAssistant) ('itzli', 'Asistente'),
        ],
        onOpen: (entry) => _openDemo(
          _bindings.preview(
            demoId: entry.id,
            title: entry.title,
            subtitle: entry.subtitle,
            color: Color(entry.accent),
          ),
        ),
        onAction: _libraryAction,
      );
      if (!mounted || generation != _libraryGeneration) {
        panel.dispose();
        return;
      }
      if (previous != null) {
        _libraryDrag.release(reset: true);
        panel.root.localTransform = previous.root.localTransform.clone();
        panel.root.visible = previous.root.visible;
        _scene.remove(previous.root);
        previous.dispose();
      } else if (_bindings.initialLibraryPose case final pose?) {
        panel.place(pose);
      }
      panel.root.visible = !_hasWorldModal && !_libraryHiddenByUser;
      _library = panel;
      _scene.add(panel.root);
      _batchUi(
        () => _statusMessage =
            'Explora las salas · Izquierdo: caminar · Derecho: mirar · A: elegir',
      );
    } catch (error) {
      if (mounted && generation == _libraryGeneration) {
        _batchUi(() {
          _hudHidden = false;
          _statusMessage = 'Biblioteca no disponible · $error';
        });
      }
    }
  }

  void _libraryAction(String action) {
    switch (action) {
      case 'rooms':
        if (_hasWorldModal || _worldBuilder.ecosystemLayout.portals.isEmpty) {
          return;
        }
        _locomotion.suspendSmoothLocomotion();
        final destination = _bindings.customEcosystemLayout != null
            ? (_bindings.initialEyePosition?.clone() ?? vm.Vector3(0, 1.6, 0))
            : _bindings.plazaTopology == HomePlazaTopology.distributedCruciform
            ? vm.Vector3(0, 1.6, HomeEcosystemLayout.cruciformCenterZ)
            : vm.Vector3(
                0,
                1.6,
                _worldBuilder.ecosystemLayout.portals.first.z + 2,
              );
        _locomotion.startJump(
          from: _rig.eyeCenter,
          to: destination,
          targetName:
              _bindings.plazaTopology == HomePlazaTopology.distributedCruciform
              ? 'Gran Crucero Central (4 Alas)'
              : 'Plaza de experiencias',
        );
        _batchUi(() {
          _hudHidden = true;
          _statusMessage = 'Entrando al centro distribuido de la plaza';
        });
      case VrHomeConstants.optionsActionId:
        _showOptionsPanel();
      case 'pair':
        _showPairing();
      case 'cast':
        _locomotion.suspendSmoothLocomotion();
        _bindings.onOpenCastSettings?.call(context);
      case 'calibrate':
        final id = _bindings.calibrationExperienceId;
        final entry = id == null ? null : _bindings.catalog.resolveRoute(id);
        if (entry != null) _openDemoById(entry.id, entry.title);
      case 'itzli':
        _showItzliPanel();
      case 'place':
        final placement = _walkSpace.placePanel(
          eye: _rig.eyeCenter,
          forward: _rig.forward,
          distance: HomeSpatialMetrics.libraryDistance,
          width: 4.2,
        );
        if (placement == null) {
          _batchUi(
            () => _statusMessage =
                'No cabe la biblioteca aquí · Busca un espacio más amplio',
          );
          return;
        }
        var safeDist = placement.distance;
        final archHit = _scene.raycast(
          vm.Ray.originDirection(_rig.eyeCenter, placement.forward),
          maxDistance: safeDist + 0.45,
          where: _worldBuilder.blocksPointer,
        );
        if (archHit != null) {
          if (archHit.distance < 1.55) {
            _batchUi(
              () => _statusMessage =
                  'Estructura cercana · Usa el Menú Sutil Flotante (L) o aléjate',
            );
            return;
          }
          safeDist = math.min(safeDist, archHit.distance - 0.38);
        }
        _libraryHiddenByUser = false;
        _library?.place(
          VrWorldPose.fromViewer(
            eye: _rig.eyeCenter,
            forward: placement.forward,
            distance: safeDist,
          ),
        );
        _batchUi(
          () => _statusMessage =
              'Biblioteca colocada aquí · No seguirá tu cabeza',
        );
      default:
        _bindings.onCustomDockAction?.call(context, action);
    }
  }

  bool _isLibraryInFrontOfViewer() {
    final library = _library;
    if (library == null) return false;
    return isHomeLibraryInFrontOfViewer(
      eyePosition: _rig.eyeCenter,
      viewerForward: _rig.forward,
      libraryPosition: library.worldPosition,
      libraryVisible: library.root.visible,
      libraryHiddenByUser: _libraryHiddenByUser,
    );
  }

  void _summonOrToggleMainMenu({bool toggleIfAlreadyHere = true}) {
    if (!mounted || _isEnteringDemo || _isDemoActive) return;
    final hostMainMenu = _bindings.onToggleHostMainMenu;
    if (hostMainMenu != null) {
      if (_hasWorldModal) {
        _dismissWorldModal();
      }
      _libraryHiddenByUser = true;
      _library?.root.visible = false;
      hostMainMenu();
      return;
    }
    if (!_hasWorldModal && toggleIfAlreadyHere && _isLibraryInFrontOfViewer()) {
      _libraryHiddenByUser = true;
      _library?.root.visible = false;
      HapticFeedback.selectionClick();
      _batchUi(() {
        _statusMessage = VrHomeTranslationConstants.mainMenuHiddenStatus;
      });
      return;
    }
    if (_hasWorldModal) {
      _dismissWorldModal();
    }
    final placement = _walkSpace.placePanel(
      eye: _rig.eyeCenter,
      forward: _rig.forward,
      distance: HomeSpatialMetrics.libraryDistance,
      width: 4.2,
    );
    final pose = placement != null
        ? VrWorldPose.fromViewer(
            eye: _rig.eyeCenter,
            forward: placement.forward,
            distance: placement.distance,
          )
        : VrWorldPose.fromViewer(
            eye: _rig.eyeCenter,
            forward: _rig.forward,
            distance: VrHomeConstants.mainMenuFallbackDistanceMeters,
          );
    _libraryHiddenByUser = false;
    _library?.place(pose);
    _library?.root.visible = !_hasWorldModal;
    _locomotion.suspendSmoothLocomotion();
    HapticFeedback.selectionClick();
    _batchUi(() {
      _hudHidden = true;
      _statusMessage = VrHomeTranslationConstants.mainMenuSummonedStatus;
    });
  }

  void _cycleLibraryCategory(int direction) {
    final library = _library;
    if (library == null || library.busy) return;
    if (!_isLibraryInFrontOfViewer()) {
      _summonOrToggleMainMenu(toggleIfAlreadyHere: false);
    }
    final categories = VrDemoLibraryCategory.values;
    library.setCategory(
      categories[(library.state.category.index + direction) %
          categories.length],
    );
  }

  void _selectScreenPoint(Offset point) {
    if (_isDemoActive || !_hudHidden) return;
    final size = MediaQuery.sizeOf(context);
    final vm.Ray ray;
    if (vrHandheldConsoleMode.value) {
      ray = _rig.centerCamera().screenPointToRay(
        point.toVector2(),
        size.toSize2D(),
      );
    } else {
      final half = size.width / 2;
      final right = point.dx >= half;
      final camera = _rig.eyeCamera(right ? StereoEye.right : StereoEye.left);
      ray = camera.screenPointToRay(
        vm.Vector2(point.dx - (right ? half : 0), point.dy),
        Size2D(half, size.height),
      );
    }
    _selectPointedRay(ray, gamepad: false);
  }

  void _selectPointedRay(vm.Ray ray, {required bool gamepad}) {
    if (gamepad && (_panelInput.visible || !_hudHidden)) return;
    final hit = _scene.raycast(
      ray,
      where: _hasWorldModal
          ? _worldModalOwnsInteractiveNode
          : _homeRaycastCandidate,
    );
    final hitInteractive =
        hit != null && !_worldBuilder.blocksPointer(hit.node);
    final tappedNpc = (!_hasWorldModal && _bindings.onNpcAction != null)
        ? (_worldBuilder.pickVisitorPart(ray: ray)?.visitor ??
              (!hitInteractive
                  ? _worldBuilder.findFocusedVisitor(
                      ray.origin,
                      ray.direction,
                      maxDistance: 4.0,
                      minForwardDot: 0.985,
                    )
                  : null))
        : null;
    final tappedNpcDist = tappedNpc == null
        ? double.infinity
        : math.sqrt(
            math.pow(tappedNpc.x - ray.origin.x, 2) +
                math.pow(tappedNpc.z - ray.origin.z, 2),
          );
    if (tappedNpc != null &&
        (hit == null || tappedNpcDist <= hit.distance + 0.35)) {
      if (!gamepad) _markHomeTouch();
      _engageNativeNpcBubble(tappedNpc);
      return;
    }
    if (!_hasWorldModal && _seatedSeat == null) {
      HomeInteractiveSeat? tappedSeat;
      var tappedSeatDist = double.infinity;
      for (final seat in _worldBuilder.ecosystemLayout.seats) {
        final d = seat.rayIntersects(ray.origin, ray.direction, maxDistance: 5.0);
        if (d != null && d < tappedSeatDist) {
          tappedSeatDist = d;
          tappedSeat = seat;
        }
      }
      if (tappedSeat != null &&
          (hit == null ||
              _worldBuilder.blocksPointer(hit.node) ||
              tappedSeatDist <= hit.distance + 0.35)) {
        if (!gamepad) _markHomeTouch();
        _sitOnSeat(tappedSeat);
        return;
      }
    }
    // The physical button edge has already been consumed. Resolve a direct
    // hit before proximity hints and never fall back to a different gaze target.
    if (gamepad) {
      if (!hitInteractive) return;
      if (_hasWorldModal) {
        _handleWorldModalSelect(hit.node);
      } else if (!_grabLibrary(hit.node, VrInputSource.gamepad)) {
        _onSelect(hit.node);
      }
      return;
    }
    if (hitInteractive) {
      _markHomeTouch();
      if (_hasWorldModal) {
        _handleWorldModalSelect(hit.node);
      } else {
        _onSelect(hit.node);
      }
    } else if (!vrHandheldConsoleMode.value &&
        shouldRevealHomePreparationOnMiss(
          controlsHidden: _hudHidden,
          hasWorldModal: _hasWorldModal,
        )) {
      _batchUi(() => _hudHidden = false);
    }
  }

  void _markHomeTouch() {
    final event = _arbiter.acquire(
      type: VrInputType.select,
      source: VrInputSource.touch,
    );
    // The screen ray already owns the action. Do not also select head gaze.
    event.consume();
    _arbiter.submit(event);
    _arbiter.release(event);
  }

  _HomeBackAction _backAction({required bool libraryInFront}) {
    if (_nativeTalkingNpc != null && _bindings.npcSpeakingTts?.call() == true) {
      return _HomeBackAction.silence;
    }
    if (_locomotion.isJumping) return _HomeBackAction.cancelTravel;
    if (_hasWorldModal) return _HomeBackAction.close;
    if (libraryInFront) return _HomeBackAction.hide;
    if (_seatedSeat != null) return _HomeBackAction.stand;
    return _HomeBackAction.jump;
  }

  void _handleBackAction() {
    _demoAfterJump = null;
    _modalLaserTriggerQueued = false;
    _modalLaserTarget = null;
    switch (_backAction(libraryInFront: _isLibraryInFrontOfViewer())) {
      case _HomeBackAction.silence:
        final npc = _nativeTalkingNpc!;
        unawaited(
          _bindings.onNpcAction?.call(
            'cancel',
            npc,
            _npcSpatialContext('cancel', npc),
          ),
        );
        HapticFeedback.selectionClick();
      case _HomeBackAction.cancelTravel:
        _cancelJumpSafely();
        HapticFeedback.selectionClick();
        _batchUi(
          () => _statusMessage =
              'Recorrido detenido · Suelta el stick para volver a caminar',
        );
      case _HomeBackAction.close:
        _dismissWorldModal();
      case _HomeBackAction.hide:
        _libraryHiddenByUser = true;
        _library?.root.visible = false;
        HapticFeedback.selectionClick();
        _batchUi(
          () =>
              _statusMessage = VrHomeTranslationConstants.mainMenuHiddenStatus,
        );
      case _HomeBackAction.stand:
        _standUpFromSeat();
      case _HomeBackAction.jump:
        if (_locomotion.triggerHop()) {
          HapticFeedback.lightImpact();
          _bindings.onSound?.call(VrHomeSound.hover);
        }
    }
  }

  ({HomeInteractiveSeat seat, double distance})? _findFocusedSeatWithDistance() {
    final seats = _worldBuilder.ecosystemLayout.seats;
    if (seats.isEmpty || _seatedSeat != null) return null;
    HomeInteractiveSeat? best;
    var bestDist = double.infinity;
    for (final seat in seats) {
      final d = seat.focusDistanceFrom(_rig.eyeCenter, _rig.forward);
      if (d == null) continue;
      if (d < bestDist) {
        bestDist = d;
        best = seat;
      }
    }
    return best == null ? null : (seat: best, distance: bestDist);
  }

  void _sitOnSeat(HomeInteractiveSeat seat) {
    _locomotion.cancelJump();
    _seatedSeat = seat;
    _focusedSeat = null;
    final seatEye = vm.Vector3(seat.x, _rig.eyeCenter.y, seat.z);
    _rig.eyeCenter = seatEye;
    VirtualHomeLocomotionController.faceHorizontalPoint(
      _rig,
      seatEye,
      seat.lookAtX,
      seat.lookAtZ,
    );
    HapticFeedback.mediumImpact();
    _bindings.onSound?.call(VrHomeSound.click);
    _batchUi(() {
      _statusMessage =
          'Sentado en ${seat.label} · Mira alrededor o pulsa B para levantarte';
    });
  }

  void _standUpFromSeat({bool announce = true}) {
    final seat = _seatedSeat;
    if (seat == null) return;
    _seatedSeat = null;
    final targetX = _walkSpace.canStand(seat.standUpX, seat.standUpZ)
        ? seat.standUpX
        : (_lastSafePosition?.x ?? 0.0);
    final targetZ = _walkSpace.canStand(seat.standUpX, seat.standUpZ)
        ? seat.standUpZ
        : (_lastSafePosition?.z ?? 0.0);
    _rig.eyeCenter = vm.Vector3(targetX, _rig.eyeCenter.y, targetZ);
    _rememberWalkablePosition();
    HapticFeedback.selectionClick();
    if (announce && mounted) {
      _batchUi(() {
        _statusMessage = 'De pie · Explora el Pabellón';
      });
    }
  }

  void _rememberWalkablePosition() {
    if (!_walkSpace.canStand(_rig.eyeCenter.x, _rig.eyeCenter.z)) return;
    (_lastSafePosition ??= vm.Vector3.zero()).setValues(
      _rig.eyeCenter.x,
      _walkSpace.eyeHeightAt(_rig.eyeCenter.x, _rig.eyeCenter.z),
      _rig.eyeCenter.z,
    );
  }

  void _cancelJumpSafely() {
    final jump = _locomotion.currentJump;
    if (jump != null) {
      final landing = _walkSpace.settleCancelledJump(
        current: _rig.eyeCenter,
        jumpStart: jump.from,
        lastSafe: _lastSafePosition,
      );
      if (landing != null) {
        _rig.eyeCenter = landing;
        _locomotion.snapBaseEyeY(landing.y);
      }
    }
    _locomotion.cancelJump();
    _rememberWalkablePosition();
  }

  void _setGamepadAttached(bool attached) {
    if (_gamepadAttached == attached) return;
    _gamepadAttached = attached;
    _bindings.onGamepadConnectionChanged?.call(_gamepadDriver, attached);
  }

  ({String caption, String? command}) _npcVoiceAction(String npcId) {
    final currentSpeaker = _nativeTalkingNpc?.id == npcId;
    if (currentSpeaker) {
      switch (_bindings.npcMicrophoneState) {
        case VrHomeNpcMicrophoneState.listening:
          return (caption: 'Terminar', command: 'listen');
        case VrHomeNpcMicrophoneState.opening:
          return (caption: 'Espera', command: null);
        case VrHomeNpcMicrophoneState.idle:
          break;
      }
    }
    if (currentSpeaker && _bindings.npcSpeakingTts?.call() == true) {
      return (caption: 'Callar', command: 'tts');
    }
    if (_bindings.npcListening == null) {
      return (caption: 'Escuchar', command: 'tts');
    }
    if (_bindings.npcBusy?.call() == true) {
      return (caption: 'Espera', command: null);
    }
    return (caption: 'Hablar', command: 'listen');
  }

  String? _activeNpcLiveText(String? npcId) => npcId == null
      ? null
      : (_bindings.npcLatestBark?.call(npcId) ?? _bindings.npcText?.call());

  void _syncControllerActions({bool initial = false, bool onFrame = false}) {
    if (!mounted || _isDemoActive) return;
    final library = !_libraryHiddenByUser && _isLibraryInFrontOfViewer();
    final modal = _hasWorldModal;
    final npcId = modal ? null : _focusedNpcId;
    final voiceNpcId = modal ? null : _npcWithMicrophone?.id ?? npcId;
    final target = modal ? null : _focusedTarget;
    final a = switch ((modal, target)) {
      (true, _) => _worldModalFocusedLabel ?? 'Aceptar',
      _ when _libraryDrag.active => 'Colocar',
      _ when _hoveredAction == 'Mover 3D' => 'Mover 3D',
      (_, final resolved?) => resolved.primaryActionLabel,
      _ when library && _libraryDpadFocusActive => 'Elegir',
      _ when (_remoteLaserMode || _gamepadLaserActive) && _remoteLaserHitsTarget =>
        _hoveredAction ?? 'Elegir',
      _ when npcId != null && VrHomePlazaTutorial.isGuide(npcId) =>
        _nativeTalkingNpc?.id == npcId
            ? VrHomePlazaTutorial.advanceActionLabel(_activeNpcLiveText(npcId))
            : 'Tutorial',
      _ when npcId != null =>
        _nativeTalkingNpc?.id == npcId ? 'Otra idea' : 'Saludar',
      _ when _focusedSeat != null => 'Sentarse',
      _ when _hoveredAction != null => _hoveredAction!,
      _ when library => 'Elegir',
      _ when _hoveredPedestal != null => 'Abrir',
      _ when _hoveredWaypoint != null => 'Ir allí',
      _ when _insideActionRoom => 'Entrar',
      _ when _seatedSeat != null => '—',
      _ => 'Turbo',
    };
    final host = _bindings.hostControllerCaptions?.call();
    final captions = (
      a: host?.a ?? a,
      b: host?.b ?? _backAction(libraryInFront: library).caption,
      x:
          host?.x ??
          (voiceNpcId != null
              ? _npcVoiceAction(voiceNpcId).caption
              : (!modal && library ? 'Categoría' : '—')),
      y: host?.y ?? (npcId != null ? 'Otra idea' : 'Menú'),
      l: host?.l ?? '—',
      r: host?.r ?? '—',
    );
    if (onFrame && captions == _lastControllerCaptions) return;
    if (!initial && !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _lastControllerCaptions = captions;
    _remoteController.requestControllerMode(
      RemoteControllerMode.joystick,
      actions: {
        'A': captions.a,
        'B': captions.b,
        'X': captions.x,
        'Y': captions.y,
        'L': captions.l,
        'R': captions.r,
      },
      horizontalLook: true,
    );
  }

  void _onWorldPanelVisibilityChanged(bool open) {
    if (!mounted) return;
    _panelInput.setVisible(open, _remoteController.latestState);
    if (open) _libraryDrag.release(reset: true);
    _gamepadMotion.reset();
    _locomotion.suspendSmoothLocomotion();
    _seedHeldRemoteButtons();
    _syncRemotePointerFeedback();
  }

  /// Keep the phone mesh, beam and hit feedback under one pointer contract.
  /// Capture hides the entire root; restoring it still respects current pose.
  bool _syncRemotePointerFeedback([RemoteControllerState? state]) {
    final active =
        _isRemoteConnected &&
        !_assistantCapturing &&
        !_panelInput.visible &&
        VrHomeRemotePointer.isPointing(state ?? _remoteController.latestState);
    _laserPointer.rootNode.visible = !_assistantCapturing && !_panelInput.visible;
    _laserPointer.visible = active;
    _laserPointer.setLaserBeamActive(active);
    return active;
  }

  void _bindHost({bool openPairing = false, bool initial = false}) {
    final generation = ++_hostGeneration;
    _assistantChanges = _bindings.assistantChanges;
    _assistantChanges?.addListener(_assistantStateChanged);
    _npcChanges = _bindings.npcChanges;
    _npcChanges?.addListener(_npcStateChanged);
    _syncNpcMicrophone();
    if (!initial) _locomotion.suspendSmoothLocomotion();
    final guidance = _bindings.guidance;
    if (guidance != null) {
      _subscriptions.add(guidance.listen(_onItzliGuidance));
    }
    final peerSnapshots = _bindings.peerSnapshots;
    if (peerSnapshots != null) {
      final seenPeers = <String>{};
      _subscriptions.add(
        peerSnapshots.listen((snap) {
          _worldBuilder.peerStage?.upsertPeer(snap);
          if (seenPeers.add(snap.peerId)) {
            _worldBuilder.reactCrowdToEvent(
              vm.Vector3(snap.x, 1.5, snap.z),
              reactionComment: '¡Bienvenido a la plaza! Qué gusto ver más exploradores aquí.',
            );
          }
        }),
      );
    }
    final peerRemovals = _bindings.peerRemovals;
    if (peerRemovals != null) {
      _subscriptions.add(
        peerRemovals.listen((peerId) {
          _worldBuilder.peerStage?.removePeer(peerId);
        }),
      );
    }
    final teleportRequests = _bindings.teleportRequests;
    if (teleportRequests != null) {
      _subscriptions.add(
        teleportRequests.listen(_onPeerTeleportRequest),
      );
    }
    final avatarBubbles = _bindings.avatarBubbles;
    if (avatarBubbles != null) {
      _subscriptions.add(
        avatarBubbles.listen((bubble) {
          if (!mounted) return;
          final badge = bubble.isThought ? '💭' : '💬';
          if (!bubble.isThought) {
            final focusedNpc = _findNativeFocusedNpc();
            if (focusedNpc != null && _bindings.onNpcAction != null) {
              _triggerNativeNpcBubbleAction(
                focusedNpc,
                'written:${bubble.text}',
              );
            } else {
              // Nearby visitors notice spoken avatar messages!
              _worldBuilder.reactCrowdToEvent(
                vm.Vector3(_rig.eyeCenter.x, 1.5, _rig.eyeCenter.z),
                reactionComment: '«${bubble.text}»',
              );
            }
          }
          _batchUi(() {
            _statusMessage = '$badge ${bubble.authorName}: «${bubble.text}»';
          });
        }),
      );
    }
    final statuses = _bindings.statuses;
    if (statuses != null) {
      _subscriptions.add(
        statuses.listen((status) {
          if (mounted && !_isDemoActive) {
            _batchUi(() => _statusMessage = status);
          }
        }),
      );
    }
    // initState must not look up the inherited ModalRoute. Later host changes
    // and resumes must check route ownership before replacing demo captions.
    _syncControllerActions(initial: initial);
    _isRemoteConnected = _remoteController.isConnected;
    if (_isRemoteConnected) {
      _hudHidden = true;
      _seedHeldRemoteButtons();
      _syncRemotePointerFeedback();
    }
    _arbiter.setDwellSuppressed(VrInputSource.remotePhone, _isRemoteConnected);
    _subscriptions.add(
      _remoteController.onConnectionChanged.listen((connected) {
        if (mounted) {
          _arbiter.setDwellSuppressed(VrInputSource.remotePhone, connected);
          if (!connected) {
            _panelInput.disconnect(_arbiter);
            if (_libraryDrag.byPhone) _libraryDrag.release(reset: true);
          }
          _gamepadMotion.reset();
          _locomotion.suspendSmoothLocomotion();
          _bindings.onSound?.call(
            connected ? VrHomeSound.connected : VrHomeSound.disconnected,
          );
          _batchUi(() {
            _isRemoteConnected = connected;
            if (connected) {
              // Remembered controllers can reconnect without reopening the QR
              // route. Enter headset mode on that authenticated edge as well.
              _hudHidden = true;
              _seedHeldRemoteButtons();
            }
            if (!connected) {
              _remoteLaserMode = false;
              _remoteLaserHitsTarget = false;
              _remotePrimaryDown = false;
              _remoteBackDown = false;
              _remotePointer.reset();
              _remoteXDown = _remoteYDown = false;
              _remoteMenuDown = false;
              _modalLaserTriggerQueued = false;
              _modalLaserTarget = null;
            }
            _syncRemotePointerFeedback();
            _statusMessage = connected
                ? '🎮 2º Smartphone conectado como Mando/Joystick VR!'
                : 'Mando remoto desconectado';
          });
        }
      }),
    );

    _subscriptions.add(
      _remoteController.onState.listen((state) {
        if (!mounted ||
            !_foreground ||
            _homeProducersSuspended ||
            _isDemoActive ||
            !(ModalRoute.of(context)?.isCurrent ?? true)) {
          return;
        }
        if (!_isRemoteConnected && _remoteController.isConnected) {
          _arbiter.setDwellSuppressed(VrInputSource.remotePhone, true);
          _batchUi(() {
            _isRemoteConnected = true;
            _hudHidden = true;
          });
        }
        if (_panelInput.route(_arbiter, state)) {
          _seedHeldRemoteButtons();
          return;
        }
        if (_libraryDrag.active) {
          if (_libraryDrag.byPhone) {
            if (state.isNeutralized) {
              _libraryDrag.release(reset: true);
            } else if ((state.btnA && !_remotePrimaryDown) ||
                ((state.btnB || state.isActionPressed) && !_remoteBackDown)) {
              _placeLibrary();
            }
          }
          _seedHeldRemoteButtons();
          return;
        }
        if (state.isNeutralized) {
          // The watchdog's synthetic release cancels travel and its heading
          // target, but cannot count as the user's fresh neutral gesture.
          _locomotion.suspendSmoothLocomotion();
        }
        final hasLaserAim =
            state.laserX.abs() > 0.04 || state.laserY.abs() > 0.04;
        final laserMode = VrHomeRemotePointer.isPointing(state);
        if (_remoteLaserMode != laserMode) {
          _batchUi(() {
            _remoteLaserMode = laserMode;
            _remoteLaserHitsTarget = false;
            _modalLaserTriggerQueued = false;
            _modalLaserTarget = null;
            _hoveredPedestal = null;
            _hoveredWaypoint = null;
          });
        }
        _syncRemotePointerFeedback(state);
        _laserPointer.setStickDeflection(
          hasLaserAim ? state.laserX : state.stickX,
          hasLaserAim ? state.laserY : state.stickY,
          lookX: state.lookX,
          lookY: state.lookY,
        );

        final isManipulating =
            state.isTriggerPressed ||
            state.btnA ||
            state.btnB ||
            state.btnX ||
            state.btnY ||
            state.btnL ||
            state.btnR ||
            state.btnZL ||
            state.btnZR ||
            state.stickClick ||
            state.btnGrip ||
            state.laserSlideActive ||
            state.dpadX.abs() > 0.25 ||
            state.dpadY.abs() > 0.25 ||
            state.stickX.abs() > 0.015 ||
            state.stickY.abs() > 0.015 ||
            state.turnRate.abs() > 0.015 ||
            state.pitchRate.abs() > VrStickLook.verticalDeadZone ||
            hasLaserAim;

        final event = _arbiter.acquire(
          // Home owns discrete selection below. This only renews dwell suppression.
          type: VrInputType.navigate,
          source: VrInputSource.remotePhone,
          active: isManipulating,
        );
        _arbiter.submit(event);
        _arbiter.release(event);

        final backPressed = state.btnB || state.isActionPressed;
        final primaryPressed =
            state.btnA || (laserMode && state.isTriggerPressed);
        final lrChord =
            (state.btnL && state.btnR) || (state.btnZL && state.btnZR);
        // L is reserved globally for WordSphere and R for Menú General VRlizate.
        // Stick click still toggles the local 3D space menu.
        final menuPressed = state.stickClick;

        if (lrChord) {
          _remoteLrChordLatched = true;
        } else if (!state.btnL && !state.btnR && !state.btnZL && !state.btnZR) {
          _remoteLrChordLatched = false;
        }

        if (!_remoteLrChordLatched && menuPressed && !_remoteMenuDown) {
          _summonOrToggleMainMenu(toggleIfAlreadyHere: true);
        }
        _remoteMenuDown = menuPressed;

        // Y = When focused on an NPC -> chat / request fresh reply directly in
        // their floating semi-transparent speech bubble; otherwise toggle the
        // main 3D space menu.
        if (state.btnY && !_remoteYDown && !lrChord && !state.btnL && !state.btnR) {
          final focusedNpc = _hasWorldModal ? null : _findNativeFocusedNpc();
          if (focusedNpc != null) {
            _cycleNativeNpcReply(focusedNpc);
          } else {
            _summonOrToggleMainMenu(toggleIfAlreadyHere: true);
          }
        }
        // The active microphone keeps X even when the player looks away.
        if (!_hasWorldModal &&
            state.btnX &&
            !_remoteXDown &&
            !lrChord &&
            !state.btnL &&
            !state.btnR) {
          if (_npcWithMicrophone != null) {
            _finishNpcMicrophone();
          } else {
            final focusedNpc = _findNativeFocusedNpc();
            if (focusedNpc != null) {
              final command = _npcVoiceAction(focusedNpc.id).command;
              if (command != null) {
                _triggerNativeNpcBubbleAction(focusedNpc, command);
              }
            } else if (_isLibraryInFrontOfViewer()) {
              _cycleLibraryCategory(-1);
            }
          }
        }
        final isKs31SplitNow =
            VrMiniControllerSettings.instance.detectedController.value.isSplitPair;
        if (!_hasWorldModal &&
            !isKs31SplitNow &&
            state.btnZR &&
            !state.laserSlideActive &&
            !_remoteJumpDown &&
            !lrChord) {
          if (_locomotion.triggerHop()) {
            _bindings.onSound?.call(VrHomeSound.hover);
          }
        }
        _remoteXDown = state.btnX;
        _remoteYDown = state.btnY;
        _remoteJumpDown = state.btnZR;
        if (_hasWorldModal) {
          _libraryDpadLatch.reset();
          final modalX = state.dpadX.abs() > state.stickX.abs()
              ? state.dpadX
              : state.stickX;
          final modalY = state.dpadY.abs() > state.stickY.abs()
              ? state.dpadY
              : state.stickY;
          _handleWorldModalNavigation(modalX, modalY);
        } else {
          final dpadDirection = _libraryDpadLatch.update(
            state.dpadX,
            state.dpadY,
          );
          if (dpadDirection != null) {
            _handleLibraryDpadNavigation(dpadDirection);
          }
        }
        if (backPressed && !_remoteBackDown) {
          _handleBackAction();
        } else if (primaryPressed && !_remotePrimaryDown && !backPressed) {
          if (laserMode) {
            // Consume this edge after the same frame's touch-pad raycast;
            // a press must never activate a stale/default modal option.
            if (!_hasWorldModal || _worldModalReady) {
              _modalLaserTriggerQueued = true;
            }
          } else {
            _handleRemoteTrigger(controller: VrInputSource.remotePhone);
          }
        }
        _remoteBackDown = backPressed;
        _remotePrimaryDown = primaryPressed;
        // Grip is generated automatically by a held touch pad. It is not a
        // calibration command; manual recenter remains explicit on the remote.
      }),
    );

    final shouldOpenPairing = openPairing || _pendingInitialPairing;
    unawaited(
      (_bindings.ready ?? Future<void>.value())
          .then((_) {
            if (mounted && generation == _hostGeneration && shouldOpenPairing) {
              _pendingInitialPairing = false;
              _showPairing();
            }
          })
          .catchError((Object error) {
            if (mounted && generation == _hostGeneration) {
              _batchUi(() => _statusMessage = 'Mando no disponible: $error');
            }
          }),
    );
  }

  Future<void> _showPairing() async {
    if (!mounted ||
        _isDemoActive ||
        _hasWorldModal ||
        _bindings.onPair == null) {
      return;
    }
    _batchUi(() => _isDemoActive = true);
    var paired = false;
    try {
      _suspendHomeProducers();
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      paired = await _bindings.onPair!(context);
      if (mounted && paired && _remoteController.isConnected) {
        // The authenticated route result enters headset mode automatically.
        // A held during pairing must be released before opening anything.
        _hudHidden = true;
        _statusMessage = 'Mando listo · A: elegir · B: detener / cerrar';
      }
    } catch (error, stackTrace) {
      debugPrint('Could not open Home pairing: $error\n$stackTrace');
      if (mounted) {
        _hudHidden = false;
        _statusMessage = 'No se pudo abrir el emparejamiento';
      }
    } finally {
      if (mounted) {
        _pairingSplashTimer?.cancel();
        _postPairingFrames = 0;
        _batchUi(() {
          _isDemoActive = false;
          _isReturningFromPairing = true;
        });
        _pairingSplashTimer = Timer(const Duration(milliseconds: 700), () {
          if (mounted && _isReturningFromPairing) {
            _batchUi(() => _isReturningFromPairing = false);
          }
        });
        _resumeHomeProducers();
      }
    }
  }

  /// A/B used by a covered route are not fresh Home actions on return.
  void _seedHeldRemoteButtons() {
    final state = _remoteController.latestState;
    _remotePrimaryDown = state.btnA;
    _remoteAHoldSeconds = 0.0;
    _remoteBackDown = state.btnB || state.isActionPressed;
    _remoteXDown = state.btnX;
    _remoteYDown = state.btnY;
    _remoteMenuDown = state.stickClick;
    _remoteJumpDown = state.btnZR;
    _remoteLrChordLatched =
        (state.btnL && state.btnR) || (state.btnZL && state.btnZR);
    _remoteLaserMode =
        _isRemoteConnected && VrHomeRemotePointer.isPointing(state);
    _remoteLaserHitsTarget = false;
    _modalLaserTriggerQueued = false;
    _modalLaserTarget = null;
  }

  void _resumeHomeProducers() {
    // A reconnect can update button edges while another route owns hardware.
    // Only completion of the covered operation may reattach Home's adapter.
    if (!_foreground ||
        !TickerMode.valuesOf(context).enabled ||
        _isDemoActive ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    _homeProducersSuspended = false;
    final connectedNow = _remoteController.isConnected;
    if (_isRemoteConnected != connectedNow) {
      _isRemoteConnected = connectedNow;
    }
    _arbiter.setDwellSuppressed(VrInputSource.remotePhone, _isRemoteConnected);
    _seedHeldRemoteButtons();
    _syncControllerActions();
    _setGamepadAttached(true);
  }

  /// StereoSceneView stops its IMU/spatial producers through TickerMode.
  /// Home only suspends its additional input producers here.
  void _suspendHomeProducers({bool rebuild = true}) {
    if (_homeProducersSuspended) return;
    _homeProducersSuspended = true;
    _libraryDrag.release(reset: true);
    _dismissItzliPanel(
      announce: false,
      haptic: false,
      cancelAssistant: false,
      rebuild: rebuild,
    );
    _dismissNpcPanel(
      announce: false,
      haptic: false,
      cancelNpc: true,
      rebuild: rebuild,
    );
    _dismissOptionsPanel(announce: false, haptic: false, rebuild: rebuild);
    _closeRoomPanel(rebuild: rebuild);
    _demoAfterJump = null;
    _seatedSeat = null;
    _focusedSeat = null;
    _cancelJumpSafely();
    _setGamepadAttached(false);
    _bindings.onSuspend?.call();
    _remotePointer.reset();
    _homeGamepad.reset();
    _gamepadLaserActive = false;
    _gamepadTriggerVisualHeld = false;
    _lastGamepadLaserRay = null;
    _lastLaserHoverKey = null;
    _laserPointer.visible = false;
    _laserPointer.setLaserBeamActive(false);
    _laserPointer.setHoveringInteractive(false);
    _swimMoveX = 0.0;
    _swimMoveY = 0.0;
    _mudraLookX = 0.0;
    _mudraLookY = 0.0;
    _locomotion.suspendSmoothLocomotion();
    _remoteLaserHitsTarget = false;
    _modalLaserTriggerQueued = false;
    _modalLaserTarget = null;
  }

  Future<void> _showCatalog() async {
    if (!mounted ||
        _isDemoActive ||
        _hasWorldModal ||
        _bindings.onCatalog == null) {
      return;
    }
    _batchUi(() => _isDemoActive = true);
    VrHomeCatalogExit? result;
    Object? openError;
    try {
      _suspendHomeProducers();
      // Remove the GPU surface before pushing the catalog or any of its demos.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      result = await _bindings.onCatalog!(context);
    } catch (error, stackTrace) {
      openError = error;
      debugPrint('Could not open Home catalog: $error\n$stackTrace');
    } finally {
      if (mounted) {
        _batchUi(() {
          _isDemoActive = false;
          if (openError != null) _hudHidden = false;
          _statusMessage = openError == null
              ? 'Biblioteca · El mando conserva su emparejamiento'
              : 'No se pudo abrir el catálogo';
        });
        _resumeHomeProducers();
      }
    }
    if (mounted && result == VrHomeCatalogExit.pairController) {
      await _showPairing();
    }
  }

  void _createRoomController() {
    _roomController = VrHomeRoomController(
      callback: (room, actionId) async {
        if (room.purpose == VrHomeRoomPurpose.portableWorld &&
            room.targetRouteId != null) {
          if (actionId == VrHomeConstants.worldPortalEnterActionId) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              _closeRoomPanel();
              _openDemoById(room.targetRouteId!, room.title);
            });
          }
          return VrHomeRoomPresentation(
            title: room.title,
            subtitle: VrHomeTranslationConstants.portableWorldEyebrow,
            description: room.description,
            actions: const [
              VrHomeRoomAction(
                id: VrHomeConstants.worldPortalEnterActionId,
                label: VrHomeTranslationConstants.portableWorldEnterActionLabel,
              ),
            ],
          );
        }
        final hostCallback = _bindings.onRoomAction;
        if (hostCallback != null) {
          return hostCallback(room, actionId);
        }
        return VrHomeRoomPresentation(
          title: room.title,
          description: room.description,
        );
      },
      roomChanges: _bindings.roomChanges,
      onInvalidated: () => _bindings.onRoomClosed?.call(),
    )..addListener(_roomStateChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A room callback can push a route without going through _enterDemo.
    // Pause both rendering and input while the route is covered.
    _routeVisible =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    final trackingScope = VrSpatialTrackingScope.maybeOf(context);
    _handBridge = trackingScope?.source is VrSceneHandPoseBridge
        ? trackingScope!.source as VrSceneHandPoseBridge
        : null;
    if (!_foreground || !_routeVisible) {
      _suspendHomeProducers(rebuild: false);
    } else {
      _resumeHomeProducers();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncHomeLighting();
    if (!_foreground) {
      _suspendHomeProducers();
    } else {
      _resumeHomeProducers();
    }
  }

  Future<void> _openEcosystemRoom(VrHomeEcosystemRoom room) async {
    if (!mounted ||
        !_foreground ||
        _isEnteringDemo ||
        _isDemoActive ||
        _hasWorldModal ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    final placement = _modalPlacement();
    if (placement == null) return;
    _locomotion.cancelJump();
    _locomotion.suspendSmoothLocomotion();
    _roomPose = VrWorldPose.fromViewer(
      eye: _rig.eyeCenter.clone(),
      forward: placement.forward,
      distance: placement.distance,
    );
    _hudHidden = true;
    _hoveredPedestal = null;
    _hoveredWaypoint = null;
    _roomController.openRoom(room);
  }

  void _roomStateChanged() {
    // Remove old content before any asynchronous rasterization or host request.
    // Account invalidation therefore never leaves the previous user's panel up.
    final generation = ++_roomPanelGeneration;
    _roomPanel?.removeFrom(_scene);
    _roomPanel = null;
    _modalNavigationLatched = false;
    _modalLaserTriggerQueued = false;
    _modalLaserTarget = null;
    final controller = _roomController;
    final room = controller.room;
    final pose = _roomPose;
    if (!identical(_roomPresentation, controller.presentation)) {
      _roomPresentation = controller.presentation;
      _roomPage = 0;
    }
    final nextRoomStatus = room == null
        ? 'Explora las salas · A: elegir'
        : '${room.title} · ${controller.busy ? "Cargando…" : "B: cerrar"}';
    _batchUi(() {
      _statusMessage = nextRoomStatus;
      _syncWorldModalUi(immediate: !_suppressRoomRebuild);
    }, immediate: !_suppressRoomRebuild);
    if (mounted && !_suppressRoomRebuild) {
      _syncControllerActions();
    }
    if (!mounted || room == null || pose == null) return;
    unawaited(
      createVrHomeRoomPanel(
            room: room,
            pose: pose,
            presentation: controller.presentation,
            content:
                !controller.busy &&
                    controller.error == null &&
                    controller.presentation != null
                ? _bindings.roomContentBuilder?.call(
                    room,
                    controller.presentation!,
                  )
                : null,
            busy: controller.busy,
            error: controller.error,
            pageIndex: _roomPage,
            onAction: (id) => unawaited(controller.activate(id)),
            onRetry: () => unawaited(controller.retry()),
            onClose: _closeRoomPanel,
            onPage: (page) {
              _roomPage = page;
              _roomStateChanged();
            },
          )
          .then((panel) {
            if (!mounted ||
                generation != _roomPanelGeneration ||
                !identical(controller, _roomController) ||
                !controller.isOpen) {
              return;
            }
            // The pose captured at opening stays unchanged while catalog pages load.
            panel.addTo(_scene);
            _roomPanel = panel;
            _batchUi(() {
              _syncWorldModalUi();
              _statusMessage =
                  '${room.title} · Mirada, A o láser · B: cerrar';
            });
          })
          .catchError((Object error, StackTrace stack) {
            if (!mounted || generation != _roomPanelGeneration) return;
            debugPrint('Could not create spatial room panel: $error\n$stack');
            // B still closes a panel whose GPU allocation failed.
            _batchUi(
              () => _statusMessage = 'No se pudo dibujar la sala · B: cerrar',
            );
          }),
    );
  }

  void _closeRoomPanel({bool rebuild = true, bool notifyHost = true}) {
    if (!_roomController.isOpen) return;
    final room = _roomController.room;
    _suppressRoomRebuild = !rebuild;
    _roomController.close();
    _suppressRoomRebuild = false;
    _roomPose = null;
    _roomPresentation = null;
    _locomotion.suspendSmoothLocomotion();
    if (room != null) _portalRearm.block('room:${room.id}', _rig.forward);
    if (notifyHost) _bindings.onRoomClosed?.call();
  }

  FloorWaypoint? _waypointForNode(Node? node) {
    if (node == null) return null;
    for (final wp in _worldBuilder.waypoints) {
      if (node.name.contains(wp.id)) return wp;
    }
    return null;
  }

  PortalPedestal? _pedestalForNode(Node? node) {
    if (node == null) return null;
    for (final p in _worldBuilder.pedestals) {
      if (node.name.contains(p.demoId)) return p;
    }
    return null;
  }

  double? _estimatedDistanceToHoveredTarget({
    required VrHomeEcosystemRoom? room,
    required HomeExhibit? exhibit,
    required PortalPedestal? pedestal,
    required FloorWaypoint? waypoint,
    required bool isLibrary,
  }) {
    final eye = _rig.eyeCenter;
    if (exhibit != null) {
      final dx = exhibit.x - eye.x;
      final dz = exhibit.z - eye.z;
      return math.sqrt(dx * dx + dz * dz);
    }
    if (pedestal != null) return eye.distanceTo(pedestal.position);
    if (waypoint != null) return eye.distanceTo(waypoint.position);
    if (room != null) {
      for (final p in _worldBuilder.ecosystemLayout.portals) {
        if (p.room.id == room.id) {
          final dx = p.terminalX - eye.x;
          final dz = p.terminalZ - eye.z;
          return math.sqrt(dx * dx + dz * dz);
        }
      }
    }
    if (isLibrary && _library != null) {
      return eye.distanceTo(_library!.worldPosition);
    }
    return null;
  }

  bool _grabLibrary(Node? node, VrInputSource controller) {
    if (!_libraryDrag.begin(_library, node, controller)) return false;
    if (_libraryDrag.active) {
      _locomotion.suspendSmoothLocomotion();
      _bindings.onSound?.call(VrHomeSound.hover);
      _batchUi(() => _statusMessage =
          'Stick derecho para mover · izquierdo para acercar o alejar · A para colocar');
    }
    return true;
  }

  void _placeLibrary() {
    _libraryDrag.release();
    _bindings.onSound?.call(VrHomeSound.click);
    _batchUi(() => _statusMessage = 'Pantalla gigante colocada en tu espacio 3D');
  }

  void _handleRemoteTrigger({VrInputSource? controller}) {
    if (_libraryDrag.active || _panelInput.visible) return;
    if (!_hudHidden && !_isRemoteConnected) return;
    if (_hasWorldModal) {
      _activateWorldModalFocused();
      return;
    }
    final hit = _scene.raycast(
      vm.Ray.originDirection(_rig.eyeCenter, _rig.forward),
      where: _homeRaycastCandidate,
    );
    if (controller != null && _grabLibrary(hit?.node, controller)) return;
    final library = _library;
    final libraryInFront = library != null && _isLibraryInFrontOfViewer();
    final libraryDist = library == null
        ? 4.5
        : _rig.eyeCenter.distanceTo(library.worldPosition);

    Node? interactiveHitNode;
    double? interactiveHitDist;
    if (hit != null && !_worldBuilder.blocksPointer(hit.node)) {
      final occludedByLibrary =
          libraryInFront &&
          !library.owns(hit.node) &&
          library.occludesRay(
            origin: _rig.eyeCenter,
            direction: _rig.forward,
            maxDistance: hit.distance,
          );
      if (!occludedByLibrary) {
        interactiveHitNode = hit.node;
        interactiveHitDist = hit.distance;
      }
    }

    final focusedNpc = _findNativeFocusedNpc();
    final npcDist = focusedNpc == null
        ? null
        : math.sqrt(
            math.pow(focusedNpc.x - _rig.eyeCenter.x, 2) +
                math.pow(focusedNpc.z - _rig.eyeCenter.z, 2),
          );
    final focusedRemoteUserHit = _findFocusedRemoteUserWithDistance();
    final seatHit = _findFocusedSeatWithDistance();
    final currentSpace = _ecosystemRoomForCurrentSpace();

    final target = HomeWorldInteractionResolver.resolve(
      seatedSeat: _seatedSeat,
      focusedSeat: seatHit?.seat,
      focusedSeatDistance: seatHit?.distance,
      focusedNpcId: focusedNpc?.id,
      focusedNpcName: focusedNpc?.displayName,
      focusedNpcDistance: npcDist,
      focusedNpcGuideSteps: focusedNpc?.guideSteps ?? const [],
      npcCurrentlyTalking:
          focusedNpc != null && _nativeTalkingNpc?.id == focusedNpc.id,
      npcLiveText: focusedNpc == null ? null : _activeNpcLiveText(focusedNpc.id),
      npcVoiceCaption:
          focusedNpc == null ? null : _npcVoiceAction(focusedNpc.id).caption,
      focusedRemoteUserId: focusedRemoteUserHit?.user.peerId,
      focusedRemoteUserName: focusedRemoteUserHit?.user.displayName,
      focusedRemoteUserZone: focusedRemoteUserHit?.user.zoneName,
      focusedRemoteUserDistance: focusedRemoteUserHit?.distance,
      libraryInFront: libraryInFront,
      libraryDpadFocusActive: _libraryDpadFocusActive,
      libraryDistanceMeters: libraryDist,
      hitNode: interactiveHitNode,
      hitDistance: interactiveHitDist,
      hitIsLibrary:
          interactiveHitNode != null && library?.owns(interactiveHitNode) == true,
      hitExhibit: _worldBuilder.exhibitFor(interactiveHitNode),
      hitPedestal: _pedestalForNode(interactiveHitNode),
      hitRoom: _worldBuilder.roomFor(interactiveHitNode),
      hitWaypoint: _waypointForNode(interactiveHitNode),
      insideActionRoom: currentSpace,
    );
    if (target == null) return;

    switch (target.kind) {
      case HomeInteractiveObjectKind.seat:
        if (!target.seated && target.seat != null) {
          _sitOnSeat(target.seat!);
        }
      case HomeInteractiveObjectKind.visitorNpc:
        if (focusedNpc != null) {
          _engageNativeNpcBubble(focusedNpc);
        }
      case HomeInteractiveObjectKind.remoteUser:
        if (focusedRemoteUserHit != null) {
          _greetRemoteUser(focusedRemoteUserHit.user);
        }
      case HomeInteractiveObjectKind.library:
        if (target.hitNode != null && library?.owns(target.hitNode!) == true) {
          _onSelect(target.hitNode!);
        } else if (library != null) {
          _bindings.onSound?.call(VrHomeSound.open);
          library.activateFocused();
        }
      case HomeInteractiveObjectKind.exhibit:
      case HomeInteractiveObjectKind.waypoint:
        if (target.hitNode != null) {
          _onSelect(target.hitNode!);
        }
      case HomeInteractiveObjectKind.portalRoom:
        final room =
            target.room ??
            (target.hitNode == null
                ? null
                : _worldBuilder.roomFor(target.hitNode!));
        if (room != null) {
          _bindings.onSound?.call(VrHomeSound.open);
          unawaited(_enterRoomSpaceDirectly(room));
        } else if (target.hitNode != null) {
          _onSelect(target.hitNode!);
        }
    }
  }

  VrHomeEcosystemRoom? _ecosystemRoomForCurrentSpace() {
    final current = _walkSpace.roomAt(_rig.eyeCenter.x, _rig.eyeCenter.z);
    if (current == null) return null;
    for (final candidate in _expandedEcosystemRooms) {
      if (candidate.id == current.id) return candidate;
    }
    return null;
  }

  static bool _isDirectEntryRoomAction(
    String actionId, {
    String? roomId,
  }) => HomeRoomPortalImmersion.isDirectEntryAction(actionId, roomId: roomId);

  static bool _portalCanAutoEnter(VrHomeEcosystemRoom room) =>
      HomeRoomPortalImmersion.canAutoEnterRoom(room);

  Future<void> _enterRoomSpaceDirectly(VrHomeEcosystemRoom room) async {
    if (!mounted || !_foreground || _isEnteringDemo || _isDemoActive) return;
    _autoPortalCooldownRoomId = room.id;
    _portalCoreDwellSeconds = 0.0;
    final routeId = room.targetRouteId?.trim();
    if (routeId != null && routeId.isNotEmpty) {
      _openDemoById(routeId, room.title);
      return;
    }
    final onRoomAction = _bindings.onRoomAction;
    if (onRoomAction != null) {
      try {
        final presentation = await onRoomAction(room, null);
        if (!mounted || _isDemoActive || _isEnteringDemo) return;
        for (final action in presentation.actions) {
          if (action.enabled &&
              _isDirectEntryRoomAction(action.id, roomId: room.id)) {
            final preview = DemoPreviewData(
              demoId: room.id,
              title: room.title,
              subtitle: room.description,
              description: room.description,
              category: room.doorBadge ?? 'EXPERIENCIA VR',
              controls: 'MANTÉN B PARA VOLVER AL NEXUS',
              color: Color(room.accent),
              icon: Icons.blur_circular_rounded,
            );
            await _bindings.onBeforeSuspendForLaunch?.call(context, preview);
            if (!mounted) return;
            try {
              await onRoomAction(room, action.id);
            } finally {
              if (mounted) _bindings.onAfterResumeFromLaunch?.call();
            }
            return;
          }
        }
      } catch (_) {
        // Fall through to the standard room panel below only if direct action
        // resolution fails unexpectedly.
      }
    }
    if (mounted && !_isDemoActive && !_isEnteringDemo) {
      await _openEcosystemRoom(room);
    }
  }

  void _updatePortalImmersion(
    HomeRoomPortalImmersionSnapshot? immersion,
    double frameDt,
  ) {
    final prev = _portalImmersion.value;
    final roomId = immersion?.portal.room.id;
    final prevRoomId = prev?.portal.room.id;
    if (immersion == null) {
      _portalCoreDwellSeconds = 0.0;
      _lastImmersionSoundRoomId = null;
      _autoPortalCooldownRoomId = null;
      if (prev != null) _portalImmersion.value = null;
      return;
    }

    if (roomId != prevRoomId ||
        (immersion.depth - (prev?.depth ?? -1.0)).abs() >= 0.015 ||
        immersion.insideRoom != (prev?.insideRoom ?? false)) {
      _portalImmersion.value = immersion;
    }

    if (!immersion.insideRoom) {
      _portalCoreDwellSeconds = 0.0;
      if (_lastImmersionSoundRoomId == roomId) {
        _lastImmersionSoundRoomId = null;
      }
      if (_autoPortalCooldownRoomId == roomId) {
        _autoPortalCooldownRoomId = null;
      }
      return;
    }

    // Gentle spatial welcome chime once when stepping across the room archway.
    if (_lastImmersionSoundRoomId != roomId) {
      _lastImmersionSoundRoomId = roomId;
      _bindings.onSound?.call(VrHomeSound.hover);
    }

    // Clear post-return re-entry guard once the viewer steps back out of the
    // portal core (< 55% depth).
    if (_autoPortalCooldownRoomId == roomId && immersion.depth < 0.55) {
      _autoPortalCooldownRoomId = null;
    }

    // Walking all the way into the glowing portal core seamlessly carries the
    // visitor into the destination world without an extra confirmation menu.
    final room = immersion.portal.room;
    if (immersion.phase == HomeRoomImmersionPhase.portalCore &&
        _autoPortalCooldownRoomId != roomId &&
        _portalCanAutoEnter(room)) {
      _portalCoreDwellSeconds += frameDt;
      if (_portalCoreDwellSeconds >= 0.42) {
        _portalCoreDwellSeconds = 0.0;
        _autoPortalCooldownRoomId = roomId;
        _bindings.onSound?.call(VrHomeSound.open);
        unawaited(_enterRoomSpaceDirectly(room));
      }
    } else {
      _portalCoreDwellSeconds = 0.0;
    }
  }

  void _onItzliGuidance(VrHomeGuidance g) {
    if (!mounted ||
        _isDemoActive ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    if (_itzliOpen) {
      if (g.actionType != VrHomeActionType.conversationalGuidance) {
        _dismissItzliPanel(
          announce: false,
          haptic: false,
          cancelAssistant: false,
        );
      }
    }
    if (_npcOpen && g.actionType != VrHomeActionType.conversationalGuidance) {
      _dismissNpcPanel(
        announce: false,
        haptic: false,
        cancelNpc: false,
      );
    }
    _batchUi(() => _statusMessage = '✨ ${g.speechResponse}');
    switch (g.actionType) {
      case VrHomeActionType.jumpToWing:
        if (g.targetWingId != null) {
          _jumpToWaypointId(g.targetWingId!);
        }
        break;
      case VrHomeActionType.launchExperience:
        if (g.targetWingId != null) {
          _jumpToWaypointId(g.targetWingId!);
        }
        if (g.targetDemoId != null) {
          _openDemoById(g.targetDemoId!, g.targetDemoTitle ?? g.targetDemoId!);
        }
        break;
      case VrHomeActionType.changeLook:
        if (g.targetLook != null) {
          _batchUi(() {
            _currentLook = g.targetLook == VrLook.standard
                ? VirtualHomeWorldBuilder.naturalLook
                : g.targetLook!;
            if (_currentLook == VirtualHomeWorldBuilder.naturalLook) {
              _lookName = 'Natural';
            }
            if (_currentLook == VrLook.cyberpunk) _lookName = 'Cyberpunk Neón';
            if (_currentLook == VrLook.stellar) {
              _lookName = '🌌 Nebulosa Estelar';
            }
            if (_currentLook == VrLook.cinematic) {
              _lookName = '🎬 Cinematográfica';
            }
            if (_currentLook == VrLook.night) _lookName = '🌙 Espacio Profundo';
          });
        }
        break;
      case VrHomeActionType.changeResolution:
        if (g.targetPreset != null) {
          final enableShadows =
              g.targetPreset!.tier == VrQualityTier.high ||
              g.targetPreset!.tier == VrQualityTier.ultra;
          _worldBuilder.setShadowsEnabled(
            enableShadows,
            shadowMapResolution: g.targetPreset!.shadowMapResolution,
            bakedArchitecture: g.targetPreset!.tier == VrQualityTier.low,
            qualityTier: g.targetPreset!.tier,
          );
          _batchUi(() => _qualityPreset = g.targetPreset!);
        }
        break;
      case VrHomeActionType.recenter:
        _recenterView();
        break;
      case VrHomeActionType.switchCatalog2D:
        _showCatalog();
        break;
      case VrHomeActionType.moveInSpace:
        if (_hasWorldModal) {
          _batchUi(() {
            _statusMessage = 'Cierra el panel antes de caminar por voz';
          });
          break;
        }
        if (g.durationSeconds <= 0 ||
            (g.stickX.abs() <= 0.015 &&
                g.stickY.abs() <= 0.015 &&
                g.turnRate.abs() <= 0.015)) {
          _locomotion.stopVoiceMotion();
        } else {
          _locomotion.startVoiceMotion(
            stickX: g.stickX,
            stickY: g.stickY,
            turnRate: g.turnRate,
            durationSeconds: g.durationSeconds,
          );
        }
        break;
      case VrHomeActionType.goToPoint:
        _goToSpecificPoint(g);
        break;
      case VrHomeActionType.conversationalGuidance:
        break;
    }
  }

  void _recenterView() {
    _locomotion.suspendSmoothLocomotion();
    _rig.recenter();
    HapticFeedback.mediumImpact();
    _batchUi(() => _statusMessage = 'Vista recentrada al frente');
  }

  static const Map<String, List<String>> _waypointWingAliases = {
    'lobby_center': ['mall_hub', 'mall_entry'],
    'north_games': ['wing_north'],
    'east_prod': ['wing_east'],
    'west_media': ['wing_west'],
    'south_labs': ['wing_south'],
    'wing_north': ['north_games'],
    'wing_east': ['east_prod'],
    'wing_west': ['west_media'],
    'wing_south': ['south_labs'],
  };

  void _jumpToWaypointId(String id) {
    if (_hasWorldModal) {
      _batchUi(() {
        _statusMessage = 'Elige una opción del panel antes de moverte';
      });
      return;
    }
    // Sync library category tab AND perform physical parabolic jump to the wing.
    if (_library != null) {
      final category = switch (id) {
        'north_games' || 'wing_north' => VrDemoLibraryCategory.games,
        'east_prod' || 'wing_east' => VrDemoLibraryCategory.productivity,
        'west_media' || 'wing_west' => VrDemoLibraryCategory.learn,
        'south_labs' || 'wing_south' => VrDemoLibraryCategory.lab,
        _ => VrDemoLibraryCategory.featured,
      };
      _library!.setCategory(category);
    }
    FloorWaypoint? matched;
    for (final candidate in [id, ...?_waypointWingAliases[id]]) {
      for (final w in _worldBuilder.waypoints) {
        if (w.id == candidate) {
          matched = w;
          break;
        }
      }
      if (matched != null) break;
    }
    final wp = matched ?? _worldBuilder.waypoints.first;
    _seatedSeat = null;
    _focusedSeat = null;
    _locomotion.startJump(
      from: _rig.eyeCenter,
      to: vm.Vector3(
        wp.position.x,
        _walkSpace.eyeHeightAt(wp.position.x, wp.position.z),
        wp.position.z,
      ),
      targetName: wp.name,
    );
    _batchUi(() {
      _statusMessage = 'Saltando a ${wp.name}...';
    });
  }

  void _onPeerTeleportRequest(VrHomePeerTeleportRequest request) {
    if (!mounted || _isDemoActive || _hasWorldModal) return;
    final livePos = request.peerId == null
        ? null
        : _worldBuilder.peerStage?.interpolatedPosition(request.peerId!);
    final tx = livePos?.x ?? request.x;
    final tz = livePos?.z ?? request.z;
    if (!tx.isFinite || !tz.isFinite) return;

    // Pick a walkable arrival point ~2.1 m from the remote user so we land
    // near them cleanly without overlapping their avatar or stepping into walls.
    double bestX = tx;
    double bestZ = tz;
    var found = false;
    final dxFromMe = _rig.eyeCenter.x - tx;
    final dzFromMe = _rig.eyeCenter.z - tz;
    final baseAngle = (dxFromMe.abs() + dzFromMe.abs()) > 0.05
        ? math.atan2(dzFromMe, dxFromMe)
        : 0.0;
    for (final radius in const [2.1, 1.5, 2.8, 0.0]) {
      final angles = radius == 0.0
          ? const [0.0]
          : [
              baseAngle,
              baseAngle + 0.65,
              baseAngle - 0.65,
              baseAngle + 1.35,
              baseAngle - 1.35,
              baseAngle + math.pi,
            ];
      for (final angle in angles) {
        final cx = tx + math.cos(angle) * radius;
        final cz = tz + math.sin(angle) * radius;
        if (_walkSpace.canStand(cx, cz)) {
          bestX = cx;
          bestZ = cz;
          found = true;
          break;
        }
      }
      if (found) break;
    }
    if (!found) {
      if (mounted) {
        _batchUi(
          () => _statusMessage =
              'No hay piso libre junto a ${request.label} en este momento',
        );
      }
      return;
    }
    _seatedSeat = null;
    _focusedSeat = null;
    _locomotion.startJump(
      from: _rig.eyeCenter,
      to: vm.Vector3(bestX, _walkSpace.eyeHeightAt(bestX, bestZ), bestZ),
      targetName: request.label,
    );
    _bindings.onSound?.call(VrHomeSound.open);
    if (mounted) {
      _batchUi(() => _statusMessage = 'Yendo hacia ${request.label}…');
    }
  }

  ({VrHomeRemoteUserPresence user, double distance})?
  _findFocusedRemoteUserWithDistance() {
    final users = _bindings.remoteUsers?.value;
    if (users == null || users.isEmpty) return null;
    final eye = _rig.eyeCenter;
    final fwd = _rig.forward;
    final fx = fwd.x;
    final fz = fwd.z;
    final flen = math.sqrt(fx * fx + fz * fz);
    if (flen < 1e-4) return null;
    final nfx = fx / flen;
    final nfz = fz / flen;

    VrHomeRemoteUserPresence? bestUser;
    var bestDist = double.infinity;
    var bestScore = double.infinity;

    for (final user in users) {
      final live = _worldBuilder.peerStage?.interpolatedPosition(user.peerId);
      final ux = live?.x ?? user.x;
      final uz = live?.z ?? user.z;
      final dx = ux - eye.x;
      final dz = uz - eye.z;
      final dist = math.sqrt(dx * dx + dz * dz);
      if (dist < 0.25 || dist > 8.5) continue;
      final dot = (dx * nfx + dz * nfz) / dist;
      final minDot = dist <= 2.6 ? 0.55 : 0.84;
      if (dot < minDot) continue;
      final score = dist - dot * 1.4;
      if (score < bestScore) {
        bestScore = score;
        bestDist = dist;
        bestUser = user;
      }
    }
    if (bestUser == null) return null;
    return (user: bestUser, distance: bestDist);
  }

  void _greetRemoteUser(VrHomeRemoteUserPresence user) {
    _bindings.onSound?.call(VrHomeSound.click);
    _bindings.onGreetRemoteUser?.call(user);
    final live = _worldBuilder.peerStage?.interpolatedPosition(user.peerId);
    _worldBuilder.reactCrowdToEvent(
      vm.Vector3(live?.x ?? user.x, 1.5, live?.z ?? user.z),
      reactionComment: '¡Hola ${user.displayName}! Qué gusto verte por aquí.',
    );
    if (mounted) {
      _batchUi(() {
        _statusMessage = '👋 Saludaste a ${user.displayName} (${user.zoneName})';
      });
    }
  }

  void _maybeEmitLocalPoseSample(HomeRoom? activeRoom) {
    final cb = _bindings.onLocalPoseSample;
    if (cb == null) return;
    final x = _rig.eyeCenter.x;
    final z = _rig.eyeCenter.z;
    final y = _walkSpace.groundHeightAt(x, z);
    final fwd = _rig.forward;
    final yaw = math.atan2(fwd.x, -fwd.z);
    final roomId = activeRoom?.id;
    final zone = activeRoom?.title ?? _currentZoneName;

    final dtSince = _time - _lastPosePublishTime;
    final zoneChanged =
        zone != _lastPosePublishZone || roomId != _lastPosePublishRoomId;
    final movedSq = _lastPosePublishX.isFinite
        ? (x - _lastPosePublishX) * (x - _lastPosePublishX) +
              (z - _lastPosePublishZ) * (z - _lastPosePublishZ)
        : 999.0;
    final yawDelta = _lastPosePublishYaw.isFinite
        ? (yaw - _lastPosePublishYaw).abs()
        : 9.0;
    final moving = movedSq > 0.0064 || yawDelta > 0.09; // >8 cm or >5 deg

    // Adaptive cadence: immediate on zone/room change, <=8 Hz while moving,
    // 1.5 s calm heartbeat while standing still.
    final due =
        zoneChanged || (moving && dtSince >= 0.125) || dtSince >= 1.5;
    if (!due) return;

    final vx = (_lastPosePublishX.isFinite && dtSince > 0.01)
        ? ((x - _lastPosePublishX) / dtSince).clamp(-8.0, 8.0)
        : 0.0;
    final vz = (_lastPosePublishZ.isFinite && dtSince > 0.01)
        ? ((z - _lastPosePublishZ) / dtSince).clamp(-8.0, 8.0)
        : 0.0;

    _lastPosePublishTime = _time;
    _lastPosePublishX = x;
    _lastPosePublishZ = z;
    _lastPosePublishYaw = yaw;
    _lastPosePublishZone = zone;
    _lastPosePublishRoomId = roomId;

    cb(
      VrHomeLocalPoseSample(
        x: x,
        y: y,
        z: z,
        yaw: yaw,
        vx: vx,
        vz: vz,
        zoneName: zone,
        roomId: roomId,
        roomTitle: activeRoom?.title,
        seated: _seatedSeat != null,
        timestampMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  void _goToSpecificPoint(VrHomeGuidance g) {
    if (_hasWorldModal) {
      _batchUi(() {
        _statusMessage = 'Elige una opción del panel antes de moverte';
      });
      return;
    }
    final resolved = VirtualHomeLocomotionController.resolveSpecificPoint(
      guidance: g,
      rig: _rig,
      walkSpace: _walkSpace,
      waypoints: _worldBuilder.waypoints,
      portals: _worldBuilder.ecosystemLayout.portals,
      exhibits: _bindings.exhibits,
      hoveredWaypoint: _hoveredWaypoint,
    );
    final dest = resolved.destination;
    if (dest != null && resolved.targetName != null) {
      if (resolved.faceLookX != null && resolved.faceLookZ != null) {
        VirtualHomeLocomotionController.faceHorizontalPoint(
          _rig,
          dest,
          resolved.faceLookX!,
          resolved.faceLookZ!,
        );
      }
      _locomotion.startJump(
        from: _rig.eyeCenter,
        to: dest,
        targetName: resolved.targetName!,
      );
    }
    _batchUi(() => _statusMessage = resolved.statusMessage);
  }

  void _attachWallMuralsListenable(
    ValueListenable<List<HomeWallMural>>? next,
  ) {
    if (identical(_wallMuralsListenable, next)) return;
    _wallMuralsListenable?.removeListener(_onWallMuralsChanged);
    _wallMuralsListenable = next;
    _wallMuralsListenable?.addListener(_onWallMuralsChanged);
  }

  void _onWallMuralsChanged() {
    final next = _wallMuralsListenable?.value;
    if (next == null || _disposing) return;
    _worldBuilder.updateWallMurals(next);
  }

  @override
  void dispose() {
    _disposing = true;
    _wallMuralsListenable?.removeListener(_onWallMuralsChanged);
    _wallMuralsListenable = null;
    _homeLightTimer?.cancel();
    _pairingSplashTimer?.cancel();
    vrHandheldConsoleMode.removeListener(_onHandheldModeChanged);
    _avatarAppearance?.removeListener(_avatarAppearanceChanged);
    WidgetsBinding.instance.removeObserver(this);
    _assistantChanges?.removeListener(_assistantStateChanged);
    _assistantRefreshTimer?.cancel();
    _assistantSession++;
    _npcChanges?.removeListener(_npcStateChanged);
    _npcMicrophone.dispose();
    _contextualActionPrompt.dispose();
    _portalImmersion.dispose();
    _npcRefreshTimer?.cancel();
    _npcSession++;
    _npcGeneration++;
    _npcPanel?.removeFrom(_scene);
    _closeRoomPanel(rebuild: false);
    _roomController.removeListener(_roomStateChanged);
    _roomController.dispose();
    _roomPanelGeneration++;
    _libraryGeneration++;
    _hostGeneration++;
    _itzliGeneration++;
    _optionsGeneration++;
    _itzliPanel?.removeFrom(_scene);
    _optionsPanel?.removeFrom(_scene);
    _bindings.onRegisterSpatialMenuToggle?.call(null);
    vrActiveGrabbedObjectLabel.value = null;
    if (_library != null) {
      _scene.remove(_library!.root);
      _library!.dispose();
    }
    _setGamepadAttached(false);
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
    _worldBuilder.dispose();
    _arbiter.dispose();
    Sint.delete<VirtualHomeSceneController>(tag: _controllerTag, force: true);
    super.dispose();
  }

  // ─── Frame Loop ─────────────────────────────────────────────────────

  void _tick(Duration elapsed, double dt) {
    if (!_foreground ||
        _homeProducersSuspended ||
        _isDemoActive ||
        !TickerMode.valuesOf(context).enabled ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    _ui.syncPointerInput(
      isPointerActive: _gamepadMotion.pointerActive,
      isGazeSuppressed: _arbiter.isGazeSuppressed,
    );
    if (_isReturningFromPairing) {
      _postPairingFrames++;
      if (_postPairingFrames >= 4) {
        _pairingSplashTimer?.cancel();
        _pairingSplashTimer = null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _isReturningFromPairing) {
            _isReturningFromPairing = false;
          }
        });
      }
    }
    _rememberWalkablePosition();
    _time += dt;
    _portalRearm.update(_rig.forward);

    // 1. Process Parabolic Arc Jump Locomotion
    final (newPos, isFinished, arrivedName) = _locomotion.tick(
      dt,
      _rig.eyeCenter,
    );
    _ui.setRx(_ui.isJumping, _locomotion.isJumping);
    _rig.eyeCenter = newPos;
    if (isFinished && arrivedName != null) {
      _locomotion.snapBaseEyeY(_rig.eyeCenter.y);
      _batchUi(() {
        _currentZoneName = arrivedName;
        _statusMessage = 'Llegaste a $_currentZoneName';
      });
      final request = _demoAfterJump;
      _demoAfterJump = null;
      if (request != null) {
        _openDemo(request);
      }
    }

    if (_libraryDrag.ownsAxes) {
      if (_hasWorldModal || _libraryHiddenByUser) {
        _libraryDrag.release();
      }
      _libraryDrag.update(
        dt: dt,
        rig: _rig,
        phone: _remoteController.latestState,
        gamepad: _gamepadMotion,
        planes: _bindings.roomPlanesProvider,
      );
    }

    // Home owns movement because its walls and furniture need XZ collisions.
    // The scene's generic input integration remains disabled below.
    if (_locomotion.isVoiceMoving && !_locomotion.isJumping) {
      final gamepadOverride =
          _gamepadMotion.moveX.abs() > 0.16 ||
          _gamepadMotion.moveY.abs() > 0.16 ||
          _gamepadMotion.lookX.abs() > 0.16;
      if (gamepadOverride || _hasWorldModal || _panelInput.visible ||
          _libraryDrag.active) {
        _locomotion.stopVoiceMotion();
      } else {
        if (_isRemoteConnected) {
          final state = _remoteController.latestState;
          if (state.recenter && !_lastRemoteRecenter) {
            _recenterView();
          }
          _lastRemoteRecenter = state.recenter;
        }
        final voiceStep = _locomotion.consumeVoiceStep(dt);
        if (voiceStep.stepDt > 0) {
          if (voiceStep.turnRate.abs() > 0.015) {
            applyHomeLookRotation(
              _rig,
              voiceStep.turnRate,
              0,
              voiceStep.stepDt,
            );
          }
          if (voiceStep.stickX.abs() > 0.015 ||
              voiceStep.stickY.abs() > 0.015) {
            _rig.eyeCenter = _locomotion.applySmoothRigLocomotion(
              rig: _rig,
              stickX: voiceStep.stickX,
              stickY: voiceStep.stickY,
              edgeTurnEnabled: false,
              manualLook: voiceStep.turnRate.abs() > 0.015,
              dt: voiceStep.stepDt,
              speed: 1.8,
              maxSpeed: 2.6,
              accelerationSeconds: 2.0,
              walkSpace: _walkSpace,
            );
            final room = _walkSpace.roomAt(_rig.eyeCenter.x, _rig.eyeCenter.z);
            if (room != null && room.title != _currentZoneName) {
              _batchUi(() {
                _currentZoneName = room.title;
                _statusMessage =
                    '${room.title} · Apunta a una exhibición y pulsa A';
              });
            }
          }
        }
      }
    } else if ((_hudHidden || _isRemoteConnected) &&
        !_locomotion.isJumping &&
        !_panelInput.blocksMotion &&
        !_libraryDrag.ownsAxes) {
      final state = _remoteController.latestState;
      if (_isRemoteConnected && state.recenter && !_lastRemoteRecenter) {
        _recenterView();
      }
      _lastRemoteRecenter = state.recenter;
      final mudraLookActive =
          _mudraLookX.abs() > 0.02 || _mudraLookY.abs() > 0.02;
      final remoteLookActive =
          _isRemoteConnected &&
          (state.turnRate.abs() > 0.02 || state.pitchRate.abs() > 0.02);
      final turnRate = remoteLookActive
          ? state.turnRate
          : (mudraLookActive ? _mudraLookX : _gamepadMotion.lookX);
      final pitchRate = remoteLookActive
          ? state.pitchRate
          : (mudraLookActive ? _mudraLookY : _gamepadMotion.lookY);
      final frameDt = dt.isFinite ? dt.clamp(0.0, 0.1) : 0.0;
      final manualLook =
          turnRate.abs() > 0.015 ||
          pitchRate.abs() > VrStickLook.verticalDeadZone;
      if (manualLook) {
        _locomotion.applyStickLook(
          _rig,
          turnRate,
          pitchRate,
          frameDt,
          turnMode: VrGraphicsComfortSettings.instance.turnMode,
        );
      } else {
        _locomotion.resetSnapTurnLatch();
      }
      final swimmingActive =
          _swimMoveY.abs() > 0.02 || _swimMoveX.abs() > 0.02;
      if (!_hasWorldModal &&
          (!_isRemoteConnected || !state.isNeutralized || swimmingActive)) {
        final remoteStickActive =
            _isRemoteConnected &&
            !state.isNeutralized &&
            (state.stickX.abs() > 0.06 || state.stickY.abs() > 0.06);
        final stickMoveX = remoteStickActive
            ? state.stickX
            : (swimmingActive ? _swimMoveX : _gamepadMotion.moveX);
        final stickMoveY = remoteStickActive
            ? state.stickY
            : (swimmingActive ? _swimMoveY : _gamepadMotion.moveY);
        if (_seatedSeat != null) {
          if (stickMoveX.abs() > 0.35 || stickMoveY.abs() > 0.35) {
            _standUpFromSeat();
          } else {
            final seat = _seatedSeat!;
            final seatedGait = _locomotion.stepVerticalAndGait(
              frameDt,
              groundHeight: seat.groundY,
              standingEyeHeight: seat.seatedEyeOffset,
            );
            _rig.eyeCenter.setValues(seat.x, seatedGait.eyeY, seat.z);
          }
        }
        if (_seatedSeat == null) {
          if (_isRemoteConnected && state.btnA) {
            _remoteAHoldSeconds = (_remoteAHoldSeconds + frameDt).clamp(
              0.0,
              10.0,
            );
          } else {
            _remoteAHoldSeconds = 0.0;
          }
          final movingStick =
              state.stickX.abs() > 0.12 || state.stickY.abs() > 0.12;
          final holdATurbo = _remoteAHoldSeconds >= 0.22 && movingStick;
          final turboHeld =
              _homeGamepad.isSprintHeld ||
              (_isRemoteConnected && (state.btnZL || holdATurbo));
          _rig.eyeCenter = _locomotion.applySmoothRigLocomotion(
            rig: _rig,
            stickX: stickMoveX,
            stickY: stickMoveY,
            atEdge: _isRemoteConnected
                ? state.moveAtEdge
                : _gamepadMotion.moveAtEdge,
            edgeTurnEnabled:
                _isRemoteConnected || _gamepadMotion.edgeTurnEnabled,
            // The right control may adjust elevation while the left owns the
            // heading. Only an explicit horizontal look overrides that turn.
            manualLook: turnRate.abs() > 0.015,
            turbo: turboHeld,
            dt: frameDt,
            speed: 2.6,
            maxSpeed: 5.8,
            accelerationSeconds: 1.4,
            walkSpace: _walkSpace,
          );
          // Apply vertical jump physics (`ZR` Saltar), smooth multi-elevation
          // ramp/terrace tracking, and sustained TURBO running cadence.
          final gait = _locomotion.stepVerticalAndGait(
            frameDt,
            groundHeight: _walkSpace.groundHeightAt(
              _rig.eyeCenter.x,
              _rig.eyeCenter.z,
            ),
          );
          _rig.eyeCenter.y = gait.eyeY;
          if (gait.landed) {
            _bindings.onSound?.call(VrHomeSound.click);
          }
          // The controller's image UVs and acoustic echo are not a measured
          // viewer height. Only the visor's own pose may translate its eyes.
          final room = _walkSpace.roomAt(_rig.eyeCenter.x, _rig.eyeCenter.z);
          if (room != null && room.title != _currentZoneName) {
            final isDirectSpace = _expandedEcosystemRooms.any(
              (candidate) => candidate.id == room.id,
            );
            _batchUi(() {
              _currentZoneName = room.title;
              _statusMessage = isDirectSpace
                  ? '${room.title} · Pulsa A para entrar directo a la experiencia'
                  : '${room.title} · Apunta a una exhibición y pulsa A';
            });
          }
        }
      } else {
        final seat = _seatedSeat;
        final gait = _locomotion.stepVerticalAndGait(
          frameDt,
          groundHeight:
              seat?.groundY ??
              _walkSpace.groundHeightAt(_rig.eyeCenter.x, _rig.eyeCenter.z),
          standingEyeHeight: seat?.seatedEyeOffset,
        );
        _rig.eyeCenter.y = gait.eyeY;
      }
    }

    _rememberWalkablePosition();

    // 2. Static rooms and world-locked UI feedback.
    if (_npcChanges == null) _syncNpcMicrophone();
    final focusedNpcNow =
        (!_hasWorldModal && !_gamepadLaserActive && _bindings.onNpcAction != null)
        ? _findNativeFocusedNpc()
        : null;
    if (!_gamepadLaserActive) {
      final nextFocusedNpcId = focusedNpcNow?.id;
      if (nextFocusedNpcId != _focusedNpcId) {
        _focusedNpcId = nextFocusedNpcId;
        if (focusedNpcNow != null && mounted) {
          final hint =
              '${focusedNpcNow.displayName} · X: ${_npcVoiceAction(focusedNpcNow.id).caption} · Y: Otra idea';
          if (_statusMessage != hint) {
            _batchUi(() => _statusMessage = hint);
          }
        }
      }
    }
    // Continuous object-type & interaction detection (shared by button A,
    // bottom contextual pill, and primary-action dispatch).
    if (!_gamepadLaserActive) {
      final focusedSeatHit = !_hasWorldModal
          ? _findFocusedSeatWithDistance()
          : null;
      _focusedSeat = focusedSeatHit?.seat;
      _focusedSeatDistance = focusedSeatHit?.distance;
    }
    final activeRoom = _walkSpace.roomAt(_rig.eyeCenter.x, _rig.eyeCenter.z);
    _maybeEmitLocalPoseSample(activeRoom);
    if (_controllerRoomId != activeRoom?.id) {
      _controllerRoomId = activeRoom?.id;
      _insideActionRoom =
          activeRoom != null &&
          _worldBuilder.ecosystemLayout.portals.any(
            (p) => p.room.id == activeRoom.id,
          );
    }
    final insideRoom = _insideActionRoom
        ? _ecosystemRoomForCurrentSpace()
        : null;
    final focusedNpcDist = focusedNpcNow == null
        ? null
        : math.sqrt(
            math.pow(focusedNpcNow.x - _rig.eyeCenter.x, 2) +
                math.pow(focusedNpcNow.z - _rig.eyeCenter.z, 2),
          );
    final focusedRemoteUserHit = !_hasWorldModal
        ? _findFocusedRemoteUserWithDistance()
        : null;
    final library = _library;
    final libraryInFront =
        !_libraryHiddenByUser && _isLibraryInFrontOfViewer();
    final libraryDist = library == null
        ? 4.5
        : _rig.eyeCenter.distanceTo(library.worldPosition);
    final hoveredNode = _hoveredNode;
    final hoveredDist =
        _estimatedDistanceToHoveredTarget(
          room: _hoveredRoom,
          exhibit: _hoveredExhibit,
          pedestal: _hoveredPedestal,
          waypoint: _hoveredWaypoint,
          isLibrary: _hoveredLibrary,
        ) ??
        _hoveredHitDistance;
    _focusedTarget = _hasWorldModal
        ? null
        : HomeWorldInteractionResolver.resolve(
            seatedSeat: _seatedSeat,
            focusedSeat: _focusedSeat,
            focusedSeatDistance: _focusedSeatDistance,
            focusedNpcId: focusedNpcNow?.id,
            focusedNpcName: focusedNpcNow?.displayName,
            focusedNpcDistance: focusedNpcDist,
            focusedNpcGuideSteps: focusedNpcNow?.guideSteps ?? const [],
            npcCurrentlyTalking:
                focusedNpcNow != null &&
                _nativeTalkingNpc?.id == focusedNpcNow.id,
            npcLiveText: focusedNpcNow == null
                ? null
                : _activeNpcLiveText(focusedNpcNow.id),
            npcVoiceCaption: focusedNpcNow == null
                ? null
                : _npcVoiceAction(focusedNpcNow.id).caption,
            focusedRemoteUserId: focusedRemoteUserHit?.user.peerId,
            focusedRemoteUserName: focusedRemoteUserHit?.user.displayName,
            focusedRemoteUserZone: focusedRemoteUserHit?.user.zoneName,
            focusedRemoteUserDistance: focusedRemoteUserHit?.distance,
            libraryInFront: libraryInFront,
            libraryDpadFocusActive: _libraryDpadFocusActive,
            libraryDistanceMeters: libraryDist,
            remoteLaserOwnsTarget:
                (_remoteLaserMode || _gamepadLaserActive) &&
                _remoteLaserHitsTarget,
            hoveredLaserAction: _hoveredAction,
            hitNode: hoveredNode,
            hitDistance: hoveredDist,
            hitIsLibrary: _hoveredLibrary,
            hitExhibit: _hoveredExhibit,
            hitPedestal: _hoveredPedestal,
            hitRoom: _hoveredRoom,
            hitWaypoint: _hoveredWaypoint,
            insideActionRoom: insideRoom,
          );
    final nextPrompt = (!_hasWorldModal && _hudHidden)
        ? _focusedTarget?.contextualPrompt
        : null;
    _syncControllerActions(onFrame: true);
    if (_contextualActionPrompt.value != nextPrompt) {
      _contextualActionPrompt.value = nextPrompt;
    }
    // Release native talking lock gracefully if the player walks away (> 5.6m).
    final nativeTalking = _nativeTalkingNpc;
    if (nativeTalking != null && !_npcOpen && _npcWithMicrophone == null) {
      final dx = nativeTalking.position.x - _rig.eyeCenter.x;
      final dz = nativeTalking.position.z - _rig.eyeCenter.z;
      if (dx * dx + dz * dz > 5.6 * 5.6 &&
          _focusedNpcId != nativeTalking.id) {
        _worldBuilder.setVisitorTalking(null);
        _nativeTalkingNpc = null;
      }
    }
    final activeNpcId = _nativeTalkingNpc?.id ?? _activeNpc?.id;
    final activeNpcText = _activeNpcLiveText(activeNpcId);
    final immersion =
        (_hasWorldModal || _isDemoActive || _isEnteringDemo || !_hudHidden ||
            _libraryDrag.active || _panelInput.visible)
        ? null
        : HomeRoomPortalImmersion.evaluate(
            eyeX: _rig.eyeCenter.x,
            eyeZ: _rig.eyeCenter.z,
            portals: _worldBuilder.ecosystemLayout.portals,
          );
    _updatePortalImmersion(
      immersion,
      dt.isFinite ? dt.clamp(0.0, 0.1) : 0.0,
    );
    _worldBuilder.tick(
      _time,
      eyePosition: _rig.eyeCenter,
      viewerForward: _rig.forward,
      hoveredWaypoint: _hoveredWaypoint,
      hoveredPedestal: _hoveredPedestal,
      onVisitorGreeted: _bindings.onVisitorGreeted == null
          ? null
          : (pos) => _bindings.onVisitorGreeted!(pos, _rig),
      hideBarkBubble: _hasWorldModal,
      canTalkToVisitors: _bindings.onNpcAction != null,
      activeTalkingNpcId: activeNpcId,
      activeTalkingNpcText: activeNpcText,
      activeNpcSpeakingTts:
          activeNpcId != null && (_bindings.npcSpeakingTts?.call() ?? false),
      activeNpcBusy:
          activeNpcId != null && (_bindings.npcBusy?.call() ?? false),
      activeImmersion: immersion,
    );
    if (!_panelInput.visible && !_libraryDrag.active) {
      _checkDirectHandProximityTouch();
    }
    _itzliPanel?.update(dt);
    _roomPanel?.update(dt);
    _optionsPanel?.update(dt);
    _npcPanel?.update(dt);
    if (_library != null) {
      _library!.root.visible = !_hasWorldModal && !_libraryHiddenByUser;
    }

    // 3. Update 3D Controller & Full 3D Laser Beam (Physical Controller ZR
    //    Laser OR 2nd Smartphone Remote Controller).
    final gamepadLaserOn =
        !_isRemoteConnected &&
        !_panelInput.visible &&
        !_assistantCapturing &&
        _gamepadMotion.pointerActive &&
        _gamepadMotion.pointerSource == VrInputSource.gamepad;
    if (_gamepadLaserActive != gamepadLaserOn) {
      _gamepadLaserActive = gamepadLaserOn;
      if (!gamepadLaserOn) {
        _lastGamepadLaserRay = null;
        _lastLaserHoverKey = null;
        _laserPointer.visible = false;
        _laserPointer.setLaserBeamActive(false);
        _laserPointer.setHoveringInteractive(false);
        _laserPointer.setHit(point: null, eye: _rig.eyeCenter);
        if (_remoteLaserHitsTarget) {
          _batchUi(() => _remoteLaserHitsTarget = false);
        }
      }
    }
    final isKs31Split =
        VrMiniControllerSettings.instance.detectedController.value.isSplitPair;
    if (gamepadLaserOn) {
      final gRay = _homeGamepad.pointerRay(_rig);
      if (gRay != null) {
        final dir = gRay.direction.normalized();
        final q = _quaternionFromForward(dir);
        _laserPointer.rootNode.visible = true;
        _laserPointer.controllerMeshNode.visible = false;
        _laserPointer.visible = true;
        _laserPointer.setLaserBeamActive(true);
        final (laserOrigin, laserDir) = _laserPointer.update(
          cameraRig: _rig.cameraRig,
          orientation: q,
          forwardDirection: dir,
          isTriggerPressed: _gamepadTriggerVisualHeld,
          dt: dt,
        );
        final castRay = vm.Ray.originDirection(laserOrigin, laserDir);
        _lastGamepadLaserRay = castRay;
        final surface = _scene.raycast(
          castRay,
          maxDistance: _laserReticleRange,
        );
        _laserPointer.setHit(
          point: surface?.worldPoint,
          normal: surface?.worldNormal,
          eye: _rig.eyeCenter,
        );
        _checkLaserIntersection(
          laserOrigin,
          laserDir,
          surfaceHitDistance: surface?.distance,
        );
      }
    } else if (_isRemoteConnected && !isKs31Split && !_panelInput.visible) {
      final state = _remoteController.latestState;
      final hasLaserAim =
          state.laserX.abs() > 0.04 || state.laserY.abs() > 0.04;
      _laserPointer.controllerMeshNode.visible = true;
      final isLaser = _syncRemotePointerFeedback(state);
      _laserPointer.setStickDeflection(
        hasLaserAim ? state.laserX : state.stickX,
        hasLaserAim ? state.laserY : state.stickY,
        lookX: state.lookX,
        lookY: state.lookY,
      );

      _remotePointer.resolve(state: state, rig: _rig);
      final (laserOrigin, laserDir) = _laserPointer.update(
        cameraRig: _rig.cameraRig,
        orientation: _remotePointer.orientation,
        forwardDirection: _remotePointer.forward,
        // Acoustic echo range does not identify the other phone. Preserve
        // the 3DoF arm model until a calibrated optical mount supplies pose.
        isTriggerPressed: state.btnA || state.isTriggerPressed,
        dt: dt,
      );

      // Full continuous 3D laser beam extending from hand to the touched surface.
      if (isLaser) {
        final surface = _scene.raycast(
          vm.Ray.originDirection(laserOrigin, laserDir),
          maxDistance: _laserReticleRange,
        );
        _laserPointer.setHit(
          point: surface?.worldPoint,
          normal: surface?.worldNormal,
          eye: _rig.eyeCenter,
        );
        _checkLaserIntersection(
          laserOrigin,
          laserDir,
          surfaceHitDistance: surface?.distance,
        );
      } else {
        if (_remoteLaserHitsTarget) {
          _batchUi(() => _remoteLaserHitsTarget = false);
        }
        _modalLaserTarget = null;
        _lastLaserHoverKey = null;
        _laserPointer.setHoveringInteractive(false);
        _laserPointer.setHit(point: null, eye: _rig.eyeCenter);
        if (_modalLaserTriggerQueued) {
          _modalLaserTriggerQueued = false;
          _handleRemoteTrigger(controller: VrInputSource.remotePhone);
        }
      }
    } else if (isKs31Split) {
      _laserPointer.controllerMeshNode.visible = false;
      _laserPointer.visible = false;
      _laserPointer.setLaserBeamActive(false);
      _laserPointer.setHoveringInteractive(false);
      _laserPointer.setHit(point: null, eye: _rig.eyeCenter);
    }
  }

  static vm.Quaternion _quaternionFromForward(vm.Vector3 forward) {
    final w = 1.0 - forward.z;
    if (w < 1e-8) return vm.Quaternion(1, 0, 0, 0);
    return vm.Quaternion(forward.y, -forward.x, 0, w)..normalize();
  }

  void _checkLaserIntersection(
    vm.Vector3 origin,
    vm.Vector3 dir, {
    double? surfaceHitDistance,
  }) {
    if (_hasWorldModal) {
      final hit = _worldModalReady
          ? _scene.raycast(
              vm.Ray.originDirection(origin, dir),
              where: _worldModalOwnsInteractiveNode,
            )
          : null;
      _modalLaserTarget = hit?.node;
      final target = _modalLaserTarget;
      _laserPointer.setHoveringInteractive(target != null);
      if (_remoteLaserHitsTarget != (target != null)) {
        _batchUi(() => _remoteLaserHitsTarget = target != null);
      }
      if (target != null) {
        _handleWorldModalHover(target);
      }
      if (_modalLaserTriggerQueued) {
        _modalLaserTriggerQueued = false;
        if (target != null) {
          _handleWorldModalSelect(target);
        } else {
          _activateWorldModalFocused();
        }
      }
      return;
    }

    if (_library != null || _worldBuilder.pedestals.isEmpty) {
      final castRay = vm.Ray.originDirection(origin, dir);
      final hit = _scene.raycast(castRay, where: _homeRaycastCandidate);
      final interactiveNode =
          (hit != null && !_worldBuilder.blocksPointer(hit.node))
          ? hit.node
          : null;
      final blockerDist = hit?.distance ?? surfaceHitDistance ?? double.infinity;

      // Also raycast nearby NPC visitors & interactive seats around the user so
      // pointing the 3D laser beam at ANY character or bench highlights them!
      final laserNpcHit = _bindings.onNpcAction != null
          ? _worldBuilder.pickVisitorPart(ray: castRay)
          : null;
      final laserNpc = laserNpcHit?.visitor ??
          (_bindings.onNpcAction != null && interactiveNode == null
              ? _worldBuilder.findFocusedVisitor(
                  origin,
                  dir,
                  maxDistance: 4.0,
                  minForwardDot: 0.985,
                )
              : null);
      final laserNpcDist = laserNpc == null
          ? double.infinity
          : (laserNpcHit != null
                ? origin.distanceTo(laserNpcHit.hitPoint)
                : math.sqrt(
                    math.pow(laserNpc.x - origin.x, 2) +
                        math.pow(laserNpc.z - origin.z, 2),
                  ));
      final npcHitCloser =
          laserNpc != null && laserNpcDist <= blockerDist + 0.35;

      HomeInteractiveSeat? laserSeat;
      var laserSeatDist = double.infinity;
      if (_seatedSeat == null && !npcHitCloser && interactiveNode == null) {
        for (final seat in _worldBuilder.ecosystemLayout.seats) {
          final d = seat.rayIntersects(origin, dir, maxDistance: 5.0);
          if (d != null && d < laserSeatDist) {
            laserSeatDist = d;
            laserSeat = seat;
          }
        }
      }
      final seatHitCloser =
          laserSeat != null && laserSeatDist <= blockerDist + 0.35;

      final prop = interactiveNode == null
          ? null
          : _worldBuilder.interactiveProps?.itemForNode(interactiveNode);
      final room = interactiveNode == null
          ? null
          : _worldBuilder.roomFor(interactiveNode);
      final exhibit = interactiveNode == null
          ? null
          : _worldBuilder.exhibitFor(interactiveNode);
      final mural = interactiveNode == null
          ? null
          : _worldBuilder.muralFor(interactiveNode);
      final hasAnyInteractive =
          interactiveNode != null || npcHitCloser || seatHitCloser;

      _laserPointer.setHoveringInteractive(hasAnyInteractive);
      if (_remoteLaserHitsTarget != hasAnyInteractive) {
        _batchUi(() => _remoteLaserHitsTarget = hasAnyInteractive);
      }

      String? hoverKey;
      if (npcHitCloser) {
        _hoveredNode = null;
        _hoveredRoom = null;
        _hoveredExhibit = null;
        _hoveredLibrary = false;
        _focusedNpcId = laserNpc.id;
        _hoveredAction = 'Hablar';
        hoverKey = 'npc:${laserNpc.id}';
        final message = '🎯 ${laserNpc.displayName} · A o R: Hablar';
        if (_statusMessage != message) {
          _batchUi(() => _statusMessage = message);
        }
      } else if (interactiveNode != null) {
        _hoveredNode = interactiveNode;
        _hoveredRoom = room;
        _hoveredExhibit = exhibit;
        _hoveredLibrary = _library?.owns(interactiveNode) == true;
        _hoveredHitDistance = hit?.distance;
        _hoveredAction = _library?.isMoveHandle(interactiveNode) == true
            ? 'Mover 3D'
            : room != null
            ? 'Entrar'
            : mural != null
            ? 'Leer mural'
            : exhibit != null
            ? 'Abrir'
            : prop != null
            ? 'Interactuar'
            : 'Elegir';
        _library?.hover(interactiveNode);
        if (room != null) {
          hoverKey = 'room:${room.id}';
          _announceRoom(room);
        } else if (mural != null) {
          hoverKey = 'mural:${mural.id}';
          final message =
              '📰 ${mural.title} (${mural.regionLabel}) · A o R: leer / Browser VR';
          if (_statusMessage != message) {
            _batchUi(() => _statusMessage = message);
          }
        } else if (exhibit != null) {
          hoverKey = 'exhibit:${exhibit.demoId}';
          final message = '🎯 ${exhibit.title} · A o R: abrir experiencia';
          if (_statusMessage != message) {
            _batchUi(() => _statusMessage = message);
          }
        } else if (prop != null) {
          hoverKey = 'prop:${prop.id}';
          final message = '🎯 ${prop.displayName} · A o R: interactuar';
          if (_statusMessage != message) {
            _batchUi(() => _statusMessage = message);
          }
        } else {
          hoverKey = 'node:${interactiveNode.name}';
        }
      } else if (seatHitCloser) {
        _hoveredNode = null;
        _hoveredRoom = null;
        _hoveredExhibit = null;
        _hoveredLibrary = false;
        _focusedSeat = laserSeat;
        _focusedSeatDistance = laserSeatDist;
        _hoveredAction = 'Sentarse';
        hoverKey = 'seat:${laserSeat.label}';
        final message = '🎯 ${laserSeat.label} · A o R: Sentarse';
        if (_statusMessage != message) {
          _batchUi(() => _statusMessage = message);
        }
      } else {
        _hoveredNode = null;
        _hoveredRoom = null;
        _hoveredExhibit = null;
        _hoveredLibrary = false;
        _hoveredAction = null;
      }

      if (hoverKey != null && hoverKey != _lastLaserHoverKey) {
        _lastLaserHoverKey = hoverKey;
        unawaited(
          VrKs31Haptics.pulse(
            VrHapticPattern.hoverTick,
            hand: VrHapticHand.right,
          ),
        );
      } else if (hoverKey == null) {
        _lastLaserHoverKey = null;
      }

      if (_modalLaserTriggerQueued) {
        _modalLaserTriggerQueued = false;
        if (npcHitCloser) {
          _engageNativeNpcBubble(laserNpc);
        } else if (_grabLibrary(interactiveNode, VrInputSource.remotePhone)) {
          return;
        } else if (interactiveNode != null) {
          _onSelect(interactiveNode);
        } else if (seatHitCloser) {
          _sitOnSeat(laserSeat);
        } else {
          _handleRemoteTrigger();
        }
      }
      return;
    }

    PortalPedestal? closestPedestal;
    double minPedDist = 0.55;

    for (final p in _worldBuilder.pedestals) {
      final toTarget = p.position - origin;
      final t = toTarget.dot(dir);
      if (t > 0.3 && t < 12.0) {
        final closestPoint = origin + (dir * t);
        final dist = (p.position - closestPoint).length;
        if (dist < minPedDist) {
          minPedDist = dist;
          closestPedestal = p;
        }
      }
    }

    if (closestPedestal != null) {
      _laserPointer.setHoveringInteractive(true);
      if (_hoveredPedestal != closestPedestal) {
        _bindings.onSound?.call(VrHomeSound.hover);
        _batchUi(() {
          _hoveredPedestal = closestPedestal;
          _hoveredWaypoint = null;
          _statusMessage =
              '🎯 Láser: ${closestPedestal!.title} (Pulsa A o R)';
        });
        HapticFeedback.selectionClick();
      }
      return;
    }

    FloorWaypoint? closestWp;
    double minWpDist = 0.75;

    for (final wp in _worldBuilder.waypoints) {
      final toTarget = wp.position - origin;
      final t = toTarget.dot(dir);
      if (t > 0.3 && t < 12.0) {
        final closestPoint = origin + (dir * t);
        final dist = (wp.position - closestPoint).length;
        if (dist < minWpDist) {
          minWpDist = dist;
          closestWp = wp;
        }
      }
    }

    if (closestWp != null) {
      _laserPointer.setHoveringInteractive(true);
      if (_hoveredWaypoint != closestWp) {
        _batchUi(() {
          _hoveredWaypoint = closestWp;
          _hoveredPedestal = null;
          _statusMessage =
              '🎯 Láser: ${closestWp!.name} (Pulsa A o R para saltar)';
        });
        HapticFeedback.selectionClick();
      }
    } else {
      _laserPointer.setHoveringInteractive(false);
      if (_hoveredWaypoint != null || _hoveredPedestal != null) {
        _batchUi(() {
          _hoveredWaypoint = null;
          _hoveredPedestal = null;
        });
      }
    }
  }

  // ─── Look & Resolution Switchers ───────────────────────────────────

  void _cycleVisualLook() {
    _batchUi(() {
      if (_currentLook == VrLook.cyberpunk) {
        _currentLook = VrLook.stellar;
        _lookName = '🌌 Nebulosa Estelar';
      } else if (_currentLook == VrLook.stellar) {
        _currentLook = VrLook.cinematic;
        _lookName = '🎬 Cinematográfica';
      } else if (_currentLook == VrLook.cinematic) {
        _currentLook = VrLook.night;
        _lookName = '🌙 Espacio Profundo';
      } else {
        _currentLook = VrLook.cyberpunk;
        _lookName = '⚡ Cyberpunk Neón';
      }
      _statusMessage = 'Ajuste visual: $_lookName';
      HapticFeedback.mediumImpact();
    });
  }

  void _toggleResolution() {
    _batchUi(() {
      if (_qualityPreset.tier == VrQualityTier.ultra) {
        _qualityPreset = VrQualityPreset.medium;
        _statusMessage = 'Nivel: MEDIUM 1.0x · Resolución nativa';
      } else if (_qualityPreset.tier == VrQualityTier.medium ||
          _qualityPreset.tier == VrQualityTier.low) {
        _qualityPreset = VrQualityPreset.high;
        _statusMessage = 'Nivel: STANDARD 1.0x (Equilibrado Nativo)';
      } else {
        _qualityPreset = VrQualityPreset.ultra;
        _statusMessage = 'Nivel: PRO 1.15x (Supersampling Máxima Nitidez)';
      }
      final enableShadows =
          _qualityPreset.tier == VrQualityTier.high ||
          _qualityPreset.tier == VrQualityTier.ultra;
      _worldBuilder.setShadowsEnabled(
        enableShadows,
        shadowMapResolution: _qualityPreset.shadowMapResolution,
        bakedArchitecture: _qualityPreset.tier == VrQualityTier.low,
        qualityTier: _qualityPreset.tier,
      );
      HapticFeedback.selectionClick();
    });
  }

  // ─── Gaze & Selection Handlers ─────────────────────────────────────

  void _onHover(Node? node) {
    if (_libraryDrag.active || _panelInput.visible) return;
    // The laser owns pointing only while actively hitting an interactive target.
    // Holding the phone flat as a gamepad yields hover back to head gaze.
    if (_gamepadLaserActive ||
        shouldLaserOwnHomeHover(
          isRemoteConnected: _isRemoteConnected,
          remoteLaserMode: _remoteLaserMode,
          remoteLaserHitsTarget: _remoteLaserHitsTarget,
        )) {
      return;
    }
    if (_hasWorldModal) {
      _handleWorldModalHover(node);
      final label = _worldModalFocusedLabel;
      if (label != null && _statusMessage != label) {
        _batchUi(() => _statusMessage = label);
      }
      return;
    }
    final room = _worldBuilder.roomFor(node);
    final exhibit = _worldBuilder.exhibitFor(node);
    final mural = _worldBuilder.muralFor(node);
    final isLibraryNode = node != null && _library?.owns(node) == true;
    final isLibraryMoveHandle =
        node != null && _library?.isMoveHandle(node) == true;
    final waypoint = _waypointForNode(node);
    final pedestal = _pedestalForNode(node);
    _hoveredNode = node;
    _hoveredHitDistance = _estimatedDistanceToHoveredTarget(
      room: room,
      exhibit: exhibit,
      pedestal: pedestal,
      waypoint: waypoint,
      isLibrary: isLibraryNode || isLibraryMoveHandle,
    );
    _hoveredRoom = room;
    _hoveredExhibit = exhibit;
    _hoveredLibrary = isLibraryNode;
    _hoveredWaypoint = waypoint;
    _hoveredPedestal = pedestal;
    _hoveredAction = room != null
        ? 'Entrar'
        : mural != null
        ? 'Leer mural'
        : (exhibit != null || pedestal != null)
        ? 'Abrir'
        : waypoint != null
        ? 'Ir allí'
        : isLibraryMoveHandle
        ? 'Mover 3D'
        : isLibraryNode
        ? 'Elegir'
        : null;
    if (mural != null) {
      final muralMsg =
          '📰 ${mural.title} (${mural.regionLabel}) · A: leer o Browser VR';
      if (_statusMessage != muralMsg) {
        _batchUi(() => _statusMessage = muralMsg);
      }
      return;
    }
    if (isLibraryMoveHandle) {
      const moveHint = 'Mantén Pinch o pulsa A para mover la pantalla';
      if (_statusMessage != moveHint) {
        _batchUi(() => _statusMessage = moveHint);
      }
      return;
    }
    if (room != null) {
      _library?.hover(null);
      _announceRoom(room);
      return;
    }
    if (_library != null) {
      if (isLibraryNode) {
        _libraryDpadFocusActive = false;
        _library!.hover(node);
      } else if (!_libraryDpadFocusActive) {
        _library!.hover(node);
      }
      if (exhibit != null) {
        final message = '${exhibit.title} · A: abrir experiencia';
        if (_statusMessage != message) _batchUi(() => _statusMessage = message);
      } else if (waypoint != null) {
        final message = 'Saltar a: ${waypoint.name} · A: ir allí';
        if (_statusMessage != message) _batchUi(() => _statusMessage = message);
      } else if (pedestal != null) {
        final message = '${pedestal.title} · A: abrir experiencia';
        if (_statusMessage != message) _batchUi(() => _statusMessage = message);
      }
      return;
    }

    if (node == null) {
      if (_hoveredPedestal != null || _hoveredWaypoint != null) {
        _batchUi(() {
          _hoveredPedestal = null;
          _hoveredWaypoint = null;
          _statusMessage = !_hasAssistant
              ? 'Zona: $_currentZoneName · Explora las experiencias'
              : 'Zona: $_currentZoneName · Abre ${_bindings.assistantTitle}';
        });
      }
      return;
    }

    for (final wp in _worldBuilder.waypoints) {
      if (node.name.contains(wp.id)) {
        if (_hoveredWaypoint != wp) {
          _batchUi(() {
            _hoveredWaypoint = wp;
            _hoveredPedestal = null;
            _statusMessage =
                'Saltar a: ${wp.name} (Mantén mirada o pulsa el gatillo)';
          });
          HapticFeedback.selectionClick();
        }
        return;
      }
    }

    for (final p in _worldBuilder.pedestals) {
      if (node.name.contains(p.demoId)) {
        if (_hoveredPedestal != p) {
          _batchUi(() {
            _hoveredPedestal = p;
            _hoveredWaypoint = null;
            _statusMessage =
                '${p.title} · ${p.subtitle} (Mantén mirada o toca visor para entrar)';
          });
          HapticFeedback.selectionClick();
          _bindings.onSound?.call(VrHomeSound.hover);
        }
        return;
      }
    }
  }

  void _announceRoom(VrHomeEcosystemRoom room) {
    final message = '${room.title} · A: explorar en VR';
    if (_statusMessage != message) _batchUi(() => _statusMessage = message);
  }

  void _onSelect(Node node) {
    if (_libraryDrag.active || _panelInput.visible) return;
    if (_hasWorldModal) {
      _bindings.onSound?.call(VrHomeSound.click);
      _handleWorldModalSelect(node);
      return;
    }
    if (_worldBuilder.blocksPointer(node)) return;
    _bindings.onSound?.call(VrHomeSound.open);
    final room = _worldBuilder.roomFor(node);
    if (room != null) {
      unawaited(_enterRoomSpaceDirectly(room));
      return;
    }
    final mural = _worldBuilder.muralFor(node);
    if (mural != null) {
      _bindings.onWallMuralSelected?.call(context, mural);
      return;
    }
    final exhibit = _worldBuilder.exhibitFor(node);
    if (exhibit != null) {
      if (_bindings.onExhibitSelected?.call(context, exhibit) == true) {
        return;
      }
      _openDemoById(exhibit.demoId, exhibit.title);
      return;
    }
    final prop = _worldBuilder.interactiveProps?.itemForNode(node);
    if (prop != null) {
      prop.triggerSecondaryAction();
      HapticFeedback.mediumImpact();
      _batchUi(() {
        _statusMessage =
            '✨ Láser · ${prop.displayName} brilla y gira en tu plaza';
      });
      return;
    }
    if (_library != null) {
      if (_library!.isMoveHandle(node)) {
        _batchUi(() {
          _statusMessage =
              'Mantén Pinch o pulsa A sobre la barra para mover la pantalla 3D';
        });
        return;
      }
      if (_library!.owns(node)) {
        _library!.select(node);
        return;
      }
    }

    if (_hoveredWaypoint != null && node.name.contains(_hoveredWaypoint!.id)) {
      final wp = _hoveredWaypoint!;
      _locomotion.startJump(
        from: _rig.eyeCenter,
        to: vm.Vector3(wp.position.x, 1.60, wp.position.z),
        targetName: wp.name,
      );
      return;
    }

    if (_hoveredPedestal != null &&
        node.name.contains(_hoveredPedestal!.demoId)) {
      final p = _hoveredPedestal!;
      HapticFeedback.heavyImpact();
      _openDemo(_previewPedestal(p));
    }
  }

  DemoPreviewData _previewPedestal(PortalPedestal pedestal) =>
      _bindings.preview(
        demoId: pedestal.demoId,
        title: pedestal.title,
        subtitle: pedestal.subtitle,
        color: pedestal.color,
      );

  void _openDemoById(String demoId, String title) {
    PortalPedestal? pedestal;
    for (final candidate in _worldBuilder.pedestals) {
      if (candidate.demoId == demoId) {
        pedestal = candidate;
        break;
      }
    }
    _openDemo(
      pedestal != null
          ? _previewPedestal(pedestal)
          : _bindings.preview(demoId: demoId, title: title),
    );
  }

  HomePanelPlacement? _modalPlacement() {
    final placement = _walkSpace.placePanel(
      eye: _rig.eyeCenter,
      forward: _rig.forward,
      distance: HomeSpatialMetrics.communicationDistance,
      width: 1.56,
    );
    if (placement == null && mounted) {
      _batchUi(
        () => _statusMessage =
            'Acércate al centro de la sala para abrir la ficha',
      );
    }
    return placement;
  }

  void _openDemo(DemoPreviewData data) {
    if (!mounted || _isEnteringDemo || _isDemoActive) return;
    if (_locomotion.isJumping) {
      _demoAfterJump = data;
      _batchUi(() => _statusMessage = 'Abriendo ${data.title} al llegar');
      return;
    }
    unawaited(_enterDemo(data));
  }

  Future<void> _enterDemo(DemoPreviewData data) async {
    if (!mounted || _isEnteringDemo || _isDemoActive) return;
    _isEnteringDemo = true;
    _locomotion.suspendSmoothLocomotion();
    _remoteLaserHitsTarget = false;
    _modalLaserTriggerQueued = false;
    _modalLaserTarget = null;
    _batchUi(() {
      _isDemoActive = true;
      _statusMessage = 'Abriendo ${data.title}…';
    });
    HapticFeedback.heavyImpact();

    Object? openError;
    try {
      // Allow the host to fade in a subtle translucent portal veil over both
      // eyes BEFORE suspending Home's 3D GPU surface so there is zero black flash.
      if (_bindings.onBeforeSuspendForLaunch != null) {
        await _bindings.onBeforeSuspendForLaunch!(context, data);
        if (!mounted) return;
      }
      // The Home owns a live flutter_scene surface and head tracker.
      // Release those producers before creating a demo surface so a
      // low-memory Android phone never renders two VR worlds concurrently.
      _suspendHomeProducers();
      if (!mounted) return;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;

      await _bindings.onLaunch(context, data);
    } catch (error, stackTrace) {
      openError = error;
      debugPrint('Could not open ${data.demoId}: $error\n$stackTrace');
    } finally {
      _isEnteringDemo = false;
      if (mounted) {
        _portalRearm.block(data.demoId, _rig.forward);
        _batchUi(() {
          _isDemoActive = false;
          // A failed local package validation must not disappear into a hidden
          // headset HUD. Expose the existing recovery controls and message.
          if (openError != null) _hudHidden = false;
          _statusMessage = openError == null
              ? 'Regresaste de ${data.title}'
              : 'No se pudo abrir ${data.title} · Vuelve a seleccionar la experiencia';
          _hoveredPedestal = null;
          _hoveredWaypoint = null;
        });
        _resumeHomeProducers();
        _bindings.onAfterResumeFromLaunch?.call();
      }
    }
  }

  bool _worldModalOwnsInteractiveNode(Node node) {
    if (_roomController.isOpen) {
      return _roomPanel?.ownsInteractiveNode(node) ?? false;
    }
    if (_optionsOpen) {
      return _optionsPanel?.ownsInteractiveNode(node) ?? false;
    }
    if (_itzliOpen) {
      return !_assistantCapturing &&
          (_itzliPanel?.ownsInteractiveNode(node) ?? false);
    }
    if (_npcOpen) {
      return _npcPanel?.ownsInteractiveNode(node) ?? false;
    }
    return false;
  }

  bool _gazeFilter(Node node) {
    if (!_hudHidden) return false; // Preparation controls are touch-only 2D UI.
    if (_hasWorldModal) return _worldModalOwnsInteractiveNode(node);
    // Timed gaze dwell is disabled while a remote controller is connected, so
    // re-arm blocking must not hide a card from explicit button A re-entry.
    final blockedId = _isRemoteConnected ? null : _portalRearm.blockedId;
    if (_worldBuilder.blocksPointer(node)) return true;
    final exhibit = _worldBuilder.exhibitFor(node);
    if (exhibit != null) return exhibit.demoId != blockedId;
    if (_worldBuilder.muralFor(node) != null) return true;
    final room = _worldBuilder.roomFor(node);
    if (room != null) return 'room:${room.id}' != blockedId;
    if (_library?.isMoveHandle(node) ?? false) return true;
    return (_library?.owns(node) ?? false) &&
        (blockedId == null || _library!.routeFor(node) != blockedId);
  }

  /// Include opaque architecture so a ray cannot select through a room wall.
  bool _homeRaycastCandidate(Node node) =>
      _worldBuilder.blocksPointer(node) ||
      _worldBuilder.ownsExhibitNode(node) ||
      _worldBuilder.ownsMuralNode(node) ||
      _worldBuilder.ownsRoomNode(node) ||
      (_worldBuilder.interactiveProps?.ownsNode(node) ?? false) ||
      (_library?.isMoveHandle(node) ?? false) ||
      (_library?.owns(node) ?? false);

  bool _libraryWasWallSnapped = false;
  VrSceneHandPoseBridge? _handBridge;
  final Node _npcEarGrabAnchor = Node(name: 'home_npc_ear_grab_anchor');
  String? _pulledEarNpcId;
  double _pulledEarSide = 1.0;
  DateTime _lastNpcPlayfulReactionAt = DateTime.fromMillisecondsSinceEpoch(0);
  String? _lastProximityTouchedNpcId;
  DateTime _lastProximityTouchAt = DateTime.fromMillisecondsSinceEpoch(0);

  Node? _pickCustomPinchGrabTarget(
    vm.Ray pickRay,
    vm.Vector3? handWorldPosition,
  ) {
    if (!_hudHidden || _hasWorldModal) return null;
    // 1. Grabbable 3D plaza planters, ceramics, and floating relics.
    final prop = _worldBuilder.interactiveProps?.pick(
      ray: pickRay,
      handWorldPosition: handWorldPosition,
    );
    if (prop != null) return prop.root;

    // 2. Playful NPC ear-pull grab (direct reach or distant ray pinch on ears).
    final npcHit = _worldBuilder.pickVisitorPart(
      ray: pickRay,
      handWorldPosition: handWorldPosition,
    );
    if (npcHit != null && npcHit.part == HomeNpcBodyPart.ears) {
      _npcEarGrabAnchor.localTransform = vm.Matrix4.translationValues(
        npcHit.hitPoint.x,
        npcHit.hitPoint.y,
        npcHit.hitPoint.z,
      );
      _pulledEarNpcId = npcHit.visitor.id;
      _pulledEarSide = npcHit.side;
      return _npcEarGrabAnchor;
    }
    return null;
  }

  void _handleHomeHandPinchEvent(
    VrPinchEvent event,
    vm.Ray pickRay,
    vm.Vector3? handWorldPosition,
  ) {
    if (!mounted ||
        !_hudHidden ||
        _hasWorldModal ||
        event.finger != VrPinchFinger.indexFinger) {
      return;
    }
    if (event.kind == VrPinchGestureKind.doubleTap) {
      // Secondary Click (Double Pinch): spin/glow props or playfully tease NPC!
      final prop = _worldBuilder.interactiveProps?.pick(
        ray: pickRay,
        handWorldPosition: handWorldPosition,
      );
      if (prop != null) {
        prop.triggerSecondaryAction();
        HapticFeedback.mediumImpact();
        _bindings.onSound?.call(VrHomeSound.open);
        _batchUi(() {
          _statusMessage =
              '✨ Doble Pinch · ${prop.displayName} brilla y gira en tu plaza';
        });
        return;
      }
      final npcHit = _worldBuilder.pickVisitorPart(
        ray: pickRay,
        handWorldPosition: handWorldPosition,
      );
      if (npcHit != null) {
        final line = npcHit.part == HomeNpcBodyPart.ears
            ? _worldBuilder.reactToVisitorEarPull(
                npcHit.visitor.id,
                handWorldPosition: handWorldPosition ?? npcHit.hitPoint,
                pullStrength: 1.15,
                sideOverride: npcHit.side,
              )
            : _worldBuilder.reactToVisitorTouch(
                npcHit.visitor.id,
                viewerPosition: _rig.eyeCenter,
              );
        if (line != null) {
          _lastNpcPlayfulReactionAt = DateTime.now();
          HapticFeedback.mediumImpact();
          _bindings.onSound?.call(VrHomeSound.hover);
          _batchUi(() {
            _statusMessage = '😂 ${npcHit.visitor.displayName}: «$line»';
          });
        }
      }
      return;
    }

    if (event.kind == VrPinchGestureKind.tap) {
      final now = DateTime.now();
      if (now.difference(_lastNpcPlayfulReactionAt) <
          const Duration(milliseconds: 450)) {
        return;
      }
      final hoveringUi =
          _hoveredNode != null && !_worldBuilder.blocksPointer(_hoveredNode!);
      if (hoveringUi) return;
      final npcHit = _worldBuilder.pickVisitorPart(
        ray: pickRay,
        handWorldPosition: handWorldPosition,
      );
      if (npcHit != null) {
        final isEars = npcHit.part == HomeNpcBodyPart.ears;
        final line = isEars
            ? _worldBuilder.reactToVisitorEarPull(
                npcHit.visitor.id,
                handWorldPosition: handWorldPosition ?? npcHit.hitPoint,
                pullStrength: 0.95,
                sideOverride: npcHit.side,
              )
            : _worldBuilder.reactToVisitorTouch(
                npcHit.visitor.id,
                viewerPosition: _rig.eyeCenter,
              );
        if (line != null) {
          _lastNpcPlayfulReactionAt = now;
          HapticFeedback.selectionClick();
          _bindings.onSound?.call(VrHomeSound.hover);
          final icon = isEars ? '👂' : '👋';
          _batchUi(() {
            _statusMessage = '$icon ${npcHit.visitor.displayName}: «$line»';
          });
        }
      }
    }
  }

  void _checkDirectHandProximityTouch() {
    if (!mounted ||
        !_hudHidden ||
        _hasWorldModal ||
        _pulledEarNpcId != null ||
        _handBridge == null) {
      return;
    }
    final hands = _handBridge!.sampleTrackedHands();
    if (hands == null || !hands.hasTrackedHand) return;

    final now = DateTime.now();
    for (final sample in [hands.right, hands.left]) {
      if (sample == null || !sample.isTracked) continue;
      final handWorld = vrHeadRelativePointToWorld(
        _rig,
        sample.pinchTipHeadRelativeMeters,
      );
      // Pass a zero-length ray so only direct physical reach triggers touch!
      final hit = _worldBuilder.pickVisitorPart(
        ray: vm.Ray.originDirection(handWorld, vm.Vector3.zero()),
        handWorldPosition: handWorld,
      );
      if (hit == null) continue;
      final sameNpcCooldown = _lastProximityTouchedNpcId == hit.visitor.id
          ? const Duration(milliseconds: 2800)
          : const Duration(milliseconds: 900);
      if (now.difference(_lastProximityTouchAt) < sameNpcCooldown) {
        return;
      }
      final isEars = hit.part == HomeNpcBodyPart.ears;
      final line = isEars
          ? _worldBuilder.reactToVisitorEarPull(
              hit.visitor.id,
              handWorldPosition: handWorld,
              pullStrength: 0.85,
              sideOverride: hit.side,
              durationSeconds: 2.8,
            )
          : _worldBuilder.reactToVisitorTouch(
              hit.visitor.id,
              viewerPosition: _rig.eyeCenter,
            );
      if (line != null) {
        _lastProximityTouchedNpcId = hit.visitor.id;
        _lastProximityTouchAt = now;
        unawaited(
          VrKs31Haptics.pulse(
            VrHapticPattern.grab,
            hand: identical(sample, hands.left)
                ? VrHapticHand.left
                : VrHapticHand.right,
          ),
        );
        _bindings.onSound?.call(VrHomeSound.hover);
        final icon = isEars ? '👂' : '👋';
        _batchUi(() {
          _statusMessage = '$icon ${hit.visitor.displayName}: «$line»';
        });
      }
      return;
    }
  }

  void _handleLibraryPinchGrabUpdate(VrPinchGrabUpdate update) {
    if (!mounted) return;

    // 1. Grabbable 3D plaza planters, vases, orbs & spatial cubes.
    final prop = _worldBuilder.interactiveProps?.itemForNode(update.node);
    if (prop != null) {
      if (update.phase == VrPinchGrabPhase.end) {
        final floorY = _worldBuilder.groundYAt(
          update.worldPosition.x,
          update.worldPosition.z,
        );
        prop.release(floorY: floorY);
        vrActiveGrabbedObjectLabel.value = null;
        _bindings.onSound?.call(VrHomeSound.click);
        _batchUi(() {
          _statusMessage = prop.floating
              ? '${prop.displayName} flotando en tu nueva posición ✨'
              : '${prop.displayName} colocada en tu plaza';
        });
        return;
      }
      if (update.phase == VrPinchGrabPhase.start) {
        _bindings.onSound?.call(VrHomeSound.hover);
      }
      prop.setGrabbed(true);
      prop.moveTo(update.worldPosition);
      vrActiveGrabbedObjectLabel.value = prop.displayName;
      final movingMsg = '✋ Moviendo ${prop.displayName} en 3D…';
      if (_statusMessage != movingMsg) {
        _batchUi(() => _statusMessage = movingMsg);
      }
      return;
    }

    // 2. Playful NPC Ear-Pull interaction ("jalarle las orejas a un NPC").
    if (identical(update.node, _npcEarGrabAnchor)) {
      final npcId = _pulledEarNpcId;
      if (update.phase == VrPinchGrabPhase.end) {
        _pulledEarNpcId = null;
        vrActiveGrabbedObjectLabel.value = null;
        _batchUi(() {
          _statusMessage = '😅 ¡Orejas a salvo por ahora!';
        });
        return;
      }
      if (npcId != null) {
        final visitor = _worldBuilder.visitorById(npcId);
        final name = visitor?.displayName ?? 'Visitante';
        final strength = (0.80 + update.worldDelta.length * 1.4).clamp(0.70, 1.5);
        final line = _worldBuilder.reactToVisitorEarPull(
          npcId,
          handWorldPosition: update.worldPosition,
          pullStrength: strength,
          sideOverride: _pulledEarSide,
          durationSeconds: 3.4,
        );
        vrActiveGrabbedObjectLabel.value = '👂 Oreja de $name';
        if (update.phase == VrPinchGrabPhase.start) {
          HapticFeedback.heavyImpact();
          _bindings.onSound?.call(VrHomeSound.hover);
        }
        if (line != null) {
          final msg = '👂 $name: «$line»';
          if (_statusMessage != msg) {
            _batchUi(() => _statusMessage = msg);
          }
        }
      }
      return;
    }

    // 3. Giant 3D Menu screen wall-snap grab.
    final library = _library;
    if (library == null || !identical(update.node, library.root)) return;
    if (update.phase == VrPinchGrabPhase.end) {
      library.setMoving(false);
      vrActiveGrabbedObjectLabel.value = null;
      final wasSnapped = _libraryWasWallSnapped;
      _libraryWasWallSnapped = false;
      _batchUi(() {
        _statusMessage = wasSnapped
            ? '🧲 Pantalla gigante anclada a tu pared real'
            : 'Pantalla gigante colocada en tu espacio 3D';
      });
      return;
    }
    library.setMoving(true);
    final snap = library.moveWithWallSnap(
      targetPosition: update.worldPosition,
      viewerEye: _rig.eyeCenter,
      planes: _bindings.roomPlanesProvider?.call() ?? const [],
    );
    if (snap.snapped && !_libraryWasWallSnapped) {
      HapticFeedback.mediumImpact();
    }
    _libraryWasWallSnapped = snap.snapped;
    vrActiveGrabbedObjectLabel.value = snap.snapped
        ? '🧲 Pantalla Gigante (Pared)'
        : '📺 Pantalla Gigante 3D';
    final movingMsg = snap.snapped
        ? '🧲 Anclando pantalla gigante a tu pared real…'
        : '✋ Moviendo pantalla gigante 3D…';
    if (_statusMessage != movingMsg) {
      _batchUi(() => _statusMessage = movingMsg);
    }
  }

  String? get _worldModalFocusedLabel {
    if (_roomController.isOpen) return _roomPanel?.focusedAction.label;
    if (_optionsOpen) return _optionsPanel?.focusedAction.label;
    if (_itzliOpen) return _itzliPanel?.focusedAction.label;
    if (_npcOpen) return _npcPanel?.focusedAction.label;
    return null;
  }

  void _handleWorldModalHover(Node? node) {
    if (_roomController.isOpen) {
      _roomPanel?.handleHover(node);
      return;
    }
    if (_optionsOpen) {
      _optionsPanel?.handleHover(node);
      return;
    }
    if (_itzliOpen) {
      _itzliPanel?.handleHover(node);
      return;
    }
    if (_npcOpen) {
      _npcPanel?.handleHover(node);
    }
  }

  void _handleWorldModalSelect(Node node) {
    if (_roomController.isOpen) {
      _roomPanel?.handleSelect(node);
      return;
    }
    if (_optionsOpen) {
      _optionsPanel?.handleSelect(node);
      return;
    }
    if (_itzliOpen) {
      _itzliPanel?.handleSelect(node);
      return;
    }
    if (_npcOpen) {
      _npcPanel?.handleSelect(node);
    }
  }

  void _activateWorldModalFocused() {
    if (_roomController.isOpen) {
      _roomPanel?.activateFocused();
      return;
    }
    if (_optionsOpen) {
      _optionsPanel?.activateFocused();
      return;
    }
    if (_itzliOpen && !_assistantCapturing) {
      _itzliPanel?.activateFocused();
      return;
    }
    if (_npcOpen) {
      _npcPanel?.activateFocused();
    }
  }

  void _dismissWorldModal() {
    if (_roomController.isOpen) {
      _closeRoomPanel();
      return;
    }
    if (_optionsOpen) {
      _dismissOptionsPanel();
      return;
    }
    if (_itzliOpen) {
      _dismissItzliPanel();
      return;
    }
    if (_npcOpen) {
      _dismissNpcPanel();
    }
  }

  void _handleWorldModalNavigation(double x, double y) {
    if (!_worldModalReady) return;
    if (x.abs() < 0.25 && y.abs() < 0.25) {
      _modalNavigationLatched = false;
      return;
    }
    if (_modalNavigationLatched || (x.abs() < 0.55 && y.abs() < 0.55)) {
      return;
    }
    _modalNavigationLatched = true;

    final panel = _roomController.isOpen
        ? _roomPanel
        : (_optionsOpen
              ? _optionsPanel
              : (_itzliOpen ? _itzliPanel : _npcPanel));
    if (panel == null) return;
    if (x.abs() > y.abs()) {
      panel.moveGridFocus(horizontal: x > 0 ? 1 : -1);
    } else {
      panel.moveGridFocus(vertical: y > 0 ? -1 : 1);
    }

    final label = _worldModalFocusedLabel;
    if (mounted && label != null) {
      _batchUi(() => _statusMessage = label);
    }
    HapticFeedback.selectionClick();
  }

  void _handleLibraryDpadNavigation(VrLibraryDirection direction) {
    final library = _library;
    if (library == null || library.busy || !_isLibraryInFrontOfViewer()) {
      return;
    }
    _libraryDpadFocusActive = true;
    unawaited(
      library.moveFocus(direction).then((_) {
        if (!mounted) return;
        final label = library.focusedLabel;
        if (label != null) {
          _batchUi(() => _statusMessage = '$label · Pulsa A para seleccionar');
        }
      }),
    );
    _bindings.onSound?.call(VrHomeSound.hover);
    HapticFeedback.selectionClick();
  }

  void _showOptionsPanel() {
    if (!mounted || _isEnteringDemo || _isDemoActive || _locomotion.isJumping) {
      return;
    }
    if (_roomController.isOpen) _closeRoomPanel(rebuild: false);
    if (_itzliOpen) {
      _dismissItzliPanel(
        announce: false,
        haptic: false,
        cancelAssistant: false,
        rebuild: false,
      );
    }
    if (_npcOpen) {
      _dismissNpcPanel(
        announce: false,
        haptic: false,
        cancelNpc: true,
        rebuild: false,
      );
    }
    final placement = _walkSpace.placePanel(
      eye: _rig.eyeCenter,
      forward: _rig.forward,
      distance: HomeSpatialMetrics.communicationDistance,
      width: 1.56,
    );
    _optionsPose = placement != null
        ? VrWorldPose.fromViewer(
            eye: _rig.eyeCenter.clone(),
            forward: placement.forward,
            distance: placement.distance,
          )
        : VrWorldPose.fromViewer(
            eye: _rig.eyeCenter.clone(),
            forward: _rig.forward,
            distance: HomeSpatialMetrics.communicationDistance,
          );
    _locomotion.suspendSmoothLocomotion();
    _optionsPanel?.removeFrom(_scene);
    _optionsPanel = null;
    _modalNavigationLatched = false;
    _modalLaserTriggerQueued = false;
    _modalLaserTarget = null;
    _batchUi(() {
      _optionsOpen = true;
      _hudHidden = true;
      _hoveredPedestal = null;
      _hoveredWaypoint = null;
      _statusMessage = VrHomeTranslationConstants.optionsOpenedStatus;
      _syncWorldModalUi();
    });
    _syncControllerActions();
    HapticFeedback.selectionClick();
    unawaited(_rebuildOptionsPanel());
  }

  Future<void> _rebuildOptionsPanel() async {
    if (!mounted || !_optionsOpen || _optionsPose == null) return;
    final generation = ++_optionsGeneration;
    try {
      final panel = await createVrHomeOptionsPanel(
        bindings: _bindings,
        pose: _optionsPose!,
        lookName: _lookName,
        qualityPreset: _qualityPreset,
        hasMallPortals: _worldBuilder.ecosystemLayout.portals.isNotEmpty,
        theme: widget.theme,
        onAction: _handleOptionsAction,
        onClose: _dismissOptionsPanel,
      );
      if (!mounted || generation != _optionsGeneration || !_optionsOpen) return;
      final previous = _optionsPanel;
      if (previous != null) {
        final focused = panel.actions.indexWhere(
          (action) => action.id == previous.focusedAction.id && action.enabled,
        );
        if (focused >= 0) panel.setFocus(focused);
      }
      panel.reanchor(_optionsPose!);
      previous?.removeFrom(_scene);
      _optionsPanel = panel;
      panel.addTo(_scene);
      _modalLaserTarget = null;
      _modalLaserTriggerQueued = false;
      _syncWorldModalUi();
    } catch (error, stackTrace) {
      if (!mounted || generation != _optionsGeneration) return;
      debugPrint('Could not create Home options panel: $error\n$stackTrace');
    }
  }

  void _handleOptionsAction(String actionId) {
    if (!mounted || !_optionsOpen) return;
    switch (actionId) {
      case VrHomeConstants.lookActionId:
        _cycleVisualLook();
        unawaited(_rebuildOptionsPanel());
      case VrHomeConstants.qualityActionId:
        _toggleResolution();
        unawaited(_rebuildOptionsPanel());
      case VrHomeConstants.recenterActionId:
        _recenterView();
        _optionsPose = VrWorldPose.fromViewer(
          eye: _rig.eyeCenter.clone(),
          forward: _rig.forward,
          distance: HomeSpatialMetrics.communicationDistance,
        );
        unawaited(_rebuildOptionsPanel());
      case 'rooms':
        _dismissOptionsPanel(announce: false, haptic: false);
        _libraryAction('rooms');
      case 'itzli':
        _dismissOptionsPanel(announce: false, haptic: false);
        _showItzliPanel();
      case VrHomeConstants.spatialSettingsActionId:
        _dismissOptionsPanel(announce: false, haptic: false);
        _locomotion.suspendSmoothLocomotion();
        _bindings.onOpenSpatialSettings?.call(context);
      case 'cast':
        _dismissOptionsPanel(announce: false, haptic: false);
        _locomotion.suspendSmoothLocomotion();
        _bindings.onOpenCastSettings?.call(context);
      case 'pair':
        _dismissOptionsPanel(announce: false, haptic: false);
        unawaited(_showPairing());
      case 'calibrate':
        _dismissOptionsPanel(announce: false, haptic: false);
        _libraryAction('calibrate');
      default:
        if (_bindings.onCustomDockAction != null) {
          _dismissOptionsPanel(announce: false, haptic: false);
          _bindings.onCustomDockAction!.call(context, actionId);
        }
    }
  }

  void _dismissOptionsPanel({
    bool announce = true,
    bool haptic = true,
    bool rebuild = true,
  }) {
    if (!_optionsOpen || !mounted) return;
    _optionsGeneration++;
    _optionsPanel?.removeFrom(_scene);
    _optionsPanel = null;
    _optionsPose = null;
    _modalNavigationLatched = false;
    _modalLaserTriggerQueued = false;
    _modalLaserTarget = null;
    void dismiss() {
      _optionsOpen = false;
      _hoveredPedestal = null;
      _hoveredWaypoint = null;
      if (announce) {
        _statusMessage = VrHomeTranslationConstants.optionsClosedStatus;
      }
      _syncWorldModalUi(immediate: rebuild);
    }

    _batchUi(dismiss, immediate: rebuild);
    _syncControllerActions();
    if (haptic) HapticFeedback.selectionClick();
  }

  Map<String, String>? _assistantWorldTarget() {
    final hit = _scene.raycast(
      vm.Ray.originDirection(_rig.eyeCenter, _rig.forward),
      where: _homeRaycastCandidate,
    );
    if (hit != null) {
      final exhibit = _worldBuilder.exhibitFor(hit.node);
      if (exhibit != null) {
        return {
          'kind': 'experience',
          'id': exhibit.demoId,
          'label': exhibit.title,
        };
      }
      final room = _worldBuilder.roomFor(hit.node);
      if (room != null) {
        return {'kind': 'room', 'id': room.id, 'label': room.title};
      }
      final entry = _bindings.catalog.resolveRoute(
        _library?.routeFor(hit.node) ?? '',
      );
      if (entry != null) {
        return {'kind': 'experience', 'id': entry.id, 'label': entry.title};
      }
    }
    return null;
  }

  Map<String, Object?> _assistantContext(String action) =>
      vrHomeAssistantContext(
        zone: _currentZoneName,
        eye: _rig.eyeCenter,
        forward: _rig.forward,
        yaw: _rig.yaw,
        pitch: _rig.pitch,
        target: _assistantTarget ?? _assistantWorldTarget(),
        buttonId: action,
        buttonLabel: switch (action) {
          'listen' =>
            (_bindings.assistantListening?.call() ?? false)
                ? 'Terminar voz'
                : 'Hablar',
          'vision' => 'Qué estoy viendo',
          'help' => 'Ayuda aquí',
          'cancel' => 'Detener',
          _ => action,
        },
      );

  void _assistantStateChanged() {
    if (!mounted || !_itzliOpen) return;
    // At most one pending refresh and one rasterization. Token streams can
    // notify often without allocating a new scene panel on every token/frame.
    _assistantRefreshTimer ??= Timer(const Duration(milliseconds: 180), () {
      _assistantRefreshTimer = null;
      if (mounted && _itzliOpen) _rebuildItzliPanel();
    });
  }

  void _showItzliPanel() {
    if (!_hasAssistant || !mounted || _hasWorldModal) return;
    if (_isEnteringDemo || _isDemoActive || _locomotion.isJumping) {
      _batchUi(() {
        _statusMessage = _isEnteringDemo || _isDemoActive
            ? 'Regresa al Home para abrir ${_bindings.assistantTitle}'
            : 'Espera a terminar el salto para abrir ${_bindings.assistantTitle}';
      });
      return;
    }
    final placement = _modalPlacement();
    if (placement == null) return;
    _assistantTarget = _assistantWorldTarget();
    _assistantSession++;
    _itzliGeneration++;
    _assistantPanelSnapshot = null;
    _assistantShowPrompts = false;
    _assistantError = null;
    _itzliPose = VrWorldPose.fromViewer(
      eye: _rig.eyeCenter.clone(),
      forward: placement.forward,
      distance: placement.distance,
    );
    _locomotion.suspendSmoothLocomotion();
    _itzliPanel?.removeFrom(_scene);
    _itzliPanel = null;
    _modalNavigationLatched = false;
    _modalLaserTriggerQueued = false;
    _modalLaserTarget = null;
    _batchUi(() {
      _itzliOpen = true;
      _hudHidden = true;
      _hoveredPedestal = null;
      _hoveredWaypoint = null;
      _statusMessage = 'Preparando ${_bindings.assistantTitle}…';
      _syncWorldModalUi();
    });
    _syncControllerActions();
    HapticFeedback.selectionClick();
    _rebuildItzliPanel();
  }

  Future<void> _rebuildItzliPanel() async {
    if (!mounted || !_itzliOpen || _itzliPose == null) return;
    if (_assistantPanelBuilding) {
      _assistantRebuildQueued = true;
      return;
    }
    final snapshot = (
      vrHomeAssistantDescription(
        _assistantError ?? _bindings.assistantText?.call() ?? '',
      ),
      _bindings.assistantBusy?.call() ?? false,
      _bindings.assistantListening?.call() ?? false,
      _assistantShowPrompts,
    );
    if (snapshot == _assistantPanelSnapshot) return;
    _assistantPanelSnapshot = snapshot;
    _assistantPanelBuilding = true;
    final generation = ++_itzliGeneration;
    try {
      final panel = await createVrHomeAssistantPanel(
        bindings: _bindings,
        pose: _itzliPose!,
        text: snapshot.$1,
        busy: snapshot.$2,
        listening: snapshot.$3,
        theme: widget.theme,
        onAction: (action) => unawaited(_performAssistantAction(action)),
        onPrompt: _selectItzliPrompt,
        onClose: _dismissItzliPanel,
        showPrompts: _assistantShowPrompts,
        onTogglePrompts: () {
          _assistantShowPrompts = !_assistantShowPrompts;
          _rebuildItzliPanel();
        },
      );
      if (!mounted || generation != _itzliGeneration || !_itzliOpen) return;
      final previous = _itzliPanel;
      // Once mounted, responses keep precisely the same world pose and focus.
      // Initial rasterization alone may sample the user's latest placement.
      if (previous == null) {
        final readyPlacement = _modalPlacement();
        if (readyPlacement != null) {
          _itzliPose = VrWorldPose.fromViewer(
            eye: _rig.eyeCenter.clone(),
            forward: readyPlacement.forward,
            distance: readyPlacement.distance,
          );
        }
      } else {
        final focused = panel.actions.indexWhere(
          (action) => action.id == previous.focusedAction.id && action.enabled,
        );
        if (focused >= 0) panel.setFocus(focused);
      }
      panel.reanchor(_itzliPose!);
      previous?.removeFrom(_scene);
      _itzliPanel = panel;
      panel.rootNode.visible = !_assistantCapturing;
      panel.addTo(_scene);
      _modalLaserTarget = null;
      _modalLaserTriggerQueued = false;
      _batchUi(() {
        _syncWorldModalUi();
        _statusMessage = snapshot.$3
            ? 'Escuchando · Selecciona Terminar voz para enviar'
            : snapshot.$2
            ? 'El asistente está pensando · Detener cancela la consulta'
            : 'Asistente fijo en el mundo · Mira una acción o usa el mando';
      });
    } catch (error, stackTrace) {
      if (!mounted || generation != _itzliGeneration) return;
      debugPrint('Could not create Home assistant panel: $error\n$stackTrace');
      _assistantPanelSnapshot = null;
      _batchUi(() {
        _statusMessage = 'No se pudo actualizar el asistente · B para cerrar';
      });
    } finally {
      _assistantPanelBuilding = false;
      if (_assistantRebuildQueued) {
        _assistantRebuildQueued = false;
        _assistantStateChanged();
      }
    }
  }

  Future<void> _performAssistantAction(String action) async {
    final callback = _bindings.onAssistantAction;
    if (!mounted || !_itzliOpen || callback == null) return;
    if (_assistantCapturing && action != 'cancel') return;
    final session = _assistantSession;
    final context = _assistantContext(action);
    _assistantError = null;
    try {
      if (action == 'vision') {
        _batchUi(() => _assistantCapturing = true);
        _itzliPanel?.rootNode.visible = false;
        _syncRemotePointerFeedback();
        // The host performs its own capture after this clean immersive frame.
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted || session != _assistantSession || !_itzliOpen) return;
      }
      await callback(action, context);
    } catch (_) {
      if (mounted && session == _assistantSession && _itzliOpen) {
        _assistantError =
            'No se pudo completar la solicitud. Inténtalo de nuevo.';
      }
    } finally {
      if (mounted && session == _assistantSession && _itzliOpen) {
        if (action == 'vision') {
          _batchUi(() => _assistantCapturing = false);
          _itzliPanel?.rootNode.visible = true;
          _syncRemotePointerFeedback();
        }
        _assistantStateChanged();
      }
    }
  }

  void _selectItzliPrompt(VrHomePrompt prompt) {
    if (!_itzliOpen) return;
    final guidance = prompt.guidance;
    _dismissItzliPanel(
      announce: prompt.isCloseAction,
      cancelAssistant: prompt.isCloseAction,
    );
    if (guidance != null) _onItzliGuidance(guidance);
  }

  void _dismissItzliPanel({
    bool announce = true,
    bool haptic = true,
    bool cancelAssistant = true,
    bool rebuild = true,
  }) {
    if (!_itzliOpen || !mounted) return;
    final callback = cancelAssistant ? _bindings.onAssistantAction : null;
    final context = callback == null ? null : _assistantContext('cancel');
    _assistantSession++;
    _itzliGeneration++;
    _assistantRefreshTimer?.cancel();
    _assistantRefreshTimer = null;
    _assistantPanelSnapshot = null;
    _assistantRebuildQueued = false;
    _assistantCapturing = false;
    _syncRemotePointerFeedback();
    _itzliPanel?.removeFrom(_scene);
    _itzliPanel = null;
    _itzliPose = null;
    _assistantTarget = null;
    _modalNavigationLatched = false;
    _modalLaserTriggerQueued = false;
    _modalLaserTarget = null;
    void dismiss() {
      _itzliOpen = false;
      _hoveredPedestal = null;
      _hoveredWaypoint = null;
      if (announce) _statusMessage = 'Asistente cerrado · Continúa explorando';
      _syncWorldModalUi(immediate: rebuild);
    }

    _batchUi(dismiss, immediate: rebuild);
    _syncControllerActions();
    if (haptic) HapticFeedback.selectionClick();
    if (callback != null && context != null) {
      // Closing is the only implicit cancel. Dispatching actions and updating
      // their response must never cancel the host's newly started request.
      unawaited(
        Future<void>.sync(
          () => callback('cancel', context),
        ).catchError((Object _) {}),
      );
    }
  }

  VrHomeNpcDescriptor _descriptorForVisitor(HomePlazaVisitorState v) =>
      VrHomeNpcDescriptor.fromVisitor(v, plazaBanner: _bindings.plazaBannerText);

  Map<String, Object?> _npcSpatialContext(String action, VrHomeNpcDescriptor npc) =>
      vrHomeAssistantContext(
        zone: _currentZoneName,
        eye: _rig.eyeCenter,
        forward: _rig.forward,
        yaw: _rig.yaw,
        pitch: _rig.pitch,
        target: {
          'kind': 'npc',
          'id': npc.id,
          'label': '${npc.displayName} · ${npc.role}',
        },
        buttonId: action,
      );

  HomePlazaVisitorState? _findNativeFocusedNpc() {
    if (_bindings.onNpcAction == null) return null;
    return _worldBuilder.findFocusedVisitor(
      _rig.eyeCenter,
      _rig.forward,
      maxDistance: 4.35,
      minForwardDot: 0.60,
    );
  }

  /// Native NPC interaction: instead of opening a bulky opaque 7-button slab,
  /// keep the visitor's floating semi-transparent speech bubble alive overhead
  /// while the NPC turns to face the player and chats in real time.
  void _engageNativeNpcBubble(HomePlazaVisitorState visitor) {
    if (_bindings.onNpcAction == null || !mounted || _hasWorldModal) return;
    if (_isEnteringDemo || _isDemoActive || _locomotion.isJumping) return;
    final alreadyTalking = _nativeTalkingNpc?.id == visitor.id;
    if (alreadyTalking) {
      if (VrHomePlazaTutorial.isGuide(visitor.id)) {
        _triggerNativeNpcBubbleAction(visitor, 'tutorial_next');
      } else if (VrHomeExperienceGuides.isExperienceGuide(visitor.id)) {
        _triggerNativeNpcBubbleAction(visitor, 'guide_next');
      } else {
        _cycleNativeNpcReply(visitor);
      }
      return;
    }
    _triggerNativeNpcBubbleAction(visitor, 'open');
  }

  void _cycleNativeNpcReply(HomePlazaVisitorState visitor) {
    const prompts = <String>['recommend', 'about_place', 'surprise'];
    final action = prompts[_npcPromptCycleIndex % prompts.length];
    _npcPromptCycleIndex++;
    _triggerNativeNpcBubbleAction(visitor, action);
  }

  void _triggerNativeNpcBubbleAction(
    HomePlazaVisitorState visitor,
    String action,
  ) {
    if (_npcWithMicrophone != null) return;
    _dispatchNativeNpcBubbleAction(_descriptorForVisitor(visitor), action);
  }

  VrHomeNpcDescriptor? get _npcWithMicrophone =>
      _npcMicrophone.value == VrHomeNpcMicrophoneState.idle
      ? null
      : _nativeTalkingNpc;

  void _syncNpcMicrophone() {
    _npcMicrophone.value = _nativeTalkingNpc == null
        ? VrHomeNpcMicrophoneState.idle
        : _bindings.npcMicrophoneState;
  }

  void _finishNpcMicrophone() {
    final owner = _npcWithMicrophone;
    if (owner != null &&
        _bindings.npcMicrophoneState == VrHomeNpcMicrophoneState.listening) {
      _dispatchNativeNpcBubbleAction(owner, 'listen');
    }
  }

  void _dispatchNativeNpcBubbleAction(VrHomeNpcDescriptor npc, String action) {
    final callback = _bindings.onNpcAction;
    if (callback == null || !mounted) return;
    _nativeTalkingNpc = npc;
    _npcSession++;
    final session = _npcSession;
    _worldBuilder.setVisitorTalking(npc.id);
    _bindings.onSound?.call(VrHomeSound.hover);
    HapticFeedback.selectionClick();
    _batchUi(() {
      _statusMessage = action == 'tts'
          ? '🔊 ${npc.displayName} · Voz (TTS) · X para callar'
          : action == 'listen'
          ? '${npc.displayName} · Conversación por voz'
          : '💬 ${npc.displayName} · Y: Otra idea';
    });
    unawaited(
      callback(action, npc, _npcSpatialContext(action, npc)).then((_) {
        if (!mounted || session != _npcSession) return;
        _npcStateChanged();
      }).catchError((Object _) {}),
    );
  }

  void _syncNativeNpcBubbleFromBindings() {
    final target = _nativeTalkingNpc ?? _activeNpc;
    if (target == null) return;
    final updatedBark = _bindings.npcLatestBark?.call(target.id);
    if (updatedBark != null && updatedBark.trim().isNotEmpty) {
      _worldBuilder.setVisitorComment(target.id, updatedBark.trim());
      return;
    }
    final liveText = _bindings.npcText?.call().trim();
    if (liveText != null && liveText.isNotEmpty) {
      _worldBuilder.setVisitorComment(target.id, liveText);
    }
  }

  void _npcStateChanged() {
    if (!mounted) return;
    final previousMicState = _npcMicrophone.value;
    _syncNpcMicrophone();
    if (_npcMicrophone.value != previousMicState) {
      _syncControllerActions(onFrame: true);
    }
    _syncNativeNpcBubbleFromBindings();
    if (!_npcOpen) return;
    _npcRefreshTimer ??= Timer(const Duration(milliseconds: 160), () {
      _npcRefreshTimer = null;
      if (mounted && _npcOpen) _rebuildNpcPanel();
    });
  }

  Future<void> _rebuildNpcPanel() async {
    final npc = _activeNpc;
    if (!mounted || !_npcOpen || _npcPose == null || npc == null) return;
    if (_npcPanelBuilding) {
      _npcRebuildQueued = true;
      return;
    }
    final text = vrHomeAssistantDescription(
      _npcError ?? _bindings.npcText?.call() ?? npc.ambientComment,
    );
    final busy = _bindings.npcBusy?.call() ?? false;
    final listening = _bindings.npcListening?.call() ?? false;
    final speakingTts = _bindings.npcSpeakingTts?.call() ?? false;
    final subtitleOverride = _bindings.npcSubtitle?.call() ?? '';
    final snapshot = (
      text,
      busy,
      listening,
      speakingTts,
      subtitleOverride,
      npc.id,
    );
    if (snapshot == _npcPanelSnapshot) return;
    _npcPanelSnapshot = snapshot;
    _npcPanelBuilding = true;
    final generation = ++_npcGeneration;
    try {
      final panel = await createVrHomeNpcDialoguePanel(
        npc: npc,
        pose: _npcPose!,
        text: text,
        busy: busy,
        listening: listening,
        speakingTts: speakingTts,
        subtitleOverride: subtitleOverride,
        enableWriteAction: _bindings.npcWriteEnabled,
        theme: widget.theme,
        onAction: (action) => unawaited(_performNpcAction(action)),
        onClose: _dismissNpcPanel,
      );
      if (!mounted || generation != _npcGeneration || !_npcOpen) return;
      final previous = _npcPanel;
      if (previous != null) {
        final focused = panel.actions.indexWhere(
          (action) => action.id == previous.focusedAction.id && action.enabled,
        );
        if (focused >= 0) panel.setFocus(focused);
      }
      panel.reanchor(_npcPose!);
      previous?.removeFrom(_scene);
      _npcPanel = panel;
      panel.addTo(_scene);
      _modalLaserTarget = null;
      _modalLaserTriggerQueued = false;
      _batchUi(() {
        _syncWorldModalUi();
        _statusMessage = listening
            ? '${npc.displayName} te escucha · Pulsa Terminar voz para enviar'
            : busy
            ? '${npc.displayName} (IA Embebida) está respondiendo…'
            : speakingTts
            ? 'Leyendo respuesta en voz alta (TTS) · Pulsa Callar voz o B'
            : '${npc.displayName} · Cruceta/Mirada + A · Leer en voz (TTS) opcional';
      });
    } catch (error, stackTrace) {
      if (!mounted || generation != _npcGeneration) return;
      debugPrint('Could not create NPC dialogue panel: $error\n$stackTrace');
      _npcPanelSnapshot = null;
    } finally {
      _npcPanelBuilding = false;
      if (_npcRebuildQueued) {
        _npcRebuildQueued = false;
        _npcStateChanged();
      }
    }
  }

  Future<void> _performNpcAction(String action) async {
    final callback = _bindings.onNpcAction;
    final npc = _activeNpc;
    if (!mounted || !_npcOpen || callback == null || npc == null) return;
    final session = _npcSession;
    _npcError = null;
    try {
      await callback(action, npc, _npcSpatialContext(action, npc));
    } catch (_) {
      if (mounted && session == _npcSession && _npcOpen) {
        _npcError = 'No se pudo generar respuesta con IA local en este momento.';
      }
    } finally {
      if (mounted && session == _npcSession && _npcOpen) {
        _npcStateChanged();
      }
    }
  }

  void _dismissNpcPanel({
    bool announce = true,
    bool haptic = true,
    bool cancelNpc = true,
    bool rebuild = true,
  }) {
    if (!_npcOpen || !mounted) return;
    final callback = cancelNpc ? _bindings.onNpcAction : null;
    final npc = _activeNpc;
    final spatialCtx = (callback == null || npc == null)
        ? null
        : _npcSpatialContext('cancel', npc);
    _npcSession++;
    _npcGeneration++;
    _npcRefreshTimer?.cancel();
    _npcRefreshTimer = null;
    _npcPanelSnapshot = null;
    _npcRebuildQueued = false;
    _worldBuilder.setVisitorTalking(null);
    _npcPanel?.removeFrom(_scene);
    _npcPanel = null;
    _npcPose = null;
    _activeNpc = null;
    _modalNavigationLatched = false;
    _modalLaserTriggerQueued = false;
    _modalLaserTarget = null;
    void dismiss() {
      _npcOpen = false;
      _hoveredPedestal = null;
      _hoveredWaypoint = null;
      if (announce && npc != null) {
        _statusMessage = 'Hasta pronto, ${npc.displayName} · Continúa explorando';
      }
      _syncWorldModalUi(immediate: rebuild);
    }

    _batchUi(dismiss, immediate: rebuild);
    _syncControllerActions();
    if (haptic) HapticFeedback.selectionClick();
    if (callback != null && npc != null && spatialCtx != null) {
      unawaited(
        Future<void>.sync(
          () => callback('cancel', npc, spatialCtx),
        ).catchError((Object _) {}),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scaffold = Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTapUp: (details) => _selectScreenPoint(details.localPosition),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Stereoscopic 3D Spatial Scene with Head-Tracking and Dual Holographic Hands.
            // Isolated in its own Obx so status/zone/hover/overlay updates never rebuild the GPU view.
            Obx(() {
              final isDemoActive = _ui.isDemoActive.value;
              // A launched experience needs its own GPU resources. A temporary
              // dialog only suspends the current view until it closes.
              if (isDemoActive) return const SizedBox.shrink();
              final currentLook = _worldBuilder.resolveHubLook(_ui.currentLook.value);
              if (currentLook.inheritFog && !_wasInheritingFog) {
                _worldBuilder.restoreClockFog();
              }
              _wasInheritingFog = currentLook.inheritFog;
              final qualityPreset = _ui.qualityPreset.value;
              final hudHidden = _ui.hudHidden.value;
              final isRemoteConnected = _ui.isRemoteConnected.value;
              final remoteLaserMode = _ui.remoteLaserMode.value;
              final remoteLaserHitsTarget = _ui.remoteLaserHitsTarget.value;
              final assistantCapturing = _ui.assistantCapturing.value;
              final pointerActive = _ui.pointerActive.value;
              final gazeSuppressed = _ui.gazeSuppressed.value;
              final viewport = StereoSceneView(
                scene: _scene,
                rig: _rig,
                arbiter: _arbiter,
                onWorldPanelVisibilityChanged: _onWorldPanelVisibilityChanged,
                look: currentLook,
                quality: qualityPreset,
                enableHandTracking: false,
                enableTempleTap: true,
                templeDoubleTapToRecenter: false,
                touchFallback: true,
                locomotionEnabled: false,
                lookInputEnabled: false,
                gazeEnabled:
                    hudHidden &&
                    !shouldLaserOwnHomeHover(
                      isRemoteConnected: isRemoteConnected,
                      remoteLaserMode: remoteLaserMode,
                      remoteLaserHitsTarget: remoteLaserHitsTarget,
                    ),
                showReticle:
                    hudHidden &&
                    !assistantCapturing &&
                    ((pointerActive && !_gamepadLaserActive) ||
                        (!isRemoteConnected && !gazeSuppressed)),
                showGamepadLaserBeam: false,
                onQualityChanged: (preset) {
                  // The scene is the single owner of adaptive quality. Its
                  // initial callback may run during build.
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && _qualityPreset != preset) {
                      final enableShadows =
                          preset.tier == VrQualityTier.high ||
                          preset.tier == VrQualityTier.ultra;
                      _worldBuilder.setShadowsEnabled(
                        enableShadows,
                        shadowMapResolution: preset.shadowMapResolution,
                        bakedArchitecture: preset.tier == VrQualityTier.low,
                        qualityTier: preset.tier,
                      );
                      _qualityPreset = preset;
                    }
                  });
                },
                // When a joystick is connected, timed gaze auto-click is disabled
                // so users can freely read cards and signs without accidentally
                // launching experiences; pressing A selects the hovered target.
                gazeDwellSeconds: VrHomeConstants.defaultGazeDwellSeconds,
                gazeFilter: _gazeFilter,
                onGazeHoverChanged: _onHover,
                onGazeSelect: (isRemoteConnected || gazeSuppressed)
                    ? null
                    : _onSelect,
                enablePinchObjectGrab: true,
                pinchGrabFilter: (node) =>
                    (!_libraryDrag.active &&
                        _library?.isMoveHandle(node) == true) ||
                    (_worldBuilder.interactiveProps?.ownsNode(node) ?? false) ||
                    identical(node, _npcEarGrabAnchor),
                customPinchGrabPicker: _pickCustomPinchGrabTarget,
                resolvePinchGrabTarget: (node) {
                  if (_library != null && _library!.isMoveHandle(node)) {
                    return _library!.root;
                  }
                  final prop = _worldBuilder.interactiveProps?.itemForNode(
                    node,
                  );
                  if (prop != null) return prop.root;
                  return node;
                },
                onPinchGrabUpdate: _handleLibraryPinchGrabUpdate,
                onHandPinchEvent: _handleHomeHandPinchEvent,
                onTick: _tick,
              );
              return TickerMode(
                key: _viewportKey,
                enabled: _routeVisible,
                child: Offstage(offstage: !_routeVisible, child: viewport),
              );
            }),

            // 1b. Progressive spatial portal immersion aura ("entrándose cada vez más")
            // as the viewer steps deeper inside an experience pavilion.
            Positioned.fill(
              child: IgnorePointer(
                child: Obx(() {
                  final isDemoActive = _ui.isDemoActive.value;
                  if (!_routeVisible ||
                      isDemoActive ||
                      _ui.hasWorldModal.value ||
                      !_ui.hudHidden.value) {
                    return const SizedBox.shrink();
                  }
                  return _RoomPortalImmersionOverlay(
                    immersion: _portalImmersion,
                  );
                }),
              ),
            ),

            // 2. Single 2D preparation status, hidden while wearing the visor.
            Obx(() {
              if (!_ui.flatConsole.value ||
                  !_routeVisible ||
                  _ui.isDemoActive.value ||
                  !_ui.hudHidden.value ||
                  _bindings.statusOverlayBuilder == null) {
                return const SizedBox.shrink();
              }
              return _bindings.statusOverlayBuilder!(context);
            }),

            // 2b. Discreet visionOS / Switch-style contextual action pill.
            Obx(() {
              if (!_ui.flatConsole.value ||
                  !_routeVisible ||
                  _ui.isDemoActive.value ||
                  _ui.hasWorldModal.value) {
                return const SizedBox.shrink();
              }
              final hudHidden = _ui.hudHidden.value;
              return VrHomeNpcMicrophoneHud(
                state: _npcMicrophone,
                onFinish: _finishNpcMicrophone,
                idleChild: !hudHidden
                    ? const SizedBox.shrink()
                    : IgnorePointer(
                        child: ValueListenableBuilder<String?>(
                          valueListenable: _contextualActionPrompt,
                          builder: (context, prompt, _) {
                            if (prompt == null || prompt.isEmpty) {
                              return const SizedBox.shrink();
                            }
                            return ValueListenableBuilder<
                              HomeRoomPortalImmersionSnapshot?
                            >(
                              valueListenable: _portalImmersion,
                              builder: (context, immersion, _) {
                                final inPortal =
                                    immersion != null && immersion.insideRoom;
                                final pillAccent = inPortal
                                    ? immersion.accentColor
                                    : widget.theme.accent;
                                return StereoHudOverlay(
                                  alignment: Alignment.bottomCenter,
                                  padding: const EdgeInsets.only(bottom: 14),
                                  child: Container(
                                    key: const ValueKey(
                                      'vr_contextual_action_pill',
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xCC091224),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: pillAccent.withValues(
                                          alpha: inPortal
                                              ? (0.65 +
                                                    immersion.auraIntensity *
                                                        0.35)
                                              : 0.72,
                                        ),
                                        width: inPortal ? 1.35 : 1.15,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: inPortal
                                              ? pillAccent.withValues(
                                                  alpha:
                                                      0.22 +
                                                      immersion.auraIntensity *
                                                          0.30,
                                                )
                                              : const Color(0x66000000),
                                          blurRadius: inPortal ? 16 : 12,
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          prompt,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Color(0xFFF8FAFC),
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.2,
                                            decoration: TextDecoration.none,
                                          ),
                                        ),
                                        if (inPortal) ...[
                                          const SizedBox(height: 4),
                                          SizedBox(
                                            width: 120,
                                            height: 2.5,
                                            child: ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              child: LinearProgressIndicator(
                                                value: immersion.depth.clamp(
                                                  0.0,
                                                  1.0,
                                                ),
                                                backgroundColor: Colors.white
                                                    .withValues(alpha: 0.14),
                                                valueColor:
                                                    AlwaysStoppedAnimation<
                                                      Color
                                                    >(pillAccent),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
              );
            }),

            // 3. Monoscopic preparation center HUD (zero rebuilds when hudHidden == true).
            Obx(() {
              final isDemoActive = _ui.isDemoActive.value;
              if (!_routeVisible ||
                  isDemoActive ||
                  _ui.hudHidden.value ||
                  (_ui.hasWorldModal.value && _ui.worldModalReady.value)) {
                return const SizedBox.shrink();
              }
              return VirtualHomeHudCoordinator.buildCenterSweetSpotHud(
                theme: widget.theme,
                zoneName: _ui.currentZoneName.value,
                statusMessage: [
                  _ui.statusMessage.value,
                  if (_bindings.spatialStatus?.call(context)
                      case final String status)
                    status,
                ].join(' · '),
                isRealHandInCamera: false,
                isVoiceListening: false,
                isRemoteConnected: _ui.isRemoteConnected.value,
              );
            }),

            // 4. Monoscopic preparation top controls.
            Obx(() {
              final isDemoActive = _ui.isDemoActive.value;
              if (!_routeVisible ||
                  isDemoActive ||
                  _ui.hasWorldModal.value ||
                  _ui.hudHidden.value) {
                return const SizedBox.shrink();
              }
              return VirtualHomeHudCoordinator.buildTopQuickControls(
                hidden: false,
                theme: widget.theme,
                onExit: _bindings.onExit == null
                    ? null
                    : () => _bindings.onExit!(context),
                assistantLabel: _bindings.assistantTitle,
                onToggleHidden: () {
                  _locomotion.suspendSmoothLocomotion();
                  _hudHidden = !_hudHidden;
                },
                onRecenterTap: _recenterView,
                onItzliTap: !_hasAssistant ? null : _showItzliPanel,
                onLookTap: _cycleVisualLook,
                onResolutionTap: _toggleResolution,
                onRemotePairTap: _bindings.onPair == null
                    ? null
                    : _showPairing,
                onCatalogTap: _bindings.onCatalog == null
                    ? null
                    : _showCatalog,
                onCastTap: _bindings.onOpenCastSettings == null
                    ? null
                    : () => _bindings.onOpenCastSettings!(context),
                onSpatialSettingsTap: _bindings.onOpenSpatialSettings == null
                    ? null
                    : () => _bindings.onOpenSpatialSettings!(context),
                lookName: _ui.lookName.value,
                qualityPreset: _ui.qualityPreset.value,
              );
            }),

            // 5. Smooth spatial transition veil when jumping between places or launching an app/game.
            IgnorePointer(
              child: Obx(
                () => AnimatedOpacity(
                  opacity: _ui.isEnteringDemo.value
                      ? 0.88
                      : (_ui.isJumping.value ? 0.24 : 0.0),
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  child: const ColoredBox(color: Color(0xFF060913)),
                ),
              ),
            ),

            // 6. Pairing return splash transition.
            Obx(() {
              final returning = _ui.isReturningFromPairing.value;
              if (!returning) return const SizedBox.shrink();
              return VrHomeLoadingSplashOverlay(
                visible: returning,
                isSyncingController: _ui.isRemoteConnected.value,
              );
            }),
          ],
        ),
      ),
    );
    final content = Obx(
      () => PopScope(
        canPop: !_ui.hasWorldModal.value,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _hasWorldModal) _dismissWorldModal();
        },
        child: scaffold,
      ),
    );
    return Obx(() {
      final isDemoActive = _ui.isDemoActive.value;
      final homeSurfaceActive = _routeVisible && !isDemoActive;
      return Theme(
        data: widget.theme.materialTheme,
        child:
            _bindings.wrapContent?.call(context, homeSurfaceActive, content) ??
            content,
      );
    });
  }
}

/// Stereo-safe peripheral immersion aura that builds smoothly as the viewer
/// steps deeper inside an experience room toward its 3D luminous portal arch.
/// Leaves the center of vision 100% clear so the sculpted 3D portal gateway
/// ahead remains sharp and unobstructed.
class _RoomPortalImmersionOverlay extends StatelessWidget {
  const _RoomPortalImmersionOverlay({required this.immersion});

  final ValueListenable<HomeRoomPortalImmersionSnapshot?> immersion;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ValueListenableBuilder<HomeRoomPortalImmersionSnapshot?>(
        valueListenable: immersion,
        builder: (context, snapshot, _) {
          if (snapshot == null || snapshot.auraIntensity <= 0.01) {
            return const SizedBox.shrink();
          }
          return ValueListenableBuilder<bool>(
            valueListenable: vrHandheldConsoleMode,
            builder: (context, isHandheld, _) {
              Widget paintEye() => CustomPaint(
                painter: _RoomPortalImmersionPainter(
                  accentColor: snapshot.accentColor,
                  depth: snapshot.depth,
                  auraIntensity: snapshot.auraIntensity,
                ),
                size: Size.infinite,
              );

              if (isHandheld) {
                return SizedBox.expand(child: paintEye());
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: paintEye()),
                  Expanded(child: paintEye()),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _RoomPortalImmersionPainter extends CustomPainter {
  const _RoomPortalImmersionPainter({
    required this.accentColor,
    required this.depth,
    required this.auraIntensity,
  });

  final Color accentColor;
  final double depth;
  final double auraIntensity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || auraIntensity <= 0.01) return;
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final radius = math.max(size.width, size.height) * 0.64;

    // 1. Soft peripheral radial portal embrace (100% transparent center).
    final edgeAlpha = (0.04 + auraIntensity * 0.28).clamp(0.0, 0.34);
    final midAlpha = (edgeAlpha * 0.36).clamp(0.0, 0.14);
    final vignettePaint = Paint()
      ..shader = RadialGradient(
        center: Alignment.center,
        radius: 0.92,
        colors: [
          Colors.transparent,
          Colors.transparent,
          accentColor.withValues(alpha: midAlpha),
          accentColor.withValues(alpha: edgeAlpha),
        ],
        stops: const [0.0, 0.52, 0.78, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawRect(Offset.zero & size, vignettePaint);

    // 2. Delicate peripheral portal aperture arcs as you move deep inside.
    if (depth >= 0.32) {
      final arcStrength = ((depth - 0.32) / 0.68).clamp(0.0, 1.0);
      final ringRadius =
          math.min(size.width, size.height) * (0.47 - arcStrength * 0.06);
      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4 + arcStrength * 1.4
        ..color = accentColor.withValues(alpha: 0.12 + arcStrength * 0.28);
      canvas.drawCircle(center, ringRadius, ringPaint);

      if (depth >= 0.62) {
        final innerStrength = ((depth - 0.62) / 0.38).clamp(0.0, 1.0);
        final innerPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1 + innerStrength * 1.1
          ..color = Colors.white.withValues(alpha: 0.10 + innerStrength * 0.22);
        canvas.drawCircle(
          center,
          ringRadius * (0.86 - innerStrength * 0.05),
          innerPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RoomPortalImmersionPainter oldDelegate) =>
      oldDelegate.accentColor != accentColor ||
      (oldDelegate.depth - depth).abs() >= 0.01 ||
      (oldDelegate.auraIntensity - auraIntensity).abs() >= 0.01;
}
