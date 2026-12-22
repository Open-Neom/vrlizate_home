# vrlizate_home

![Arquitectura de vrlizate_home](doc/overview.png)

Shell espacial completo y tematizable para el **VRlizate SDK** (`v1.0.0`): pantalla de entrada 2D, catálogo con búsqueda/filtros, biblioteca de paquetes `.vrlz`, lobby espacial 3D con 8 salas de ecosistema, portales, museo retro y el **reproductor de referencia listo para ejecutar** en `example/` (sin dependencias privadas ni Firebase).

> Versión actual: **1.0.0**. Consulta [CHANGELOG.md](CHANGELOG.md).

---

## Vistas reales incluidas en `vrlizate_home`

| Tema Aurora (Inicio) | Tema Día (Inicio) | Catálogo 2D y Salas |
| :---: | :---: | :---: |
| ![Inicio Aurora](doc/previews/landing_aurora.png) | ![Inicio Día](doc/previews/landing_daylight.png) | ![Catálogo Aurora](doc/previews/catalog_aurora.png) |

---

## ¿Qué resuelve y cuándo usarlo?

- **Tu propia plataforma o showroom VR en minutos:** combina una pantalla de entrada limpia (`VrHomeLanding`), catálogo 2D (`VrHomeCatalog`), gestor de paquetes (`VrHomePackageLibrary`) y un lobby 3D navegable (`VirtualHomeView`).
- **Desacoplado del almacenamiento y red:** `vrlizate_home` presenta únicamente datos y callbacks inyectados por tu app anfitriona; no escanea discos, no descarga `.vrlz` ni ejecuta runtimes por su cuenta (esa capa pertenece a [`vrlizate_apps`](../vrlizate_apps/README.md)).
- **Tematizable de fábrica:** incluye temas `Aurora`, `Día` y `Medianoche` (`VrHomeThemeData`), **6 estilos visuales personalizables del Nexus** (`VrHomeVisualStyle`: *Original, Realista, Caricatura, Bloques, Infantil, Neón juvenil*) que respetan intactos los `.vrlz`/`.vrlw` de autores y avatares remotos, iluminación espacial (`VrHomeLighting`) y planos declarativos (`VrHomeMallBlueprint`, `VrHomeRoomBlueprint`).
- **Base blanca sin Firebase ni SINT:** el ejecutable [example/lib/main.dart](example/lib/main.dart) usa exclusivamente `MaterialApp` y `Navigator` estándar de Flutter.

```mermaid
flowchart LR
  Host["Aplicación anfitriona"] -->|"metadatos, estado y callbacks"| Home["vrlizate_home UI"]
  Home -->|"acción del usuario"| Host
  Host -->|"consulta e importa"| Apps["vrlizate_apps"]
  Apps -->|"paquetes validados"| Host
  Host -->|"bindings y servicios"| Lobby["Lobby espacial 3D"]
```

---

## Superficies públicas del paquete

| Librería | Qué incluye | ¿Requiere GPU? |
| --- | --- | :---: |
| `vrlizate_home.dart` | `VrHomeLanding`, `VrHomeCatalog`, `VrHomePackageLibrary`, `VrHomeThemeData`, `VrHomeMallBlueprint`, `VrHomeRoomBlueprint`, constantes i18n. | No |
| `vrlizate_home_catalog.dart` | Modelos de inventario y categorías del catálogo. | No |
| `vrlizate_home_spatial.dart` | `VirtualHomeView` (lobby 3D en mano derecha sobre `flutter_scene ^0.25.1` con 8 salas, 6 estilos `VrHomeVisualStyle`, GI ligera en modo Realista, sombras estáticas `shadowStatic`, biblioteca 3D, locomoción con colisión, puntero láser/mirada y `HomeShowcase`). | Sí (Flutter GPU) |

---

## Instalación

```yaml
dependencies:
  vrlizate_home: ^1.0.0
```

---

## Ejemplos de implementación

Además de los 3 patrones abajo, el reproductor de referencia completo está listo en [example/lib/main.dart](example/lib/main.dart).

### 1. Pantalla de entrada tematizable (`VrHomeLanding`)

```dart
import 'package:vrlizate_home/vrlizate_home.dart';

VrHomeLanding(
  theme: VrHomeThemeData.aurora,
  onThemeChanged: selectTheme,
  onExplore: openCatalog,
  onViewer: openSpatialHome,
  onController: openPhoneController,
);
```

### 2. Biblioteca de paquetes `.vrlz` conectada a tu host (`VrHomePackageLibrary`)

```dart
VrHomePackageLibrary(
  items: packageCards,
  location: sourceLabel,
  issues: notices,
  busy: operationInProgress,
  error: operationError,
  onLaunch: launchKnownPackage,
  onRefresh: refreshSource,
  onImport: showImportDialog,
  onInstallExamples: installExamplesExplicitly,
  onUseLocal: returnToLocalFolder,
  onCopyLocation: copySourceLabel,
);
```

### 3. Lanzar el reproductor de referencia del SDK (`example/`)

```sh
cd example
flutter pub get
FLUTTER_DART_DATA_ASSETS=false flutter run --profile -d macos
```

---

## Política de puntero telefónico en Home

`vrlizate_home` comparte `VrPhonePointerPolicy` de `vrlizate_joystick`: el rayo, retícula, raycast y propiedad de hover usan la misma compuerta (incluyendo la restauración tras capturas del asistente). Si la postura del teléfono no está calificada o es legacy, el hover regresa automáticamente a la mirada de cabeza (*head gaze*) conservando el botón `A` y la locomoción.

---

## Verificación

```sh
flutter pub get
FLUTTER_DART_DATA_ASSETS=false flutter test
flutter analyze
```

## Licencia

Apache License 2.0 — consulta [LICENSE](LICENSE).
