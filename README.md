# KidsApp

Juego de "tocar y que pasen cosas" para niños de 6 meses a 3 años (Flutter, iOS + Android).

## Correr

```bash
flutter run                              # "Juego libre" usa la skin meadow
flutter run --dart-define=SKIN=classic   # solo desarrollo: probar la skin classic
dart run tool/gen_tones.dart             # regenerar todos los sonidos en assets/sounds/
```

## Escenas

La app abre en un menú de 3 grupos (ver `docs/plan-etapa-2.md`): Sensorial, Habla y
sonidos, y Palabras, números y lógica. Cada grupo es una página con su propio paisaje y
hasta 6 íconos animados sin texto, repartidos en un camino en zigzag (posiciones fijas,
inclinación leve, separados para dedos imprecisos), para que el niño reconozca cada escena
sin leer. Las flechas de abajo (o deslizar) pasan de un grupo al siguiente; el camino sigue
de una página a otra. Las escenas que aún no existen se muestran como huevitos que tiemblan
al tocarlos. **Volver al menú:** botón con forma de casa
arriba a la izquierda. Solo responde a un toque limpio de un dedo que empieza sobre él
(ignora arrastres, palmas y varios dedos a la vez). Salir de la app la protege el sistema
operativo (ver abajo).

| Escena | Archivo | Toque | Arrastre | Palma / 3+ dedos |
|---|---|---|---|---|
| Juego libre | `lib/screens/free_play_screen.dart` | sprite + nota | estela + loop | — |
| Burbujas | `lib/scenes/bubbles/` | revienta la burbuja (pop + nota); en agua vacía nace una burbuja | revienta las que cruza | revienta las cercanas y sube un grupo nuevo |
| Slime | `lib/scenes/slime/` | squish | abre un surco en la masa (se acumula en un borde brillante) que se vuelve a cerrar solo, con "blop" | aparta una zona grande |
| Música continua | `lib/scenes/synth/` | voz que suena mientras dura el toque | X = tono (glissando hacia pentatónica), Y = brillo | drone grave |
| Instrumentos | `lib/scenes/instruments/` | nota al azar (pentatónica, sin repetir) en xilófono, tambor, guitarra, flauta o campana | dispara cada instrumento cruzado (cooldown 120 ms); sobre la guitarra rasguea | acorde |
| Ciudad | `lib/scenes/city/` | el aldeano se detiene, saluda y habla | corazones y estrellas pixel | saludo grupal |

La Ciudad es una calle isométrica en pixel art que cruza toda la pantalla (se dibuja a baja resolución y se escala
sin suavizado); los aldeanos son diseños originales (`lib/scenes/common/villagers.dart`).

Arquitectura: `lib/input/input_normalizer.dart` (métricas por puntero y clasificación
tap/drag/palma), `lib/scenes/scene_manager.dart` (menú + botón casa),
`lib/scenes/menu_icons.dart` (miniaturas), `lib/audio/audio_engine.dart` (SoLoud:
one-shots, loops, glissando, filtro por voz y variantes `<nombre>_0..2`).
Los sonidos sintéticos salen de `tool/gen_tones.dart` + `tool/scene_sounds.dart`. Las voces de
animales y pops grabados son samples CC0 (originales en `tool/sample_sources/`, créditos en
`assets/sounds/CREDITS.md`); `dart run tool/soften_samples.dart` los suaviza y empareja su
volumen percibido antes de copiarlos a `assets/sounds/`.

"Juego libre" usa la skin meadow; no hay selector de estilo en la app.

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
  actual no trae x86_64 para simulador; el `ios/Podfile` excluye x86_64 en simulador para
  que compile (solo Macs con Apple Silicon).
