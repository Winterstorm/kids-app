// Every spoken line in the app, by id. tool/gen_voice.dart turns each one into
// assets/speech/<id>.wav. Add lines here as scenes need them.

/// Text-to-speech engine: 'kokoro' (free, local, Apache 2.0, commercial use allowed) or
/// 'elevenlabs' (warmer; the free plan is non-commercial). Kokoro is the current pick;
/// Google Cloud and ElevenLabs free tiers are still to be explored.
const engine = 'kokoro';

/// Kokoro voice and speed, chosen by ear (2026-12-11): Dora at normal speed.
const kokoroVoice = 'ef_dora';
const kokoroSpeed = 1.0;

/// ElevenLabs voice used when [engine] is 'elevenlabs'; chosen with
/// `gen_voice.dart audition`.
const elevenVoiceId = '';
const elevenModelId = 'eleven_multilingual_v2';
const elevenSettings = {
  'stability': 0.55,
  'similarity_boost': 0.75,
  'style': 0.25,
  'use_speaker_boost': true,
  'speed': 1.0,
};

/// Sentence used to compare candidate voices.
const auditionText =
    '¡Hola! ¡Mira, una pelota! Una pelota roja. ¿Dónde está el pato? ¡Aquí está!';

/// First objects, shared by "¿Qué es esto?" and "El mundo de un sonido" (sound P).
const _objects = ['pelota', 'pato', 'pan', 'pera', 'pez'];

/// Article per object, for the second, calmer naming ("Una pelota.").
const _articles = {
  'pelota': 'Una',
  'pato': 'Un',
  'pan': 'Un',
  'pera': 'Una',
  'pez': 'Un',
};

/// Definite article per object ("¿Dónde está la pelota?").
const _definite = {
  'pelota': 'la',
  'pato': 'el',
  'pan': 'el',
  'pera': 'la',
  'pez': 'el',
};

/// "¿Quién dice muu?": each animal's name (with article) and its sound in Spanish.
const _animals = {
  'dog': ('el perro', 'guau'),
  'cat': ('el gato', 'miau'),
  'duck': ('el pato', 'cuac'),
  'bird': ('el pajarito', 'pío'),
  'cow': ('la vaca', 'muu'),
};

const _numbers = ['uno', 'dos', 'tres', 'cuatro', 'cinco'];

String _cap(String s) => '${s[0].toUpperCase()}${s.substring(1)}';

final Map<String, String> voiceLines = {
  for (final o in _objects) ...{
    // Excited first naming, then a calm repetition (plan rule: name it twice).
    'word_$o': '¡${o[0].toUpperCase()}${o.substring(1)}!',
    'phrase_$o': '${_articles[o]} $o.',
  },
  // "El mundo de un sonido": the first syllable alone, then the word said softly.
  for (final o in _objects) 'soft_$o': '$o.',
  'syl_pa': '¡pa!',
  'syl_pe': '¡pe!',
  for (final MapEntry(key: kind, value: (name, sound)) in _animals.entries) ...{
    'ask_$kind': '¿Quién dice $sound?',
    'found_$kind': '¡${_cap(name)}! ${_cap(name)} dice $sound.',
    'this_$kind': 'Es $name.',
  },
  // "Escondidas".
  'hide_go': '¡A esconderse!',
  'hide_where': '¿Dónde está el pato?',
  'found_bush': '¡Aquí está! Estaba detrás del arbusto.',
  'found_box': '¡Aquí está! Estaba dentro de la caja.',
  'found_bucket': '¡Aquí está! Estaba debajo del balde.',
  // "Uno, dos, tres": each number as it is counted, then the total.
  for (final (i, n) in _numbers.indexed) ...{
    'num_${i + 1}': '¡${_cap(n)}!',
    'total_${i + 1}': i == 0 ? '¡Un patito!' : '¡${_cap(n)} patitos!',
  },
  // "¿Dónde está…?": the question, the answer, and an object introducing itself.
  for (final o in _objects) ...{
    'where_$o': '¿Dónde está ${_definite[o]} $o?',
    'here_$o': '¡Aquí está ${_definite[o]} $o!',
    'is_$o': 'Es ${_definite[o]} $o.',
  },
  'look': '¡Mira!',
  'again': '¡Otra vez!',
};
