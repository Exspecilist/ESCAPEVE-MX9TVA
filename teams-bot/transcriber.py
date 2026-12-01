#!/usr/bin/env python3
"""
Local audio transcriber for Vinxa Teams Bot.
Captures 16 kHz mono audio from BlackHole 2ch (or --device override),
runs RMS energy VAD to skip silence, and transcribes 4-second chunks
with faster-whisper (base.en), printing JSON lines to stdout.
"""

import argparse
import json
import os
import sys
import time

# Prevent expired local HuggingFace tokens (~/.cache/huggingface/token or HF_TOKEN)
# from causing 401 Unauthorized errors when downloading public faster-whisper models.
os.environ.pop("HF_TOKEN", None)
os.environ.pop("HUGGING_FACE_HUB_TOKEN", None)
os.environ["HF_HUB_DISABLE_IMPLICIT_TOKEN"] = "1"

import numpy as np
import sounddevice as sd
from faster_whisper import WhisperModel


SAMPLE_RATE = 16000
CHUNK_SECONDS = 4.0
RMS_THRESHOLD = 0.0015  # Skip only true silence


def resolve_input_device(preferred_name: str | None) -> int | None:
    devices = sd.query_devices()
    target = (preferred_name or "BlackHole").lower()
    for idx, dev in enumerate(devices):
        if dev["max_input_channels"] > 0 and target in dev["name"].lower():
            return idx
    return None


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--device", type=str, default=None, help="Input audio device name or substring (default: BlackHole)")
    parser.add_argument("--model", type=str, default="base.en", help="faster-whisper model size")
    args = parser.parse_args()

    device_idx = resolve_input_device(args.device)
    if device_idx is None:
        print(
            json.dumps({
                "type": "status",
                "botState": "error",
                "detail": "BlackHole audio device not found. Check Audio MIDI Setup."
            }),
            flush=True,
        )
        sys.stderr.write("BlackHole audio device not found; using default input.\n")
    else:
        dev_name = sd.query_devices(device_idx)["name"]
        sys.stderr.write(f"Capturing audio from device #{device_idx}: {dev_name}\n")

    sys.stderr.write(f"Loading faster-whisper model '{args.model}'...\n")
    model = WhisperModel(args.model, device="cpu", compute_type="int8")
    sys.stderr.write("Transcriber ready.\n")

    start_time = time.time()
    frames_per_chunk = int(SAMPLE_RATE * CHUNK_SECONDS)

    while True:
        recording = sd.rec(
            frames_per_chunk,
            samplerate=SAMPLE_RATE,
            channels=1,
            dtype="float32",
            device=device_idx,
        )
        sd.wait()

        audio = np.squeeze(recording)
        rms = float(np.sqrt(np.mean(np.square(audio))))
        if rms < RMS_THRESHOLD:
            continue

        segments, _ = model.transcribe(
            audio,
            language="en",
            vad_filter=True,
            beam_size=1,
        )

        text = " ".join(seg.text.strip() for seg in segments).strip()
        if not text:
            continue

        payload = {
            "type": "transcript",
            "timestamp": round(time.time() - start_time, 2),
            "speaker": "Teams Audio",
            "text": text,
        }
        print(json.dumps(payload), flush=True)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
