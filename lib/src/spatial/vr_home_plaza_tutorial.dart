import 'package:flutter/foundation.dart' show listEquals;
import 'package:vrlizate_avatar/vrlizate_avatar.dart';

import '../ecosystem/vr_home_ecosystem_room.dart';

final _english = RegExp(r'^en(?:[-_]|$)', caseSensitive: false);

/// The plaza's welcome guide keeps the same identity across Home layouts.
abstract final class VrHomePlazaTutorial {
  static const visitorId = 'plaza_social_1_b';
  static const name = 'VRilio';
  static const invitation =
      '¿Primera visita? Pulsa A y te enseño a recorrer VRlizate.';

  static bool isGuide(String id) => id == visitorId;

  static List<String> stepsFor(String language) =>
      _english.hasMatch(language) ? _englishSteps : steps;

  static bool isFinalStepText(String? text) {
    final trimmed = text?.trim();
    return trimmed == steps.last || trimmed == _englishSteps.last;
  }

  /// Button `A` caption while the visitor is engaged with VRilio:
  /// `Siguiente` on steps 1–5 and `Repetir` on the final tip.
  static String advanceActionLabel(String? liveText) =>
      isFinalStepText(liveText) ? 'Repetir' : 'Siguiente';

  /// Spatial dialogue panel button label (`Siguiente paso` vs `Repetir guía`).
  static String advancePanelLabel(String? liveText) =>
      isFinalStepText(liveText) ? 'Repetir guía' : 'Siguiente paso';

  /// Spatial speech-bubble footer while VRilio is narrating a guide tip.
  static String speakingBubbleHint(String? liveText) =>
      'A · ${advanceActionLabel(liveText)}   ·   X · Callar';

  /// Each instruction fits the spatial speech bubble and can be narrated offline.
  static const steps = <String>[
    'Soy VRilio, tu guía de VRlizate. Usa MOVER para caminar y MIRAR para girar. Para seguir, mírame de nuevo y pulsa A.',
    'Mira una banca de cerca. Cuando A diga «Sentarse», púlsalo. Usa B para levantarte.',
    'Elige una experiencia de la biblioteca con la cruceta y pulsa A. Ya dentro, mantén presionado B para confirmar tu regreso al Home.',
    'Para conversar conmigo, espera a que X diga «Hablar». Pulsa X y haz tu pregunta en voz alta. Una pausa envía la frase.',
    '¿Prefieres escribir? Mírame y pulsa L para abrir WordSphere. También puedes pulsar Y para pedirme una idea sobre la plaza.',
    'Usa «Pasar a VR» para enlazar otro teléfono como mando. Ya puedes explorar. Pulsa A si quieres repetir la guía.',
  ];

  // Keep the labels printed on the controller so visitors can find them.
  static const _englishSteps = <String>[
    'I’m VRilio, your VRlizate guide. Use MOVER to walk and MIRAR to turn. Look back at me and press A to continue.',
    'Look at a bench up close. When A says “Sentarse”, press it to sit. Press B to stand up.',
    'Use the D-pad to choose an experience in the library and press A. Once inside, hold B to confirm your return to Home.',
    'When X says “Hablar”, press it and ask me a question out loud. Pause to send it.',
    'Prefer to type? Look at me and press L to open WordSphere. Or press Y for a tip about the plaza.',
    'Choose “Pasar a VR” to pair another phone as a controller. You’re ready to explore. Press A to repeat this guide.',
  ];
}

/// Branded contextual host stationed at an experience lobby entrance.
class VrHomeExperienceGuideSpec {
  const VrHomeExperienceGuideSpec({
    required this.visitorId,
    required this.roomId,
    required this.displayName,
    required this.role,
    required this.voiceGender,
    required this.bodyColorArgb,
    required this.accentColorArgb,
    required this.invitation,
    required this.steps,
    this.species = VrAvatarSpecies.human,
    this.heightMeters = 1.68,
    this.cosmeticId,
  });

