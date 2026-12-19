import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:vrlizate_avatar/vrlizate_avatar.dart';
import 'package:vrlizate_world/vrlizate_world.dart';
import 'package:vrlizate_scene/vrlizate_scene.dart';
import 'package:vrlizate_joystick/vrlizate_joystick.dart';

import 'package:vector_math/vector_math.dart' as vm;

import 'demo_preview_data.dart';
import 'home_ecosystem_layout.dart';
import 'home_lobby_layout.dart';
import 'home_peer_presence.dart';
import 'home_plaza_crowd.dart';
import 'home_wall_mural.dart';
import 'vr_demo_library_model.dart';
import '../ecosystem/vr_home_ecosystem_room.dart';
import '../ecosystem/vr_home_room_presentation.dart';
import '../ecosystem/vr_home_room_content.dart';

enum VrHomeCatalogExit { home, pairController }

enum VrHomeSound { connected, disconnected, hover, click, open }

enum VrHomeNpcMicrophoneState { idle, opening, listening }

/// Semantic spatial actions; inference and permissions belong to the host.
enum VrHomeActionType {
  jumpToWing,
  launchExperience,
  changeLook,
  changeResolution,
  recenter,
  switchCatalog2D,
  conversationalGuidance,
  moveInSpace,
  goToPoint,
}

class VrHomeGuidance {
  const VrHomeGuidance({
    required this.actionType,
    required this.speechResponse,
    this.targetWingId,
    this.targetDemoId,
    this.targetDemoTitle,
    this.targetLook,
    this.targetPreset,
    this.stickX = 0.0,
    this.stickY = 0.0,
    this.turnRate = 0.0,
    this.durationSeconds = 0.0,
    this.targetPointQuery,
    this.targetX,
    this.targetZ,
    this.distanceMeters,
    this.useGazeTarget = false,
  });

  final VrHomeActionType actionType;
  final String speechResponse;
  final String? targetWingId, targetDemoId, targetDemoTitle;
  final VrLook? targetLook;
  final VrQualityPreset? targetPreset;
  final double stickX;
  final double stickY;
  final double turnRate;
  final double durationSeconds;
  final String? targetPointQuery;
  final double? targetX;
  final double? targetZ;
  final double? distanceMeters;
  final bool useGazeTarget;
}

class VrHomePrompt {
  const VrHomePrompt({
    required this.id,
    required this.displayLabel,
    this.guidance,
  });

  final String id, displayLabel;
  final VrHomeGuidance? guidance;
  bool get isCloseAction => guidance == null;
}

/// Pure-SDK metadata describing a nearby plaza NPC when the player initiates
/// spatial conversation. Inference and TTS belong strictly to the host app.
class VrHomeNpcDescriptor {
  const VrHomeNpcDescriptor({
    required this.id,
    required this.displayName,
    required this.role,
    required this.speciesName,
    this.voiceGender = VrAvatarVoiceGender.system,
    required this.ambientComment,
    required this.position,
    this.nearestRoomTitle,
    this.plazaBanner,
    this.guideSteps = const [],
  });

  final String id;
  final String displayName;
  final String role;
  final String speciesName;
  final VrAvatarVoiceGender voiceGender;
  final String ambientComment;
  final vm.Vector3 position;
  final String? nearestRoomTitle;
  final String? plazaBanner;
  final List<String> guideSteps;

  factory VrHomeNpcDescriptor.fromVisitor(
    HomePlazaVisitorState visitor, {
    String? plazaBanner,
  }) => VrHomeNpcDescriptor(
    id: visitor.id,
    displayName: visitor.displayName,
    role: visitor.role,
    speciesName: visitor.appearance.species.name,
    voiceGender: visitor.voiceGender,
    ambientComment: visitor.ambientComment,
    position: vm.Vector3(visitor.x, 0, visitor.z),
    nearestRoomTitle: visitor.nearestRoomTitle,
    plazaBanner: plazaBanner,
    guideSteps: visitor.guideSteps,
  );
}

/// Pure-SDK avatar speech/thought bubble projected by the player via WordSphere
/// so nearby plaza visitors and multiplayer peers can see what the user spoke
/// (`isThought: false`) or thought (`isThought: true`).
class VrHomeAvatarBubble {
  const VrHomeAvatarBubble({
    required this.text,
    this.isThought = false,
    this.authorName = 'Tú',
    this.duration = const Duration(seconds: 9),
  });

