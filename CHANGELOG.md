## Unreleased (flutter_scene 0.25.1 & Nexus Visual Styles) - 2026-12-22

- **Upgrade to `flutter_scene ^0.25.1` & native right-handed coordinates (`+X` right, `-Z` forward):**
  - Align `VirtualHomeLocomotionController` strafing, `homeLookRotation`, comfort snap-turn, and rim edge-turn to right-handed yaw/right axes.
  - Remove legacy `scaleByVector3(-1, 1, 1)` X-mirror workarounds on 3D world signs, preview panels, and `VrDemoLibraryPanel`, and unmirror 3D phone controller controls in `LaserPointerNode`.
  - Migrate `VirtualHomeView` and `HomePlazaInteractiveProps` to engine 2D value types (`Size2D`, `Vector2`, `SamplingQuality`).
- **6 Customizable Nexus Visual Styles (`VrHomeVisualStyle`):**
  - Add `original`, `realistic`, `cartoon`, `blocks`, `playful`, and `neon` visual presets for the Nexus plaza and local NPCs while leaving creator `.vrlz`/`.vrlw` experiences and remote user avatars untouched.
  - Enable `shadowStatic` on static Nexus architectural batches and lightweight `updateWhenIdleOnly` diffuse Global Illumination specifically for `VrHomeVisualStyle.realistic` on `high`/`ultra` tiers.

## 1.0.0 - 2026-12-10

- Add open-sky `HomeEcosystemLayout.nexusObservatory` dimensional observatory with astrolabe dais, 4 reflecting water mirrors, 8 pure dimensional portals, calm Nexus guide crowd, Aurora stellar nebula sky (`VrLook.stellar`), and ambient/portal particle effects (`VrParticles.dustMotes` / `portalSwirl`).
- Wrap direct room portal entry with `onBeforeSuspendForLaunch` / `onAfterResumeFromLaunch` hooks for seamless portal transitions, clean up unused direct dependencies (`vrlizate_widgets`, `vrlizate_search`), and align `example/pubspec.yaml` to hosted SemVer constraints for `pub.dev` analysis.
- Route `vrlizate_mudras` hands-free locomotion (`Padacāra` finger-walk, recenter, jump, Chakra-Turn 360° world rotation, Anjali Namaste NPC greeting) and two-hand breaststroke swim locomotion seamlessly into `VirtualHomeView` alongside the Joystick.
- Add grabbable 3D plaza props (planters, orb, cube), playful NPC touch & ear-pull reactions, personal-space anti-overlap NPC separation, NPC-to-NPC eye-contact (`lookAtTarget`), and pergola/stepping-stone mesh batching (`-12` draw calls/eye).
- Make the Giant 3D Screen Menu pinch-movable, pinch-activatable, host-summonable, and magnetically dockable to ARCore walls (`Wall-Snap`), while delegating main menu toggles to the unified host menu.
- Replace interior TV text boards with animated 3D portal gateways, add branded architectural Experience Lobbies & dedicated experience guide NPCs (`VrHomeExperienceGuides`), balance `distributedCruciform` concentric rings, promote Fresnel animated water ripples & atmospheric depth fog to Home & Famous Malls, and add `HomeWorldInteractionResolver` unifying seats/benches/sofas/cinema chairs and multiplayer `peerSnapshots`/gaze/teleport hooks.
- Require `vrlizate ^1.13.0`, which supplies `VrStickEdgeTurn` and the shared
  edge-turn input state used by the spatial lobby, and connect `vrlizate_search` directly in `vrlizate_home` and its standalone reference player (`example/`).
- Reserve two-line title layout and enlarged subtitle/badge typography in `640 × 424` library cover rasters (`VrDemoLibraryPanel`).

