"""Renders text with the Kokoro TTS model (used by tool/gen_voice.dart).

Reads a JSON job file: {"voice": str, "speed": float, "lines": [{"text": str, "out": str}]}
and writes each line as a 16-bit mono WAV, trimmed of leading/trailing silence and peak
normalized so every line has the same loudness.
"""

import json
import sys

import numpy as np
import soundfile as sf
from kokoro_onnx import Kokoro

PEAK = 0.8
SILENCE = 0.01
PAD_SECONDS = 0.04


def trim(samples, sr):
    loud = np.nonzero(np.abs(samples) > SILENCE * np.max(np.abs(samples)))[0]
    if loud.size == 0:
        return samples
    pad = int(PAD_SECONDS * sr)
    return samples[max(0, loud[0] - pad) : loud[-1] + pad]


def main(models_dir, job_path):
    with open(job_path, encoding="utf-8") as f:
        job = json.load(f)
    kokoro = Kokoro(f"{models_dir}/kokoro-v1.0.onnx", f"{models_dir}/voices-v1.0.bin")
    for line in job["lines"]:
        samples, sr = kokoro.create(
            line["text"], voice=job["voice"], speed=job["speed"], lang="es"
        )
        samples = trim(samples, sr)
        samples = samples / max(1e-9, np.max(np.abs(samples))) * PEAK
        sf.write(line["out"], samples, sr, subtype="PCM_16")
        print(line["out"], flush=True)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
