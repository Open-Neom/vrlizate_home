import '../ecosystem/vr_home_ecosystem_room.dart';

/// Distinct architectural lobby silhouette rendered on a storefront's facade
/// so every experience reads as a signature venue lobby rather than a uniform
/// boxy unit.
enum HomeLobbyFacadeStyle {
  classicLibrary,
  concertStage,
  meditationSanctuary,
  cinemaMarquee,
  studioAtelier,
  communityLounge,
  makerArcade,
}

/// Architectural identity only. These labels do not assert remote availability.
class HomeRoomIdentity {
  const HomeRoomIdentity(
    this.category,
    this.floor,
    this.wall,
    this.furniture, {
    int? facade,
    int? canopy,
    int? glow,
    int? carpet,
    this.facadeStyle = HomeLobbyFacadeStyle.studioAtelier,
  }) : _facade = facade,
       _canopy = canopy,
       _glow = glow,
       _carpet = carpet;

  final String category;
  final int floor, wall, furniture;
  final int? _facade;
  final int? _canopy;
  final int? _glow;
  final int? _carpet;
  final HomeLobbyFacadeStyle facadeStyle;

  int get facade => _facade ?? furniture;
  int get canopy => _canopy ?? furniture;
  int get glow => _glow ?? furniture;
  int get carpet => _carpet ?? furniture;

