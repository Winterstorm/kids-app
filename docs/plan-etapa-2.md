# Plan etapa 2 (MVP)

Estado al 2026-12-11. La etapa 1 (6 escenas sensoriales) está cerrada. Este plan es un punto
de partida para iterar: se prueba, se mira con niños y se ajusta. Nada aquí es definitivo.

## Objetivo

Pasar de "juegos de tocar y que pasen cosas" a una app con tres grupos de juegos, donde los
grupos 2 y 3 tengan un propósito (habla, lenguaje, números, lógica) sin dejar de ser juego.
La app **no reemplaza a un fonoaudiólogo ni promete terapia**: da un empujoncito en vez de
juegos sin sentido.

## Decisiones tomadas

| Tema | Decisión |
|---|---|
| Estructura | 3 grupos de hasta 6 escenas cada uno |
| Menú | Una página por grupo con el zigzag actual; flecha + deslizar + puntitos de página, animación suave |
| Micrófono | Sí. Todo se procesa en el teléfono, nada se graba ni se envía |
| Voz | Sintética de buena calidad para el prototipo; humana cuando sepamos qué escenas sobreviven |
| Idioma | Español neutro |
| Canciones | De dominio público, verificadas una por una; grabaciones propias |
| Proceso | Implementar las 12 escenas nuevas, probarlas y después sacar, modificar o agregar |

## Menú por grupos

- Cada grupo es un "mundo" con su paisaje y su cielo; el camino en zigzag continúa de una
  página a la siguiente, para que el cambio se sienta como avanzar y no como pasar de hoja.
- Flecha visible para el niño, deslizar con el dedo y puntitos que muestran la página.
- La animación se puede interrumpir y no acumula saltos (un niño va a tocar la flecha muchas
  veces seguidas).
- La música del menú sigue sonando al cambiar de página.

## Grupo 1: Sensorial (hecho)

Juego libre, Burbujas, Slime, Música continua, Instrumentos, Ciudad.

## Grupo 2: Habla y sonidos

Base: prácticas con respaldo para estimular el lenguaje entre 0 y 3 años.

- **Servir y devolver** (Harvard Center on the Developing Child): turnos de ida y vuelta.
- **Estimulación focalizada:** escuchar muchas veces un sonido o palabra en un contexto con sentido.
- **Esperar y dejar espacio** (programa Hanen): pausa con expectativa para que el niño complete.
- **Orden de aparición de los sonidos:** vocales → p, b, m → t, d, n → k, g. Sílabas repetidas
  ("ma-ma") antes de las primeras palabras.
- El soplo y los ejercicios de la boca sin hablar tienen evidencia débil para el habla
  (ASHA): solo como juego extra, no como base.

| # | Escena | Qué trabaja | Edad | Mecánica | Micrófono |
|---|---|---|---|---|---|
| 1 | Canción con pausa | Turnos, completar | 12 m+ | Canción tradicional que se detiene antes de la última palabra; el personaje espera mirando al niño. Cualquier sonido (o toque) la hace seguir | Sí (toque como alternativa) |
| 2 | Mi turno, tu turno | Imitación, turnos | 12 m+ | Un animal dice su sonido y espera; cualquier sonido del niño lo hace celebrar. No evalúa si está bien dicho | Sí |
| 3 | El mundo de un sonido | Estimulación focalizada | 12 m+ | Todo en la escena comparte un sonido (pato, pelota, pan); al tocar, se nombra con énfasis. Rota según el orden de aparición | No |
| 4 | Sílabas que juegan | Balbuceo, sílabas | 6 m+ | Personajes que dicen "ma-ma", "pa-pa", "ba-ba"; si el niño vocaliza, le responden | Sí |
| 5 | ¿Quién dice muu? | Discriminación auditiva | 18 m+ | Suena un sonido; el niño toca el animal que lo hace. Sin error: el otro animal se presenta | No |
| 6 | La voz mueve cosas | Juego vocal | 12 m+ | Un "aaa" largo hace subir un globo; agudo o grave cambia su color. El soplo cabe aquí como extra | Sí |

## Grupo 3: Lenguaje, números y lógica

Base:

- **Vocabulario:** se aprende cuando el objeto ya tiene la atención del niño y se nombra en
  ese momento (animar primero, nombrar después). Elegir palabras con el inventario
  MacArthur-Bates en español (palabras que dicen los niños según la edad). La pantalla que
  responde a lo que el niño hace enseña mejor que el video pasivo.
- **Números:** hasta los 3 años son 1, 2 y 3. Primero "uno" contra "muchos", luego "dos",
  luego "tres". Contar = tocar cada cosa una vez y entender que el último número es el total.
