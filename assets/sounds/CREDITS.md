# Sample credits

The files below are the trimmed originals kept in `tool/sample_sources/`. The bundled
versions in `assets/sounds/` are further processed by `tool/soften_samples.dart`
(high-pass, low-pass to soften harsh highs, loudness matched to -20 dBFS). At runtime the
city scene also raises their pitch slightly. `voice_bird_2` was dropped (saturated source).

All files: 16-bit PCM WAV, mono, 44100 Hz. Processing common to every file:
downmix to mono + resample with macOS `afconvert`, DC offset removal, cut to a
single call (leading/trailing silence trimmed by an RMS threshold), 10 ms linear
fade-in, 30 ms linear fade-out (150 ms when the clip was capped at its maximum
length), peak-normalized to 0.5 (about -6 dBFS). No EQ, denoise or pitch change.

"Src window" is the segment of the source file kept (seconds).

All sources below are **CC0 1.0 (public-domain dedication)**. Attribution is not
required, but it is listed here for traceability.

- BigSoundBank license page: https://bigsoundbank.com/licenses.html (checked
  2026-11-23: "Creative Commons CC0 1.0 Universal" for every file whose page says
  "Free and royalty-free"; each page below shows "License CC0 (public domain):
  Free and royalty-free").
- Freesound files were downloaded from the public preview URL (128 kbps MP3,
  no login), so they are lossy-sourced. Each sound page shows the CC0 1.0 license.

| File | Duration | Source page | Author | License | Src window / notes |
|---|---|---|---|---|---|
| voice_dog_0.wav | 0.60 s | https://bigsoundbank.com/small-dog-barking-s0612.html (#0612 "Small dog barking", Mudi breed) | Joseph SARDIN | CC0 1.0 (BigSoundBank) | 3.29-3.89; one bark |
| voice_dog_1.wav | 0.65 s | https://freesound.org/people/aunrea/sounds/495658/ ("Dog Bark") | aunrea | CC0 1.0 | 1.45-2.10 of preview; one bark |
| voice_dog_2.wav | 0.35 s | https://bigsoundbank.com/barking-dog-2-s2954.html (#2954 "Barking Dog #2", sled dog) | Joseph SARDIN | CC0 1.0 (BigSoundBank) | 11.76-12.11; one bark, tail kept down to -50 dB |
| voice_cat_0.wav | 0.44 s | https://bigsoundbank.com/little-meow-of-a-cat-1-s0494.html (#0494) | Joseph SARDIN | CC0 1.0 (BigSoundBank) | 0.02-0.46; one meow |
| voice_cat_1.wav | 0.56 s | https://bigsoundbank.com/little-meow-of-a-cat-11-s1481.html (#1481, cat "Emi") | Joseph SARDIN | CC0 1.0 (BigSoundBank) | 0.07-0.63; one meow |
| voice_cat_2.wav | 0.69 s | https://bigsoundbank.com/small-mewing-of-a-cat-s0098.html (#0098, cat "Elix") | Joseph SARDIN | CC0 1.0 (BigSoundBank) | 1.08-1.77; 2nd of 4 meows |
| voice_duck_0.wav | 0.85 s | https://bigsoundbank.com/ducks-s0276.html (#0276 "Ducks") | DenisChardonnet (site by Joseph SARDIN) | CC0 1.0 (BigSoundBank) | 0.33-1.18; two-quack series, stereo source |
| voice_duck_1.wav | 0.57 s | https://freesound.org/people/D4XX/sounds/607226/ ("Ducks") | D4XX | CC0 1.0 | 0.00-0.57 of preview; two quacks |
| voice_duck_2.wav | 0.77 s | https://freesound.org/people/noetzli/sounds/579416/ ("Ente, Duck") | noetzli | CC0 1.0 | 0.43-1.20 of preview; two quacks |
| voice_bird_0.wav | 1.27 s | https://bigsoundbank.com/robin-4-s1670.html (#1670 "Robin #4") | Joseph SARDIN | CC0 1.0 (BigSoundBank) | 0.20-1.46; one song phrase |
| voice_bird_1.wav | 0.85 s | https://bigsoundbank.com/eurasian-blackcap-1-s3466.html (#3466 "Eurasian blackcap #1") | Le tiroir du fond | CC0 1.0 (BigSoundBank) | 0.40-1.25; one phrase |
| voice_bird_2.wav | 1.22 s | https://bigsoundbank.com/common-blackbird-2-s3474.html (#3474 "Common Blackbird #2") | Le tiroir du fond | CC0 1.0 (BigSoundBank) | 0.72-1.94; one phrase |
| voice_cow_0.wav | 1.80 s | https://bigsoundbank.com/cow-moos-4-s2384.html (#2384 "Cow moos #4") | Joseph SARDIN | CC0 1.0 (BigSoundBank) | 0.50-2.30; capped at 1.8 s, 150 ms fade-out |
| voice_cow_1.wav | 1.80 s | https://freesound.org/people/felix.blume/sounds/163727/ ("Cow mooing in south of France (Limousin)") | felix.blume (Felix Blume) | CC0 1.0 | 0.19-1.99 of preview; capped at 1.8 s, 150 ms fade-out |
| voice_cow_2.wav | 1.30 s | https://freesound.org/people/calebmills99/sounds/867553/ ("COW_MOO") | calebmills99 | CC0 1.0 | 0.85-2.15 of preview; skipped the start, which has background bird whistles |
| pop_0.wav | 0.07 s | https://bigsoundbank.com/bubbles-burst-s1074.html (#1074 "Bubbles Burst", mouth-made) | Joseph SARDIN | CC0 1.0 (BigSoundBank) | 10.77-10.84; one pop |
| pop_1.wav | 0.08 s | https://freesound.org/people/sebtv/sounds/431592/ ("pop.aiff") | sebtv | CC0 1.0 | 0.00-0.09 of preview |
| pop_2.wav | 0.07 s | https://freesound.org/people/bojan_t95/sounds/507006/ ("Soap bubbles pop", mouth-made) | bojan_t95 | CC0 1.0 | 0.13-0.21 of preview; first pop |
