import 'package:sint/sint.dart';
import 'package:vrlizate_commons/vrlizate_commons.dart';

/// Translation and user-facing copy constants for `vrlizate_home`.
abstract final class VrHomeTranslationConstants {
  static const String brandTitle = 'VRlizate';
  static const String heroHeadline = 'Tu espacio, a tu manera';
  static const String heroSubtitleVisorOnly =
      'Entra con tu visor y descubre cada app en su habitación virtual.';
  static const String heroSubtitleExploreAndVisor =
      'Explora en tu teléfono o entra con un visor.';
  static const String heroSubtitleAllModes =
      'Elige una opción rápida: iniciar de golpe, visor con QR mutuo o joystick.';
  static const String openingSpaceLabel = 'Abriendo tu espacio…';

  static const String defaultControllerInstructions =
      '1. Conecta ambos a la misma red Wi-Fi.\n'
      '2. Abre el visor en uno.\n'
      '3. Elige mando en el otro y escanea el QR.';

  static const String visorBadge = 'VISOR · PEDIR QR';
  static const String visorTitle = 'Usar como visor';
  static const String visorDescription =
      'Pide el QR al Joystick primero para sincronizar antes de entrar.';
  static const String visorAction = 'Entrar a VRlizate Home';

  static const String controllerBadge = 'JOYSTICK · MANDO VR';
  static const String controllerTitle = 'Usar como mando';
  static const String controllerDescription =
      'Escanea el QR del visor o reconecta tu smartphone mando.';
  static const String controllerAction = 'Escanear QR / Conectar mando';

  static const String enterEcosystemHomeAction = 'Entrar a mi casa';
  static const String resumeLastControllerAction = 'Reanudar último mando';
  static const String forgetPairingAction = 'Olvidar vínculo';
  static const String twoPhonesSectionTitle = 'Para usar dos teléfonos';

  static const String handheldBadge = 'PORTÁTIL · 1 TELÉFONO';
  static const String handheldTitle = 'Iniciar de golpe';
  static const String handheldDescription =
      'Modo consola portátil estilo Steam Deck en 1 smartphone sin visor.';
  static const String handheldAction = 'Probar sin visor';

  static const String settingsBadge = 'AJUSTES · OPCIONES';
  static const String settingsTitle = 'Ajustes';
  static const String settingsDescription = 'Cuenta y seguimiento físico.';

  static const String splashBadge = 'VRLIZATE · HOME ESPACIAL 3D';
  static const String splashSyncingTitle =
      'Sincronizando Joystick y abriendo Home VR…';
  static const String splashLoadingTitle = 'Cargando entorno 3D del Home VR…';
  static const String splashSubtitle =
      'Preparando cámaras estereoscópicas, salas virtuales y controles espaciales';

  static const String portableWorldCategoryLabel = 'PORTAL DE MUNDO .VRLW';
  static const String portableWorldEyebrow = 'PORTAL DE MUNDO .VRLW';
  static const String portableWorldDefaultSubtitle =
      'Mundo portátil .vrlw · Explora sus espacios y portales';
  static const String portableWorldEnterActionLabel = 'Entrar al mundo .vrlw';

  static const String mainMenuSummonedStatus =
      'Menú principal y opciones frente a ti · Pulsa L para ocultar';
  static const String mainMenuHiddenStatus =
      'Menú principal oculto · Pulsa L o X/Y para invocarlo aquí';

  static const String optionsDockLabel = 'Opciones';
  static const String optionsOpenedStatus =
      'Opciones espaciales abiertas · Mirada, A o láser · B: cerrar';
  static const String optionsClosedStatus =
      'Opciones cerradas · Continúa explorando el Mall';
  static const String optionsPanelTitle = 'OPCIONES Y MENÚ RÁPIDO VR';
  static const String optionsPanelSubtitle =
      'AJUSTES ESPACIALES EN CUALQUIER LUGAR · B: CERRAR';
  static const String optionsPanelDescription =
      'Configura tu visor, ambiente, calidad y sensores sin salir de donde estás.';
  static const String optionsLookPrefix = 'Ambiente: ';
  static const String optionsQualityPrefix = 'Calidad: ';
  static const String optionsRecenterLabel = 'Recentrar vista';
  static const String optionsSpatialSensorsLabel = 'Sensores 3D';
  static const String optionsCastLabel = 'Compartir vista';
  static const String optionsPairLabel = 'Mando QR';
  static const String optionsCalibrateLensesLabel = 'Calibrar lentes';
  static const String optionsMallPlazaLabel = 'Ir a Plaza Mall';
  static const String controllerMenuActionLabel = 'Menú / Opciones';