  /// Resolves bespoke platform-branded lobby architecture first (`emxi`,
  /// `gigmeout`, `cyberneom`, `cinema`, `free_streaming_tv`, `pdf_reading_vr`,
  /// `famous_malls`, etc.) and falls back to [forPurpose].
  static HomeRoomIdentity forRoom(VrHomeEcosystemRoom room) =>
      switch (room.id) {
        // EMXI: Official Borgoña (#8C1419) + Azul Rey EMXI (#0F1B69) + EMXI Red (#C83232)
        'emxi' => const HomeRoomIdentity(
          'EMXI · SALÓN LITERARIO',
          0xFF3E2A22,
          0xFFF3E6D3,
          0xFF5A2520,
          facade: 0xFF0F1B69,
          canopy: 0xFF8C1419,
          glow: 0xFFC83232,
          carpet: 0xFF8C1419,
          facadeStyle: HomeLobbyFacadeStyle.classicLibrary,
        ),
        // Biblioteca PDF: Deep Sapphire & Warm Parchment Reading Sanctuary
        'pdf_reading_vr' => const HomeRoomIdentity(
          'BIBLIOTECA PDF · LECTURA VR',
          0xFF475569,
          0xFFEAF3FA,
          0xFF1E3A5F,
          facade: 0xFF0C4A6E,
          canopy: 0xFF0369A1,
          glow: 0xFF38BDF8,
          carpet: 0xFF0284C7,
          facadeStyle: HomeLobbyFacadeStyle.classicLibrary,
        ),
        // Gigmeout: Official Gigmeout Deep Royal Blue (#2344A5 / #14265F) + Electric Blue (#4178FF)
        'gigmeout' => const HomeRoomIdentity(
          'GIGMEOUT · LOBBY DE CONCIERTOS',
          0xFF1A2238,
          0xFF23325C,
          0xFF14265F,
          facade: 0xFF14265F,
          canopy: 0xFF2344A5,
          glow: 0xFF4178FF,
          carpet: 0xFF2344A5,
          facadeStyle: HomeLobbyFacadeStyle.concertStage,
        ),
        // Cyberneom: Official Cyberneom Royal Violet (#6E288C / #4F1964) + Purple (#8C3CB4) + Gold (#D97706)
        'cyberneom' => const HomeRoomIdentity(
          'CYBERNEOM · SANTUARIO DE BIENESTAR',
          0xFF2C213D,
          0xFFE8DCF2,
          0xFF4F1964,
          facade: 0xFF4F1964,
          canopy: 0xFF6E288C,
          glow: 0xFFB86BFF,
          carpet: 0xFF6E288C,
          facadeStyle: HomeLobbyFacadeStyle.meditationSanctuary,
        ),
        // Cine VR: Art-Deco Velvet Crimson & Marquee Gold
        'cinema' => const HomeRoomIdentity(
          'CINE VR · GRAN AUDITORIO',
          0xFF3B1E28,
          0xFF562938,
          0xFF8B1D34,
          facade: 0xFF4A1525,
          canopy: 0xFFB81D3A,
          glow: 0xFFFFD166,
          carpet: 0xFF9F1239,
          facadeStyle: HomeLobbyFacadeStyle.cinemaMarquee,
        ),
        // Multiplex TV & Cine Gratis 24/7: Broadcast Studio Navy & Electric Cyan
        'free_streaming_tv' => const HomeRoomIdentity(
          'MULTIPLEX TV 24/7 · EPG',
          0xFF162436,
          0xFF21354D,
          0xFF0E3A53,
          facade: 0xFF0B1C2E,
          canopy: 0xFF0E7490,
          glow: 0xFF00E5FF,
          carpet: 0xFF0891B2,
          facadeStyle: HomeLobbyFacadeStyle.cinemaMarquee,
        ),
        // Mi Avatar: Atelier Teal & Blup/Itzli Turquoise Studio
        'avatar' => const HomeRoomIdentity(
          'ESTUDIO DE AVATARES',
          0xFF2B4C52,
          0xFFDDF3F2,
          0xFF1E7E8B,
          facade: 0xFF164E63,
          canopy: 0xFF28B5C0,
          glow: 0xFF4CE5E2,
          carpet: 0xFF0E7490,
          facadeStyle: HomeLobbyFacadeStyle.studioAtelier,
        ),
        // Mi Perfil: Sapphire Personal Gallery
        'profile' => const HomeRoomIdentity(
          'GALERÍA PERSONAL',
          0xFF2E3D59,
          0xFFE2EBF7,
          0xFF2B4C8C,
          facade: 0xFF1E3A8A,
          canopy: 0xFF2563EB,
          glow: 0xFF60A5FA,
          carpet: 0xFF1D4ED8,
          facadeStyle: HomeLobbyFacadeStyle.studioAtelier,
        ),
        // Muro Social: Sunlit Terracotta & Warm Timber Community Lounge
        'social' => const HomeRoomIdentity(
          'ENCUENTROS Y COMUNIDAD',
          0xFF6E4B3A,
          0xFFF5E6D8,
          0xFFB85D3B,
          facade: 0xFF9A3412,
          canopy: 0xFFD97706,
          glow: 0xFFF59E0B,
          carpet: 0xFFC2410C,
          facadeStyle: HomeLobbyFacadeStyle.communityLounge,
        ),
        // Plazas Famosas 360°: Grand Galleria Emerald & Champagne Gold
        'famous_malls' => const HomeRoomIdentity(
          'PLAZAS FAMOSAS 360°',
          0xFF2A423C,
          0xFFF3ECDD,
          0xFF1E4D45,
          facade: 0xFF14532D,
          canopy: 0xFFB45309,
          glow: 0xFFF59E0B,
          carpet: 0xFF065F46,
          facadeStyle: HomeLobbyFacadeStyle.communityLounge,
        ),
        // Estudio Creador: Maker Indigo & Electric Violet Lab
        'creator' => const HomeRoomIdentity(
          'TALLER DE EXPERIENCIAS',
          0xFF2A264A,
          0xFFE7E2F7,
          0xFF5B3FA8,
          facade: 0xFF312E81,
          canopy: 0xFF6D28D9,
          glow: 0xFFC084FC,
          carpet: 0xFF4C1D95,
          facadeStyle: HomeLobbyFacadeStyle.makerArcade,
        ),
        // Juegos Open Source: Neon Arcade Violet & Electric Mint
        'open_source_games' => const HomeRoomIdentity(
          'JUEGOS Y CREADORES',
          0xFF262340,
          0xFFDFDAF5,
          0xFF4C3A85,
          facade: 0xFF2E1065,
          canopy: 0xFF6D28D9,
          glow: 0xFF00F5D4,
          carpet: 0xFF4C1D95,
          facadeStyle: HomeLobbyFacadeStyle.makerArcade,
        ),
        _ => forPurpose(room.purpose),
      };