  final String text;
  final bool isThought;
  final String authorName;
  final Duration duration;
}

typedef VrHomePreviewResolver =
    DemoPreviewData Function({
      required String demoId,
      required String title,
      String? subtitle,
      Color? color,
    });

/// Actions owned by the host's current system menu or text keyboard.
typedef VrHomeHostControllerCaptions = ({
  String? a,
  String? b,
  String? x,
  String? y,
  String l,
  String r,
});

/// Host-owned capabilities borrowed by a spatial Home session.
///
/// This object never starts a server, requests permission, chooses an inference
/// backend or constructs an application route. The host owns every supplied
/// service. The scene cancels only its own subscriptions on disposal.
class VrHomeSpatialBindings {
  VrHomeSpatialBindings({
    required this.catalog,
    required this.remoteController,
    required this.onLaunch,
    this.onBeforeSuspendForLaunch,
    this.onAfterResumeFromLaunch,
    this.ready,
    this.onPair,
    this.onExit,
    this.onCatalog,
    this.onOpenRoom,
    this.onRoomAction,
    this.roomContentBuilder,
    this.roomChanges,
    this.avatarAppearance,
    this.onRoomClosed,
    this.previewResolver,
    this.onGamepadConnectionChanged,
    this.onSuspend,
    this.onSound,
    this.onVisitorGreeted,
    this.onOpenAvatarWordsphere,
    this.hostControllerCaptions,
    this.avatarBubbles,
    this.peerSnapshots,
    this.peerRemovals,
    this.remoteUsers,
    this.onLocalPoseSample,
    this.teleportRequests,
    this.onGreetRemoteUser,
    this.guidance,
    this.statuses,
    this.wrapContent,
    this.statusOverlayBuilder,
    this.spatialStatus,
    this.onOpenSpatialSettings,
    this.onTogglePassthrough,
    this.onOpenCastSettings,
    this.onAssistantAction,
    this.assistantChanges,
    this.assistantText,
    this.assistantBusy,
    this.assistantListening,
    this.onNpcAction,
    this.npcChanges,
    this.npcText,
    this.npcBusy,
    this.npcListening,
    this.npcOpeningMicrophone,
    this.npcSpeakingTts,
    this.npcSubtitle,
    this.npcWriteEnabled = false,
    this.npcLatestBark,
    this.initialQuality = VrQualityPreset.medium,
    this.calibrationExperienceId,
    this.assistantTitle = 'Asistente espacial',
    this.plazaTopology = HomePlazaTopology.boulevard,
    this.customEcosystemLayout,
    this.includeLobbyBackdrop = true,
    this.plazaBannerText,
    this.initialEyePosition,
    this.initialLibraryPose,
    this.startWithLibraryHidden = false,
    this.onToggleHostMainMenu,
    this.onRegisterSpatialMenuToggle,
    this.roomPlanesProvider,
    this.onExhibitSelected,
    this.onWallMuralSelected,
    this.wallMuralsListenable,
    this.onCustomDockAction,
    Iterable<HomeWallMural> wallMurals = const [],
    Iterable<(String, String)> extraDockActions = const [],
    Iterable<VrHomePrompt> prompts = const [],
    Iterable<HomeExhibit> exhibits = const [],
    List<VrHomeEcosystemRoom> ecosystemRooms = const [],
    Iterable<VrWorldEntity>? worldObjects,
  }) : wallMurals = List<HomeWallMural>.unmodifiable(wallMurals),
       extraDockActions = List<(String, String)>.unmodifiable(extraDockActions),
       prompts = List<VrHomePrompt>.unmodifiable(prompts),
       exhibits = List<HomeExhibit>.unmodifiable(exhibits),
       ecosystemRooms = List<VrHomeEcosystemRoom>.unmodifiable(ecosystemRooms),
       worldObjects = worldObjects == null
           ? null
           : List<VrWorldEntity>.unmodifiable(worldObjects);

  final VrDemoCatalog catalog;

  /// Public joystick state/transport service. It may remain unstarted when a
  /// host has no remote controller; construction itself starts no transport.
  final VrRemoteControllerService remoteController;

