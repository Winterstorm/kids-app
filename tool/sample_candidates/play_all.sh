#!/bin/bash
# Plays every .wav candidate in this folder, in name order, with a short pause.
cd "$(dirname "$0")" || exit 1
for f in *.wav; do
  [ -f "$f" ] || continue
  echo "$f"
  afplay "$f"
  sleep 0.6
done