  static HomeRoomIdentity forPurpose(VrHomeRoomPurpose purpose) =>
      switch (purpose) {
        VrHomeRoomPurpose.openSourceGames => const HomeRoomIdentity(
          'JUEGOS Y CREADORES',
          0xFF2A2644,
          0xFFDFDAF5,
          0xFF4C4368,
          facade: 0xFF2E1065,
          canopy: 0xFF6D28D9,
          glow: 0xFF00F5D4,
          carpet: 0xFF4C1D95,
          facadeStyle: HomeLobbyFacadeStyle.makerArcade,
        ),
        VrHomeRoomPurpose.avatar => const HomeRoomIdentity(
          'ESTUDIO DE AVATARES',
          0xFF2B4C52,
          0xFFDDF3F2,
          0xFF1E7E8B,
          facade: 0xFF164E63,
          canopy: 0xFF28B5C0,
          glow: 0xFF4CE5E2,
          carpet: 0xFF0E7490,
          facadeStyle: HomeLobbyFacadeStyle.studioAtelier,
        ),
        VrHomeRoomPurpose.profile => const HomeRoomIdentity(
          'GALERÍA PERSONAL',
          0xFF2E3D59,
          0xFFE2EBF7,
          0xFF2B4C8C,
          facade: 0xFF1E3A8A,
          canopy: 0xFF2563EB,
          glow: 0xFF60A5FA,
          carpet: 0xFF1D4ED8,
          facadeStyle: HomeLobbyFacadeStyle.studioAtelier,
        ),
        VrHomeRoomPurpose.social => const HomeRoomIdentity(
          'ENCUENTROS Y COMUNIDAD',
          0xFF6E4B3A,
          0xFFF5E6D8,
          0xFFB85D3B,
          facade: 0xFF9A3412,
          canopy: 0xFFD97706,
          glow: 0xFFF59E0B,
          carpet: 0xFFC2410C,
          facadeStyle: HomeLobbyFacadeStyle.communityLounge,
        ),
        VrHomeRoomPurpose.creation => const HomeRoomIdentity(
          'TALLER DE EXPERIENCIAS',
          0xFF2A264A,
          0xFFE7E2F7,
          0xFF5B3FA8,
          facade: 0xFF312E81,
          canopy: 0xFF6D28D9,
          glow: 0xFFC084FC,
          carpet: 0xFF4C1D95,
          facadeStyle: HomeLobbyFacadeStyle.makerArcade,
        ),
        VrHomeRoomPurpose.reading => const HomeRoomIdentity(
          'LIBROS Y AUDIOLIBROS',
          0xFF3E2A22,
          0xFFF3E6D3,
          0xFF5A2520,
          facade: 0xFF0F1B69,
          canopy: 0xFF8C1419,
          glow: 0xFFC83232,
          carpet: 0xFF8C1419,
          facadeStyle: HomeLobbyFacadeStyle.classicLibrary,
        ),
        VrHomeRoomPurpose.music => const HomeRoomIdentity(
          'MÚSICA Y ESCUCHA',
          0xFF1A2238,
          0xFF23325C,
          0xFF14265F,
          facade: 0xFF14265F,
          canopy: 0xFF2344A5,
          glow: 0xFF4178FF,
          carpet: 0xFF2344A5,
          facadeStyle: HomeLobbyFacadeStyle.concertStage,
        ),
        VrHomeRoomPurpose.meditation => const HomeRoomIdentity(
          'PAUSA Y BIENESTAR',
          0xFF2C213D,
          0xFFE8DCF2,
          0xFF4F1964,
          facade: 0xFF4F1964,
          canopy: 0xFF6E288C,
          glow: 0xFFB86BFF,
          carpet: 0xFF6E288C,
          facadeStyle: HomeLobbyFacadeStyle.meditationSanctuary,
        ),
        VrHomeRoomPurpose.cinema => const HomeRoomIdentity(
          'PANTALLA Y BUTACAS',
          0xFF3B1E28,
          0xFF562938,
          0xFF8B1D34,
          facade: 0xFF4A1525,
          canopy: 0xFFB81D3A,
          glow: 0xFFFFD166,
          carpet: 0xFF9F1239,
          facadeStyle: HomeLobbyFacadeStyle.cinemaMarquee,
        ),
        VrHomeRoomPurpose.portableWorld => const HomeRoomIdentity(
          'PORTAL DE MUNDO .VRLW',
          0xFF1F4240,
          0xFFD7EEEC,
          0xFF205E59,
          facade: 0xFF115E59,
          canopy: 0xFF0D9488,
          glow: 0xFF5EEAD4,
          carpet: 0xFF0F766E,
          facadeStyle: HomeLobbyFacadeStyle.makerArcade,
        ),
      };
}
