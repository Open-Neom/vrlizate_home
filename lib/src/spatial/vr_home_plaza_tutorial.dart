import 'package:vrlizate_avatar/vrlizate_avatar.dart';

import '../ecosystem/vr_home_ecosystem_room.dart';

/// The plaza's welcome guide keeps the same identity across Home layouts.
abstract final class VrHomePlazaTutorial {
  static const visitorId = 'plaza_social_1_b';
  static const name = 'VRilio';
  static const invitation = '¿Primera visita? Pulsa A y te enseño a recorrer VRlizate.';

  static bool isGuide(String id) => id == visitorId;

  static bool isFinalStepText(String? text) {
    final trimmed = text?.trim();
    return trimmed != null && trimmed == steps.last;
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
    'Soy VRilio, tu guía. Usa MOVER para caminar y MIRAR para girar. Cuando quieras seguir, vuelve a mirarme y pulsa A.',
    'Mira una banca de cerca. Cuando A diga «Sentarse», púlsalo. Usa B para levantarte.',
    'Elige una experiencia de la biblioteca con la cruceta y pulsa A. Ya dentro, mantén presionado B para confirmar tu regreso al Home.',
    'Para conversar conmigo, espera a que X diga «Hablar». Pulsa X y haz tu pregunta en voz alta. Una pausa envía la frase.',
    '¿Prefieres escribir? Mírame y pulsa L para abrir WordSphere. También puedes pulsar Y para pedirme una idea sobre la plaza.',
    'Usa «Pasar a VR» para enlazar otro teléfono como mando. Ya puedes explorar. Pulsa A si quieres repetir la guía.',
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

  static bool isFinalStepText(List<String> steps, String? liveText) {
    if (steps.isEmpty) return false;
    final trimmed = liveText?.trim();
    return trimmed != null && trimmed == steps.last;
  }

  static String advanceActionLabel(List<String> steps, String? liveText) =>
      isFinalStepText(steps, liveText) ? 'Repetir' : 'Siguiente';

  static String advancePanelLabel(List<String> steps, String? liveText) =>
      isFinalStepText(steps, liveText) ? 'Repetir guía' : 'Siguiente consejo';

  static String speakingBubbleHint(List<String> steps, String? liveText) =>
      'A · ${advanceActionLabel(steps, liveText)}   ·   X · Callar';

  static const _exitHint =
      'Para entrar, acércate al acceso del lobby y pulsa A. Ya dentro, mantén presionado B un instante para confirmar si deseas volver al Home de VRlizate.';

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
          steps: const [
            'En el lobby EMXI puedes abrir al instante la Sala de Lectura PDF en 1D, 2D o atril 3D con lectura en voz alta TTS y resúmenes IA, o conectar tu cuenta para leer tus libros y audiolibros.',
            _exitHint,
          ],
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
          steps: const [
            'Bienvenido a Gigmeout. Desde este lobby entras directo al Escenario Musical VR para sentir música interactiva y audio espacial, o inicias sesión para explorar tu catálogo musical.',
            _exitHint,
          ],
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
          steps: const [
            'Cyberneom es tu santuario de bienestar: aquí puedes entrar ahora mismo a la experiencia de manos holográficas y eMudras en VR, o abrir tus sesiones guiadas con tu cuenta.',
            _exitHint,
          ],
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
          steps: const [
            'En Cine VR disfrutas una gran pantalla curva estereoscópica con YouTube, cine abierto y tus propios videos locales del teléfono sin necesidad de iniciar sesión.',
            _exitHint,
          ],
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
          steps: const [
            'Aquí tienes 8 canales gratuitos 24/7 con guía EPG en vivo, 24 películas y series bajo demanda y acceso directo a portales gratuitos como Pluto TV, Tubi y ViX.',
            _exitHint,
          ],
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
          steps: const [
            'Puedes abrir cualquier PDF local, la guía pública de la NASA o archivos grandes desde tu PC Faro en modo vectorial 1D o atril estereoscópico 3D con lectura en voz alta.',
            _exitHint,
          ],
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
          steps: const [
            'En este estudio eliges especie, colores, estatura y accesorios en vivo con el mando. Funciona totalmente sin conexión y tu avatar aparece al instante en toda la plaza.',
            'Cuando termines tus ajustes en el panel del estudio, pulsa B para cerrar el panel y seguir explorando VRlizate.',
          ],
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
          steps: const [
            'Desde este lobby viajas a 4 Plazas Famosas 360° con arquitectura distinta, puestos VR funcionales y locales en renta listos para proyectos .vrlz.',
            _exitHint,
          ],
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
          steps: const [
            'Adentro recorres 23 salas dedicadas a juegos de la comunidad: puedes jugar Flutterflip al instante y consultar el código abierto y licencias de cada creador.',
            _exitHint,
          ],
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
          steps: const [
            'En este local puedes abrir cualquier dominio HTTPS como showroom interactivo en VR, importar un paquete .vrlz propio o recorrer los 48 locales en renta de las Plazas Famosas.',
            _exitHint,
          ],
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
          steps: const [
            'Desde Estudio Creador puedes importar y probar paquetes .vrlz locales directamente en tu dispositivo sin recompilar VRlizate.',
            _exitHint,
          ],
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
          steps: const [
            'En el lobby de Muro Social puedes sentarte en los sofás o iniciar sesión con tu cuenta Open Neom para recorrer publicaciones de tu comunidad con el mando.',
            'También puedes conversar por voz con cualquier personaje de la plaza pulsando X o escribir en el aire con L para abrir WordSphere.',
          ],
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
          steps: const [
            'Mi Perfil conecta tu cuenta Open Neom para consultar tu tarjeta personal, seguidores y administrar tu sesión dentro de VRlizate.',
            'Si exploras sin cuenta todavía, todas las plazas, Cine VR, Lectura PDF, Mi Avatar y los mundos locales funcionan de inmediato.',
          ],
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