  static const Map<String, String> esTranslations = <String, String>{
    brandTitle: brandTitle,
    heroHeadline: heroHeadline,
    heroSubtitleVisorOnly: heroSubtitleVisorOnly,
    heroSubtitleExploreAndVisor: heroSubtitleExploreAndVisor,
    heroSubtitleAllModes: heroSubtitleAllModes,
    openingSpaceLabel: openingSpaceLabel,
    visorBadge: visorBadge,
    visorTitle: visorTitle,
    visorDescription: visorDescription,
    visorAction: visorAction,
    controllerBadge: controllerBadge,
    controllerTitle: controllerTitle,
    controllerDescription: controllerDescription,
    controllerAction: controllerAction,
    enterEcosystemHomeAction: enterEcosystemHomeAction,
    resumeLastControllerAction: resumeLastControllerAction,
    forgetPairingAction: forgetPairingAction,
    twoPhonesSectionTitle: twoPhonesSectionTitle,
    handheldBadge: handheldBadge,
    handheldTitle: handheldTitle,
    handheldDescription: handheldDescription,
    handheldAction: handheldAction,
    settingsBadge: settingsBadge,
    settingsTitle: settingsTitle,
    settingsDescription: settingsDescription,
    optionsDockLabel: optionsDockLabel,
    optionsPanelTitle: optionsPanelTitle,
    optionsRecenterLabel: optionsRecenterLabel,
    optionsSpatialSensorsLabel: optionsSpatialSensorsLabel,
    optionsCastLabel: optionsCastLabel,
    optionsPairLabel: optionsPairLabel,
    optionsCalibrateLensesLabel: optionsCalibrateLensesLabel,
    controllerMenuActionLabel: controllerMenuActionLabel,
  };

  static const Map<String, String> enTranslations = <String, String>{
    brandTitle: 'VRlizate',
    heroHeadline: 'Your space, your way',
    heroSubtitleVisorOnly:
        'Put on your visor and discover every app in its virtual room.',
    heroSubtitleExploreAndVisor: 'Explore on your phone or enter with a visor.',
    heroSubtitleAllModes:
        'Choose a quick start: jump right in, visor with mutual QR, or joystick.',
    openingSpaceLabel: 'Opening your space…',
    visorBadge: 'VISOR · REQUEST QR',
    visorTitle: 'Use as visor',
    visorDescription:
        'Ask the Joystick for a QR first to sync before entering.',
    visorAction: 'Enter VRlizate Home',
    controllerBadge: 'JOYSTICK · VR CONTROLLER',
    controllerTitle: 'Use as controller',
    controllerDescription:
        'Scan the visor QR or reconnect your smartphone joystick.',
    controllerAction: 'Scan QR / Connect controller',
    enterEcosystemHomeAction: 'Enter my home',
    resumeLastControllerAction: 'Resume last controller',
    forgetPairingAction: 'Forget pairing',
    twoPhonesSectionTitle: 'Using two phones',
    handheldBadge: 'HANDHELD · 1 PHONE',
    handheldTitle: 'Start right away',
    handheldDescription:
        'Handheld Steam Deck-style mode on 1 smartphone without a visor.',
    handheldAction: 'Try without visor',
    settingsBadge: 'SETTINGS · OPTIONS',
    settingsTitle: 'Settings',
    settingsDescription: 'Account and physical tracking.',
    optionsDockLabel: 'Options',
    optionsPanelTitle: 'VR OPTIONS & QUICK MENU',
    optionsRecenterLabel: 'Recenter view',
    optionsSpatialSensorsLabel: '3D Sensors',
    optionsCastLabel: 'Share view',
    optionsPairLabel: 'QR Controller',
    optionsCalibrateLensesLabel: 'Calibrate lenses',
    controllerMenuActionLabel: 'Menu / Options',
  };

  static void registerTranslations() {
    VrTranslationRegistry.registerModule(
      moduleId: 'vrlizate_home',
      es: esTranslations,
      en: enTranslations,
    );
  }

  static String localized(String key) {
    registerTranslations();
    return key.tr;
  }
}