  final String visitorId;
  final String roomId;
  final String displayName;
  final String role;
  final VrAvatarVoiceGender voiceGender;
  final int bodyColorArgb;
  final int accentColorArgb;
  final String invitation;
  final List<String> steps;
  final VrAvatarSpecies species;
  final double heightMeters;
  final String? cosmeticId;
}

/// Catalog of dedicated host/guide NPCs stationed outside every experience lobby
/// (EMXI, Gigmeout, Cyberneom, Cine VR, Plazas Famosas, Arcade, PDF, etc.) so
/// visitors always have an in-world guide explaining what actually works inside.
abstract final class VrHomeExperienceGuides {
  static const idPrefix = 'experience_guide_';

  static bool isExperienceGuide(String id) => id.startsWith(idPrefix);

  static bool isAnyGuide(String id) =>
      VrHomePlazaTutorial.isGuide(id) || isExperienceGuide(id);

  static String visitorIdForRoom(String roomId) => '$idPrefix$roomId';

  /// Only translate the built-in script. Custom worlds retain their exact
  /// list, even when a host reuses one of the built-in visitor IDs.
  static List<String> stepsFor(
    String visitorId,
    List<String> steps,
    String language,
  ) {
    if (!_english.hasMatch(language) || !isExperienceGuide(visitorId)) {
      return steps;
    }
    final script = _scripts[visitorId.substring(idPrefix.length)];
    return script != null && listEquals(steps, script.es) ? script.en : steps;
  }

  /// Excludes custom dialogue and replies generated during a conversation.
  static bool isScriptLine(String visitorId, String text, String language) {
    if (!isExperienceGuide(visitorId)) return false;
    final script = _scripts[visitorId.substring(idPrefix.length)];
    if (script == null) return false;
    return (_english.hasMatch(language) ? script.en : script.es).contains(text);
  }

  // The HUD receives the original steps, but the live bubble can contain the
  // translation. Index by the opening line to avoid scanning all guides per frame.
  static final _byOpening = {
    for (final script in _scripts.values) script.es.first: script,
    for (final script in _scripts.values) script.en.first: script,
  };

  static bool isFinalStepText(List<String> steps, String? liveText) {
    final trimmed = liveText?.trim();
    if (steps.isEmpty || trimmed == null || trimmed.isEmpty) return false;
    if (trimmed == steps.last) return true;
    final script = _byOpening[steps.first];
    if (script == null) return false;
    return (trimmed == script.en.last && listEquals(steps, script.es)) ||
        (trimmed == script.es.last && listEquals(steps, script.en));
  }

  static String advanceActionLabel(List<String> steps, String? liveText) =>
      isFinalStepText(steps, liveText) ? 'Repetir' : 'Siguiente';

  static String advancePanelLabel(List<String> steps, String? liveText) =>
      isFinalStepText(steps, liveText) ? 'Repetir guía' : 'Siguiente consejo';

  static String speakingBubbleHint(List<String> steps, String? liveText) =>
      'A · ${advanceActionLabel(steps, liveText)}   ·   X · Callar';

  static const _exitHint =
      'Para entrar, acércate al acceso del lobby y pulsa A. Ya dentro, mantén presionado B un instante para confirmar si deseas volver al Home de VRlizate.';

  static const _englishExitHint =
      'Approach the lobby entrance and press A to enter. Once inside, hold B briefly to confirm your return to VRlizate Home.';

