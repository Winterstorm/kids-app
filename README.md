# KidsApp

Juego de "tocar y que pasen cosas" para niños de 6 meses a 3 años (Flutter, iOS + Android).

## Correr

```bash
flutter run                              # skin por defecto de "Juego libre": meadow
flutter run --dart-define=SKIN=classic   # partir con otra skin
dart run tool/gen_tones.dart             # regenerar todos los sonidos en assets/sounds/
```

## Escenas

La app abre en un menú con 6 escenas; cada botón muestra una miniatura animada de su
escena para que el niño la reconozca sin leer. **Volver al menú:** botón con forma de casa
arriba a la izquierda. Solo responde a un toque limpio de un dedo que empieza sobre él
(ignora arrastres, palmas y varios dedos a la vez). Salir de la app la protege el sistema
operativo (ver abajo).

| Escena | Archivo | Toque | Arrastre | Palma / 3+ dedos |
|---|---|---|---|---|
| Juego libre | `lib/screens/free_play_screen.dart` | sprite + nota | estela + loop | — |
| Burbujas | `lib/scenes/bubbles/` | revienta la burbuja (pop + nota); en agua vacía nace una burbuja | revienta las que cruza | revienta las cercanas y sube un grupo nuevo |
| Malla | `lib/scenes/mesh/` | abolladura + boing | estira la malla; al soltar oscila | onda expansiva + golpe grave |
| Música continua | `lib/scenes/synth/` | voz que suena mientras dura el toque | X = tono (glissando hacia pentatónica), Y = brillo | drone grave |
| Instrumentos | `lib/scenes/instruments/` | nota al azar (pentatónica, sin repetir) en xilófono, tambor, guitarra, flauta o campana | dispara cada instrumento cruzado (cooldown 120 ms); sobre la guitarra rasguea | acorde |
| Ciudad | `lib/scenes/city/` | el aldeano se detiene, saluda y habla | corazones y estrellas pixel | saludo grupal |

La Ciudad es una plaza isométrica en pixel art (se dibuja a baja resolución y se escala
sin suavizado); los aldeanos son diseños originales (`lib/scenes/common/villagers.dart`).

Arquitectura: `lib/input/input_normalizer.dart` (métricas por puntero y clasificación
tap/drag/palma), `lib/scenes/scene_manager.dart` (menú + botón casa),
`lib/scenes/menu_icons.dart` (miniaturas), `lib/audio/audio_engine.dart` (SoLoud:
one-shots, loops, glissando, filtro por voz y variantes `<nombre>_0..2`).
Los sonidos sintéticos salen de `tool/gen_tones.dart` + `tool/scene_sounds.dart`; las voces de
animales y pops grabados son samples de licencia libre (ver `assets/sounds/CREDITS.md`).

La skin de "Juego libre" se cambia con el chip "Estilo" en su botón del menú.

## Skins

Las skins aplican a "Juego libre". Cada skin vive en `lib/skins/<nombre>/` y extiende `AppSkin` (`lib/skins/app_skin.dart`):
fondo (`buildBackground`) + sprites que aparecen al tocar (`buildSprite`). Input, sonido y
animación son comunes. Para agregar una: crear la clase y registrarla en `AppSkins.all`.

- `meadow`: pradera pastel estilo ilustración pintada a mano (bordes irregulares y trazos de pincel vía `lib/skins/hand_drawn.dart`).
- `classic`: figuras geométricas pastel con carita.

## Bloquear el dispositivo para el niño

- **iOS:** Ajustes → Accesibilidad → Acceso guiado → activar. En la app, triple clic al botón lateral.
- **Android:** Ajustes → Seguridad → Fijar aplicaciones → activar. En Recientes, ícono de la app → Fijar.

## Pendiente conocido

- Simulador iOS: `flutter_soloud` declara `VALID_ARCHS = arm64 x86_64` y el engine de Flutter
  actual no trae x86_64 para simulador, así que `flutter build ios --simulator` falla. En
  dispositivo compila bien.
