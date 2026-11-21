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
    'Elige una experiencia de la biblioteca con la cruceta y pulsa A. Para entrar a una sala, acércate y mira su acceso.',
    'Para conversar conmigo, espera a que X diga «Hablar». Pulsa X y haz tu pregunta en voz alta. Una pausa envía la frase.',
    '¿Prefieres escribir? Mírame y pulsa L para abrir WordSphere. También puedes pulsar Y para pedirme una idea sobre la plaza.',
    'Usa «Pasar a VR» para enlazar otro teléfono como mando. Ya puedes explorar. Pulsa A si quieres repetir la guía.',
  ];
}