- Promover `vrlizate_home` a la versión estable `1.0.0` bajo la estructura modular Open Neom (`lib/utils/constants/`, `lib/utils/enums/`, `lib/domain/models/`, `lib/ui/`).
- Desactivar el enfoque central con clic automático por tiempo (`showReticle: false`, `onGazeSelect: null`) inmediatamente al detectar un smartphone Joystick o gamepad conectado, permitiendo observar letreros y tarjetas libremente sin entrar por accidente y seleccionando explícitamente con el botón `A`.
- Habilitar giro horizontal (`horizontalLook: true`) en el stick derecho del smartphone Joystick dentro de `VirtualHomeScene`.
- **Expansión dinámica del Mall 3D con mundos `.vrlw` (`VrHomeEcosystemRoom.expandWithWorldCatalog`, `VrHomeRoomPurpose.portableWorld`, `VrHomeRoomIcon.world`):** cada paquete `.vrlw` del catálogo añade automáticamente su propio local ("storefront") en la Plaza de Experiencias con arco de portal 3D (`world_compass_stage`, `world_portal_pillar`, `world_portal_orb`), letrero y terminal interactiva para entrar directamente al mundo `.vrlw`.
- **Menú Principal y Panel de Opciones VR 3D invocables desde cualquier lugar con el Joystick:**
  - Botón `L` (`btnL`, `stickClick`, o `L1`/`R1`/`Start`/`Select` en gamepad físico) invoca u oculta la Biblioteca Principal 3D (`_summonOrToggleMainMenu`) justo frente a la posición y mirada actual del usuario sin tener que regresar a la entrada (`z = 0`).
  - Botones `X` / `Y` traen automáticamente el Menú Principal frente al usuario si se encuentra recorriendo el Mall y cambian de categoría.
  - Botón `R` (`btnR`) o acción `'options'` del dock abre el modal 3D `createVrHomeOptionsPanel` frente al usuario para cambiar Ambiente (`Look`), Calidad/Resolución, Recentrar vista, Sensores 3D, Compartir vista (Cast), Mando QR, Calibrar lentes o saltar a Plaza Mall.
- Añadir `VrHomeLoadingSplashOverlay` y soporte para galería `VrHomeRoomPurpose.openSourceGames`.
- Añadir `VrHomeConstants` y `VrHomeTranslationConstants`, extrayendo todos los textos e identificadores de interfaz.
- Añadir `VrHomeZoneKind`, `VrHomeRoomBlueprint` y `VrHomeMallBlueprint` para configuración declarativa y validada de salas y plazas espaciales.

## 0.1.0

- Giro progresivo al mantener el joystick izquierdo en el borde: pasos iniciales
  hacia atrás, elección de sentido según el recorrido del pulgar y parada al
  alcanzar el rumbo. Conserva colisiones, aceleración y mirada independiente;
  WASD sigue siendo desplazamiento. Pausa, desconexión y watchdog cancelan el
  destino y exigen soltar antes de continuar.

- Salas del ecosistema con propuestas y acciones dentro de la escena estéreo;
  mirada, láser y mando; invalidación de contenido al cambiar la sesión.
- Contratos neutrales de presentación/acciones, cierre y cambios del anfitrión;
  no se transfieren al Home tokens, URLs firmadas ni servicios de negocio.
- Inicio opcional en modo visor y acceso espacial al pasillo de salas.

- Entrada y catálogo extraídos de VRLizate App, con tres temas y callbacks del host.
- Lobby espacial con catálogo inyectado y servicios prestados.
- Biblioteca de paquetes como UI pura: metadatos, avisos, disponibilidad y acciones
  suministradas por el anfitrión; protección frente a aperturas simultáneas.
- Formato .vrlz, descubrimiento local/web, transporte y visor trasladados al
  paquete hermano vrlizate_apps. Home no depende de Apps ni realiza estas
  operaciones.
- Ejemplo independiente que integra ambos paquetes, conserva temas y Home 3D,
  importa desde HTTPS o consulta índices JSON, y añade ejemplos solo por acción
  explícita.
- Pruebas de presentación, callbacks, estados y adaptación a escala de texto 200%.
