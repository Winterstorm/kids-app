# Guía visual

Dirección B: cada escena es su propio mundo, pero todas comparten las mismas reglas de
color, línea, textura, caras y movimiento. Las reglas viven en código en
`lib/design/tokens.dart`; esta guía explica el porqué.

## Referencias (inspiración, no copia)

| Referencia | Rol | Qué tomamos |
|---|---|---|
| Headspace | Base | Formas geométricas planas, paleta cálida con buen contraste, calma, movimiento lento |
| Sago Mini | Base | Personajes redondos, caras en todo, rebote al tocar (squash & stretch) |
| Yoshi's Island (SNES) | Acabado | Contornos a mano que tiemblan levemente, tinta cálida, textura de papel/crayón, pasteles tizosos |
| Hora de Aventura | Personajes | Extremidades tipo fideo, colores planos y audaces, un toque de rareza amable |

No usamos personajes, escenarios ni arte de esas obras: solo sus principios.

## Reglas

1. **Paleta cálida con acentos vivos.** Fondo crema/durazno (`paper`), figuras en acentos
   saturados pero suaves (`Palette.accents`). Figura y fondo siempre se distinguen: nada
   de pastel sobre pastel.
2. **Una sola tinta.** Todos los contornos usan `Palette.ink` (ciruela-café, nunca negro)
   o el acento de la figura oscurecido (`Palette.inkFor`). Grosor `Line.width`.
3. **Línea a mano.** Los contornos tiemblan un poco (`Line.wobble`), como crayón. Las
   formas se precalculan una vez por variante; no se recalculan por frame.
4. **Color plano.** Sin degradados realistas ni brillos de vidrio. Volumen con 2–3 tonos
   planos + un brillo blanco plano arriba a la izquierda (luz siempre desde arriba-izquierda).
   Sombra: forma plana desplazada hacia abajo (`FlatShadow`), no difuminada.
5. **Caras.** Ojos de punto, rubor y sonrisa pequeña (`paintFace`). Los objetos
   protagonistas pueden tener cara; no todos (≈40 %) para que siga siendo especial.
6. **Movimiento con dos ritmos.** En reposo todo respira lento y suave (`Motion.idle`);
   al tocar, responde rápido y con rebote (`Motion.poke`, squash & stretch).
7. **Textura de papel.** Un grano muy sutil y estático sobre la escena (`PaperGrain`), que
   unifica mundos distintos.
8. **Calma.** Pocos elementos simultáneos, sin destellos ni parpadeos rápidos.

## Estado

| Escena | Estado |
|---|---|
| Menú y botón casa | Aplicada (fondo papel, íconos con caras, sombra plana, tinta) |
| Burbujas | Aplicada |
| Slime | Aplicada (sombreado toon de 3 tonos, contorno de tinta, cara que reacciona) |
| Música continua | Aplicada (voces como personajes planos con cara, estelas con borde de tinta) |
| Instrumentos | Aplicada (paleta y caras en tambor, guitarra y campana); línea limpia, sin temblor |
| Ciudad | Paleta y tinta aplicadas; se mantiene en pixel art (guiño a Yoshi's Island) |
| Juego libre | Sin cambios a pedido: su estilo a mano ya es el más cercano a la guía |

Pendiente: línea temblorosa en formas complejas (instrumentos, aldeanos) requiere redibujarlas
como trazos cacheados; se evaluará aparte.