  /// Completes when host preparation (if any) is ready. The scene does not own
  /// this operation and cannot cancel it when a route is closed.
  final Future<void>? ready;
  final Future<void> Function(BuildContext, DemoPreviewData) onLaunch;
  final Future<void> Function(BuildContext, DemoPreviewData)?
  onBeforeSuspendForLaunch;
  final VoidCallback? onAfterResumeFromLaunch;
  final Future<bool> Function(BuildContext)? onPair;
  final void Function(BuildContext)? onExit;
  final Future<VrHomeCatalogExit?> Function(BuildContext)? onCatalog;

  /// Legacy host route hook. Spatial terminals use onRoomAction exclusively.
  final Future<void> Function(BuildContext, VrHomeEcosystemRoom)? onOpenRoom;
  final Future<VrHomeRoomPresentation> Function(
    VrHomeEcosystemRoom room,
    String? actionId,
  )?
  onRoomAction;

  /// Called only for a completed presentation. The host must revalidate access
  /// before exposing private widgets. Changes use [roomChanges] as usual.
  final VrHomeRoomContent? Function(
    VrHomeEcosystemRoom room,
    VrHomeRoomPresentation presentation,
  )?
  roomContentBuilder;
  final Listenable? roomChanges;

  /// Local, host-owned appearance. Semantic edits update the stage model;
  /// neither animation frames nor private account/preferences cross this API.
  /// Null values restore the neutral showcase, e.g. while identity changes.
  final ValueListenable<VrAvatarAppearance?>? avatarAppearance;

  /// Release only content borrowed by this room, not shared application services.
  final VoidCallback? onRoomClosed;
  final VrHomePreviewResolver? previewResolver;
  final void Function(VrGamepadDriver driver, bool attached)?
  onGamepadConnectionChanged;
  final VoidCallback? onSuspend;
  final void Function(VrHomeSound)? onSound;
  final void Function(vm.Vector3 visitorPosition, StereoHeadRig rig)?
  onVisitorGreeted;

  /// Optional host callback invoked when the player presses `X` to open
  /// WordSphere and write a spoken/thought message shown on their avatar.
  final VoidCallback? onOpenAvatarWordsphere;

  /// Return only actions this host handles. A standalone scene has no
  /// system shoulder shortcuts. Null face captions leave control with Home.
  final VrHomeHostControllerCaptions? Function()? hostControllerCaptions;

  /// Optional stream of spoken/thought avatar messages projected by the player.
  final Stream<VrHomeAvatarBubble>? avatarBubbles;

  /// Optional 10–20 Hz remote multiplayer user avatar snapshots rendered inside
  /// the same shared `VrPeerAvatarStage` instanced batches as plaza NPCs.
  final Stream<VrPeerAvatarSnapshot>? peerSnapshots;
  final Stream<String>? peerRemovals;

  /// Optional live list of remote real users in the active ecosystem space for
  /// 3D gaze identification (`👤 Nombre · Zona · Distancia`) and greeting.
  final ValueListenable<List<VrHomeRemoteUserPresence>>? remoteUsers;

  /// Optional adaptive outbound pose callback (~8 Hz while moving, 1.5 s idle
  /// heartbeat, immediate on zone/room change) so the host can broadcast this
  /// user's location to other ecosystem users.
  final void Function(VrHomeLocalPoseSample sample)? onLocalPoseSample;

  /// Optional host stream requesting a smooth jump near another user's spot.
  final Stream<VrHomePeerTeleportRequest>? teleportRequests;

  /// Optional host hook invoked when the user presses `A` while focusing a
  /// real remote user's 3D avatar.
  final void Function(VrHomeRemoteUserPresence user)? onGreetRemoteUser;
  final Stream<VrHomeGuidance>? guidance;
  final Stream<String>? statuses;
  final Widget Function(BuildContext, bool active, Widget child)? wrapContent;
  final WidgetBuilder? statusOverlayBuilder;
  final String? Function(BuildContext)? spatialStatus;
  final VoidCallback? onTogglePassthrough;
  final void Function(BuildContext)? onOpenSpatialSettings;

  /// Optional host-owned spectator sharing. Home does not create a transport.
  final void Function(BuildContext)? onOpenCastSettings;

  /// Optional host assistant. Actions are `listen` (start/finish speech),
  /// `vision`, `help`, and `cancel`. Context contains only JSON values: Home's
  /// zone, camera position/direction and radians, plus a target/button if known.
  /// The host owns permissions, capture, inference, audio and cancellation.
  ///
  /// For `vision`, Home hides its assistant/laser until this future completes.
  /// Complete after capturing the scene; continue inference independently and
  /// notify [assistantChanges] as the answer becomes available. Other actions
  /// should also return promptly after dispatching their host operation.
  final Future<void> Function(String action, Map<String, Object?> context)?
  onAssistantAction;