  static const _scripts = <String, ({List<String> es, List<String> en})>{
    'emxi': (
      es: [
        'En el lobby EMXI puedes abrir al instante la Sala de Lectura PDF en 1D, 2D o atril 3D con lectura en voz alta TTS y resúmenes IA, o conectar tu cuenta para leer tus libros y audiolibros.',
        _exitHint,
      ],
      en: [
        'In EMXI, open the PDF reader in 1D, 2D or on a 3D stand. Try read-aloud and AI summaries, or sign in for your books and audiobooks.',
        _englishExitHint,
      ],
    ),
    'gigmeout': (
      es: [
        'Bienvenido a Gigmeout. Desde este lobby entras directo al Escenario Musical VR para sentir música interactiva y audio espacial, o inicias sesión para explorar tu catálogo musical.',
        _exitHint,
      ],
      en: [
        'Welcome to Gigmeout. Enter the VR Music Stage for interactive music and spatial audio, or sign in to browse your music library.',
        _englishExitHint,
      ],
    ),
    'cyberneom': (
      es: [
        'Cyberneom es tu santuario de bienestar: aquí puedes entrar ahora mismo a la experiencia de manos holográficas y vMudras en VR, o abrir tus sesiones guiadas con tu cuenta.',
        _exitHint,
      ],
      en: [
        'Take a moment to relax in Cyberneom. Try holographic hands and vMudras in VR, or sign in to open your guided sessions.',
        _englishExitHint,
      ],
    ),
    'cinema': (
      es: [
        'En Cine VR disfrutas una gran pantalla curva estereoscópica con YouTube, cine abierto y tus propios videos locales del teléfono sin necesidad de iniciar sesión.',
        _exitHint,
      ],
      en: [
        'In Cine VR, watch YouTube, free films or videos from your phone on a big, curved 3D screen. You can start without signing in.',
        _englishExitHint,
      ],
    ),
    'free_streaming_tv': (
      es: [
        'Aquí tienes 8 canales gratuitos 24/7 con guía EPG en vivo, 24 películas y series bajo demanda y acceso directo a portales gratuitos como Pluto TV, Tubi y ViX.',
        _exitHint,
      ],
      en: [
        'Watch 8 free channels around the clock. Browse the live TV guide, 24 on-demand movies and shows, or free services like Pluto TV, Tubi and ViX.',
        _englishExitHint,
      ],
    ),
    'pdf_reading_vr': (
      es: [
        'Puedes abrir cualquier PDF local, la guía pública de la NASA o archivos grandes desde tu PC Dock Station en modo vectorial 1D o atril estereoscópico 3D con lectura en voz alta.',
        _exitHint,
      ],
      en: [
        'Open a local PDF, NASA’s public guide or large files from your Dock Station PC. Read in 1D vector mode or on a 3D stand, or listen as the text is read aloud.',
        _englishExitHint,
      ],
    ),
    'avatar': (
      es: [
        'En este estudio eliges especie, colores, estatura y accesorios en vivo con el mando. Funciona totalmente sin conexión y tu avatar aparece al instante en toda la plaza.',
        'Cuando termines tus ajustes en el panel del estudio, pulsa B para cerrar el panel y seguir explorando VRlizate.',
      ],
      en: [
        'Use the controller to change your avatar’s species, colors, height and accessories. It works offline and your changes appear across the plaza right away.',
        'When you’re done, press B to close the studio panel and keep exploring VRlizate.',
      ],
    ),
    'famous_malls': (
      es: [
        'Desde este lobby viajas a 4 Plazas Famosas 360° con arquitectura distinta, puestos VR funcionales y locales en renta listos para proyectos .vrlz.',
        _exitHint,
      ],
      en: [
        'Explore four famous malls in 360°. Each has its own architecture, interactive VR booths and spaces to rent for .vrlz projects.',
        _englishExitHint,
      ],
    ),
    'open_source_games': (
      es: [
        'Adentro recorres 23 salas dedicadas a juegos de la comunidad: puedes jugar Flutterflip al instante y consultar el código abierto y licencias de cada creador.',
        _exitHint,
      ],
      en: [
        'Explore 23 community game rooms. Play Flutterflip right away or check out each creator’s source code and license.',
        _englishExitHint,
      ],
    ),
    'rentable_domain_vr': (
      es: [
        'En este local puedes abrir cualquier dominio HTTPS como showroom interactivo en VR, importar un paquete .vrlz propio o recorrer los 48 locales en renta de las Plazas Famosas.',
        _exitHint,
      ],
      en: [
        'Open any HTTPS site as an interactive VR showroom, import your own .vrlz package or explore 48 spaces for rent in the famous malls.',
        _englishExitHint,
      ],
    ),
    'creator': (
      es: [
        'Desde Estudio Creador puedes importar y probar paquetes .vrlz locales directamente en tu dispositivo sin recompilar VRlizate.',
        _exitHint,
      ],
      en: [
        'In the Creator Studio, import and test local .vrlz packages right on your device without rebuilding VRlizate.',
        _englishExitHint,
      ],
    ),
    'social': (
      es: [
        'En el lobby de Muro Social puedes sentarte en los sofás o iniciar sesión con tu cuenta Open Neom para recorrer publicaciones de tu comunidad con el mando.',
        'También puedes conversar por voz con cualquier personaje de la plaza pulsando X o escribir en el aire con L para abrir WordSphere.',
      ],
      en: [
        'Take a seat on the sofas in Muro Social, or sign in to Open Neom and use the controller to browse your community’s posts.',
        'Press X to talk to anyone in the plaza, or press L to open WordSphere and write in the air.',
      ],
    ),
    'profile': (
      es: [
        'Mi Perfil conecta tu cuenta Open Neom para consultar tu tarjeta personal, seguidores y administrar tu sesión dentro de VRlizate.',
        'Si exploras sin cuenta todavía, todas las plazas, Cine VR, Lectura PDF, Mi Avatar y los mundos locales funcionan de inmediato.',
      ],
      en: [
        'In Mi Perfil, connect your Open Neom account to see your profile card, check your followers and manage your VRlizate session.',
        'Even without an account, you can explore every plaza, visit Cine VR, read PDFs, edit your avatar and enter local worlds.',
      ],
    ),
  };