- **Lógica**, en orden aproximado: permanencia del objeto (6–18 m) → juntar iguales (18 m+)
  → ordenar por tamaño (18–24 m) → clasificar por un rasgo (2–3 años) → palabras de
  posición (2–3 años).

| # | Escena | Qué trabaja | Edad | Mecánica |
|---|---|---|---|---|
| 1 | ¿Qué es esto? | Vocabulario (escuchar) | 12 m+ | 2–3 objetos de un tema; al tocar uno hace lo suyo y se nombra. Los temas rotan |
| 2 | ¿Dónde está…? | Vocabulario (comprender) | 18 m+ | "¿Dónde está el perro?" entre 2 opciones; si toca el otro, se presenta y se repite la pregunta |
| 3 | Escondidas | Permanencia del objeto, posición | 6 m+ / 24 m+ | Un animal se esconde detrás, debajo o dentro de algo y asoma; al tocar aparece: "¡estaba debajo de la mesa!" |
| 4 | Uno, dos, tres | Contar, total | 18 m+ | 1 a 3 patitos; cada toque enciende y cuenta uno; al final "¡tres patitos!" |
| 5 | Cada uno con su pareja | Correspondencia uno a uno | 18 m+ | Cada pájaro a su nido, cada animal a su sombrero; celebran todos juntos |
| 6 | A ordenar | Clasificar, ordenar por tamaño | 24 m+ | Frutas a canastos por color, u osos grande/mediano/chico a su cama |

## Reglas de diseño (grupos 2 y 3)

1. **No existe el error.** Lo que no va vuelve con suavidad y se nombra; nunca hay sonido de
   error ni "inténtalo otra vez".
2. **Máximo 2–3 opciones en pantalla.**
3. **Arrastrar con ayuda:** destinos que atraen desde lejos; tocar objeto y luego destino
   también funciona.
4. **Nombrar dos veces y con énfasis:** "¡Pelota! Una pelota."
5. **Pausas pensadas para el adulto:** el juego deja espacio para que el adulto hable y
   celebre (la Academia Estadounidense de Pediatría recomienda pantalla acompañada antes de
   los 2 años).
6. **El micrófono no evalúa la pronunciación:** solo detecta si hay voz, cuánto dura y si es
   aguda o grave. Cualquier sonido del niño cuenta.
7. Se mantiene la guía visual (`docs/visual-guide.md`).

## Producción y riesgos

- **Voz sintética:** muchas frases (nombres, preguntas, celebraciones, números). Elegir una
  voz en español neutro y generar los audios con una herramienta reproducible en `tool/`.
- **Dibujos:** unos 30–40 objetos para empezar (grupo 3 y "El mundo de un sonido"),
  compartidos entre escenas. Es el cuello de botella probable.
- **Micrófono:** el ruido de fondo (tele, hermanos) puede activar escenas solas. Probar en
  una casa real. Permiso del sistema y política de privacidad para la categoría infantil.
- **Canciones:** verificar cada una; usar letra y melodía tradicionales, nunca grabaciones
  existentes.

## Orden de trabajo sugerido

1. Menú por grupos (lo necesitan todas las escenas nuevas), con escenas de relleno.
2. Infraestructura común: reproducción de frases de voz y detección de voz por micrófono.
3. Escenas, alternando grupos para ver avance en ambos; primero las que no usan micrófono.
4. Probar con niños, ajustar y decidir qué escenas sobreviven.

## Preguntas abiertas

- ¿Cómo producimos los 30–40 dibujos de objetos sin romper la guía visual?
- Voz definitiva: Kokoro (Dora) es solo provisoria. Las voces finales serán grabadas por
  una persona (más adelante); falta preparar una guía de grabación con la lista de frases
  de `tool/voice_lines.dart` y un modo de importar las grabaciones.
- ¿Filtrar escenas por edad o dejar que el adulto elija?
- Revisión por un fonoaudiólogo cuando haya prototipo.

## Pendientes de prototipo

- **Animales más reconocibles:** en "¿Quién dice muu?" los aldeanos humanizados de la
  Ciudad no se reconocen tan claro como un animal real. Para escenas de vocabulario y
  sonidos hace falta un estilo de animal más fiel (sigue la guía visual, pero sin ropa ni
  cuerpo humano).

## Ideas para revisar al final

- **"¿Quién es mamá?" / "¿Quién es papá?":** el adulto configura las caras de la familia a
  partir de fotos y la app le pregunta al niño "¿quién es papá?", con la misma mecánica de
  "¿Quién dice muu?". Implica: fotos guardadas solo en el teléfono (nunca subidas),
  acceso detrás de un control parental, y revisar los requisitos de privacidad de la
  categoría infantil. Se podría sumar que el adulto grabe su propia voz ("¡soy mamá!").