  /// Changes are sampled only while the assistant is open, coalesced, and never
  /// read from Home's frame loop. Home borrows this notifier without disposing it.
  final Listenable? assistantChanges;
  final String Function()? assistantText;
  final bool Function()? assistantBusy;
  final bool Function()? assistantListening;

  /// Optional host-backed NPC dialogue & optional TTS (`open`, `recommend`,
  /// `about_place`, `surprise`, `listen`, `tts`, `cancel`).
  final Future<void> Function(
    String action,
    VrHomeNpcDescriptor npc,
    Map<String, Object?> context,
  )?
  onNpcAction;
  final Listenable? npcChanges;
  final String Function()? npcText;
  final bool Function()? npcBusy;
  final bool Function()? npcListening;
  /// True while the host requests access or starts the speech recognizer.
  /// Hosts notify [npcChanges] when this or [npcListening] changes.
  final bool Function()? npcOpeningMicrophone;

  VrHomeNpcMicrophoneState get npcMicrophoneState {
    if (npcListening?.call() == true) return VrHomeNpcMicrophoneState.listening;
    if (npcOpeningMicrophone?.call() == true) {
      return VrHomeNpcMicrophoneState.opening;
    }
    return VrHomeNpcMicrophoneState.idle;
  }

  final bool Function()? npcSpeakingTts;
  final String Function()? npcSubtitle;
  final bool npcWriteEnabled;
  final String? Function(String visitorId)? npcLatestBark;
  final VrQualityPreset initialQuality;
  final String? calibrationExperienceId;
  final String assistantTitle;
  final HomePlazaTopology plazaTopology;
  final HomeEcosystemLayout? customEcosystemLayout;
  final bool includeLobbyBackdrop;
  final String? plazaBannerText;
  final vm.Vector3? initialEyePosition;
  final VrWorldPose? initialLibraryPose;
  final bool startWithLibraryHidden;

  /// When provided, summoning the main menu (`Y`, stick-click, or gamepad menu)
  /// delegates directly to the host's main menu callback instead of toggling
  /// the 3D library screen.
  final VoidCallback? onToggleHostMainMenu;

  /// Registers Home's Giant 3D Screen Menu toggle (`_summonOrToggleMainMenu`)
  /// with the host so global triggers (`R`, `L+R`, middle-finger Pinch,
  /// hands-up, and Settings) summon or hide this single 3D menu directly.
  final void Function(VoidCallback? toggleMainMenu)? onRegisterSpatialMenuToggle;

  /// Optional live ARCore/ARKit physical room planes supplied by the host for
  /// magnetic real-world wall snapping when dragging the Giant 3D Screen Menu.
  final List<VrRoomPlane> Function()? roomPlanesProvider;
  final bool Function(BuildContext, HomeExhibit)? onExhibitSelected;
  final void Function(BuildContext, HomeWallMural)? onWallMuralSelected;
  final ValueListenable<List<HomeWallMural>>? wallMuralsListenable;
  final List<HomeWallMural> wallMurals;
  final void Function(BuildContext, String actionId)? onCustomDockAction;
  final List<(String, String)> extraDockActions;
  final List<VrHomePrompt> prompts;
  final List<HomeExhibit> exhibits;
  final List<VrHomeEcosystemRoom> ecosystemRooms;

  /// Static placements. Null keeps the authored trees; an empty list removes
  /// them. Runtime participant motion must not replace the Home bindings.
  final List<VrWorldEntity>? worldObjects;

  DemoPreviewData preview({
    required String demoId,
    required String title,
    String? subtitle,
    Color? color,
  }) {
    final resolver = previewResolver;
    if (resolver != null) {
      return resolver(
        demoId: demoId,
        title: title,
        subtitle: subtitle,
        color: color,
      );
    }
    final entry = catalog.resolveRoute(demoId);
    return DemoPreviewData.forDemo(
      demoId: entry?.id ?? demoId,
      title: entry?.title ?? title,
      subtitle: subtitle ?? entry?.subtitle,
      color: color ?? (entry == null ? null : Color(entry.accent)),
    );
  }
}