  static VrHomeExperienceGuideSpec forRoom(
    VrHomeEcosystemRoom room, {
    int index = 0,
  }) {
    final id = visitorIdForRoom(room.id);
    switch (room.id) {
      case 'emxi':
        return VrHomeExperienceGuideSpec(
          visitorId: id,
          roomId: room.id,
          displayName: 'Elena',
          role: 'Guía EMXI',
          voiceGender: VrAvatarVoiceGender.female,
          bodyColorArgb: 0xFF8C1419,
          accentColorArgb: 0xFFC83232,
          heightMeters: 1.66,
          cosmeticId: VrAvatarCosmeticCatalog.wayfinder,
          invitation:
              '¡Hola! Soy Elena, guía de EMXI. Pulsa A y te cuento cómo leer aquí en VR.',
          steps: _scripts[room.id]!.es,
        );
      case 'gigmeout':
        return VrHomeExperienceGuideSpec(
          visitorId: id,
          roomId: room.id,
          displayName: 'Bruno',
          role: 'Anfitrión Gigmeout',
          voiceGender: VrAvatarVoiceGender.male,
          bodyColorArgb: 0xFF2344A5,
          accentColorArgb: 0xFF4178FF,
          heightMeters: 1.76,
          cosmeticId: VrAvatarCosmeticCatalog.neon,
          invitation:
              '¡Qué onda! Soy Bruno en Gigmeout. Pulsa A para ver la experiencia musical.',
          steps: _scripts[room.id]!.es,
        );
      case 'cyberneom':
        return VrHomeExperienceGuideSpec(
          visitorId: id,
          roomId: room.id,
          displayName: 'Aura',
          role: 'Guía Cyberneom',
          voiceGender: VrAvatarVoiceGender.female,
          bodyColorArgb: 0xFF6E288C,
          accentColorArgb: 0xFFB86BFF,
          heightMeters: 1.65,
          cosmeticId: VrAvatarCosmeticCatalog.aurora,
          invitation:
              'Hola, soy Aura en Cyberneom. Pulsa A para conocer este santuario de calma.',
          steps: _scripts[room.id]!.es,
        );
      case 'cinema':
        return VrHomeExperienceGuideSpec(
          visitorId: id,
          roomId: room.id,
          displayName: 'Lucía',
          role: 'Anfitriona Cine VR',
          voiceGender: VrAvatarVoiceGender.female,
          bodyColorArgb: 0xFF8B1D34,
          accentColorArgb: 0xFFFFD166,
          heightMeters: 1.67,
          invitation:
              '¡Pasa a Cine VR! Soy Lucía; pulsa A para saber qué puedes proyectar adentro.',
          steps: _scripts[room.id]!.es,
        );
      case 'free_streaming_tv':
        return VrHomeExperienceGuideSpec(
          visitorId: id,
          roomId: room.id,
          displayName: 'Gael',
          role: 'Guía TV Gratis',
          voiceGender: VrAvatarVoiceGender.male,
          bodyColorArgb: 0xFF0E3A53,
          accentColorArgb: 0xFF00E5FF,
          heightMeters: 1.74,
          cosmeticId: VrAvatarCosmeticCatalog.neon,
          invitation:
              'Soy Gael, guía del Multiplex TV 24/7. Pulsa A y te muestro los canales en vivo.',
          steps: _scripts[room.id]!.es,
        );
      case 'pdf_reading_vr':
        return VrHomeExperienceGuideSpec(
          visitorId: id,
          roomId: room.id,
          displayName: 'Clara',
          role: 'Curadora PDF',
          voiceGender: VrAvatarVoiceGender.female,
          bodyColorArgb: 0xFF0369A1,
          accentColorArgb: 0xFF38BDF8,
          heightMeters: 1.64,
          invitation:
              'Hola, soy Clara en Biblioteca PDF. Pulsa A para ver cómo abrir cualquier libro.',
          steps: _scripts[room.id]!.es,
        );
      case 'avatar':
        return VrHomeExperienceGuideSpec(
          visitorId: id,
          roomId: room.id,
          displayName: 'Dante',
          role: 'Estilista Avatar',
          voiceGender: VrAvatarVoiceGender.male,
          bodyColorArgb: 0xFF1E7E8B,
          accentColorArgb: 0xFF4CE5E2,
          heightMeters: 1.75,
          cosmeticId: VrAvatarCosmeticCatalog.aurora,
          invitation:
              '¡Hola! Soy Dante en Mi Avatar. Pulsa A si quieres diseñar tu presencia en VR.',
          steps: _scripts[room.id]!.es,
        );
      case 'famous_malls':
        return VrHomeExperienceGuideSpec(
          visitorId: id,
          roomId: room.id,
          displayName: 'Renata',
          role: 'Guía de Plazas',
          voiceGender: VrAvatarVoiceGender.female,
          bodyColorArgb: 0xFF14532D,
          accentColorArgb: 0xFFF59E0B,
          heightMeters: 1.69,
          cosmeticId: VrAvatarCosmeticCatalog.wayfinder,
          invitation:
              'Soy Renata. Pulsa A para viajar a Milán, Artz México, Dubái o Marina Bay en 360°.',
          steps: _scripts[room.id]!.es,
        );
      case 'open_source_games':
        return VrHomeExperienceGuideSpec(
          visitorId: id,
          roomId: room.id,
          displayName: 'Tadeo',
          role: 'Guía Arcade',
          voiceGender: VrAvatarVoiceGender.male,
          bodyColorArgb: 0xFF4C1D95,
          accentColorArgb: 0xFF00F5D4,
          heightMeters: 1.72,
          cosmeticId: VrAvatarCosmeticCatalog.neon,
          invitation:
              '¡Ey! Soy Tadeo en Juegos Open Source. Pulsa A para conocer las 23 salas arcade.',
          steps: _scripts[room.id]!.es,
        );
      case 'rentable_domain_vr':
        return VrHomeExperienceGuideSpec(
          visitorId: id,
          roomId: room.id,
          displayName: 'Nora',
          role: 'Asesora Espacial',
          voiceGender: VrAvatarVoiceGender.female,
          bodyColorArgb: 0xFF0F766E,
          accentColorArgb: 0xFFF59E0B,
          heightMeters: 1.68,
          invitation:
              'Soy Nora. Pulsa A y te explico cómo proyectar tu dominio web o paquete .vrlz aquí.',
          steps: _scripts[room.id]!.es,
        );
      case 'creator':
        return VrHomeExperienceGuideSpec(
          visitorId: id,
          roomId: room.id,
          displayName: 'Leo',
          role: 'Mentor Creador',
          voiceGender: VrAvatarVoiceGender.male,
          bodyColorArgb: 0xFF312E81,
          accentColorArgb: 0xFFC084FC,
          heightMeters: 1.74,
          invitation:
              '¡Hola creador! Soy Leo. Pulsa A para ver qué herramientas .vrlz están activas aquí.',
          steps: _scripts[room.id]!.es,
        );
      case 'social':
        return VrHomeExperienceGuideSpec(
          visitorId: id,
          roomId: room.id,
          displayName: 'Maya',
          role: 'Anfitriona Social',
          voiceGender: VrAvatarVoiceGender.female,
          bodyColorArgb: 0xFF9A3412,
          accentColorArgb: 0xFFF59E0B,
          heightMeters: 1.66,
          invitation:
              '¡Hola! Soy Maya en Muro Social. Pulsa A para saber cómo ver la comunidad aquí.',
          steps: _scripts[room.id]!.es,
        );
      case 'profile':
        return VrHomeExperienceGuideSpec(
          visitorId: id,
          roomId: room.id,
          displayName: 'Julián',
          role: 'Guía de Perfil',
          voiceGender: VrAvatarVoiceGender.male,
          bodyColorArgb: 0xFF1E3A8A,
          accentColorArgb: 0xFF60A5FA,
          heightMeters: 1.75,
          invitation:
              'Hola, soy Julián en Mi Perfil. Pulsa A para conocer tu espacio personal.',
          steps: _scripts[room.id]!.es,
        );
      default:
        const fallbackNames = <(String, VrAvatarVoiceGender)>[
          ('Sofía', VrAvatarVoiceGender.female),
          ('Emilio', VrAvatarVoiceGender.male),
          ('Camila', VrAvatarVoiceGender.female),
          ('Andrés', VrAvatarVoiceGender.male),
          ('Valeria', VrAvatarVoiceGender.female),
          ('Nicolás', VrAvatarVoiceGender.male),
        ];
        final picked = fallbackNames[index % fallbackNames.length];
        final cleanDesc = room.description.trim();
        final step1 = room.isForLease
            ? 'Soy ${picked.$1}, guía de «${room.title}». Este local está disponible en renta para proyectar un sitio web en VR o montar una experiencia .vrlz.'
            : 'Soy ${picked.$1}, guía de «${room.title}». ${cleanDesc.isNotEmpty ? cleanDesc : 'Acércate al acceso para vivir esta experiencia en VR.'}';
        return VrHomeExperienceGuideSpec(
          visitorId: id,
          roomId: room.id,
          displayName: picked.$1,
          role: room.isForLease ? 'Asesor de Local' : 'Guía de Experiencia',
          voiceGender: picked.$2,
          bodyColorArgb: room.accent,
          accentColorArgb: 0xFFF8FAFC,
          heightMeters: picked.$2 == VrAvatarVoiceGender.female ? 1.65 : 1.74,
          invitation:
              '¡Hola! Soy ${picked.$1}, guía de «${room.title}». Pulsa A para saber qué hacer aquí.',
          steps: [step1, _exitHint],
        );
    }
  }
}
