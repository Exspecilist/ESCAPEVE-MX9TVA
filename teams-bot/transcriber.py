#!/usr/bin/env python3
"""
Local audio transcriber for Vinxa Teams Bot.
Captures 16 kHz mono audio from BlackHole 2ch (or --device override),
runs RMS energy VAD to skip silence, and transcribes 2.5-second chunks
on Apple Silicon GPU via mlx-whisper, printing JSON lines to stdout.
"""

import argparse
import json
import os
import sys
import time

# Prevent expired local HuggingFace tokens (~/.cache/huggingface/token or HF_TOKEN)
# from causing 401 Unauthorized errors when downloading public Whisper models.
os.environ.pop("HF_TOKEN", None)
os.environ.pop("HUGGING_FACE_HUB_TOKEN", None)
os.environ["HF_HUB_DISABLE_IMPLICIT_TOKEN"] = "1"

import mlx_whisper
import numpy as np
import sounddevice as sd


SAMPLE_RATE = 16000
CHUNK_SECONDS = 2.5
RMS_THRESHOLD = 0.015  # Skip silence & faint WebRTC background hum
DEFAULT_MODEL = "mlx-community/whisper-base.en-mlx"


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
    parser.add_argument("--model", type=str, default=DEFAULT_MODEL, help="MLX Whisper HuggingFace repo or local path")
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

    sys.stderr.write(f"Loading mlx-whisper model '{args.model}' on Apple Silicon GPU...\n")
    # Warm up model & Metal shaders once before streaming starts.
    mlx_whisper.transcribe(
        np.zeros(SAMPLE_RATE, dtype=np.float32),
        path_or_hf_repo=args.model,
        language="en",
        condition_on_previous_text=False,
    )
    sys.stderr.write("Transcriber ready (MLX GPU).\n")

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

        result = mlx_whisper.transcribe(
            audio,
            path_or_hf_repo=args.model,
            language="en",
            condition_on_previous_text=False,
            no_speech_threshold=0.5,
            logprob_threshold=-0.8,
            compression_ratio_threshold=2.2,
        )

        # Filter out low-confidence / noisy / repetitive Whisper hallucinations.
        valid_parts = []
        for seg in result.get("segments") or []:
            if seg.get("no_speech_prob", 0.0) > 0.55:
                continue
            if seg.get("avg_logprob", 0.0) < -0.9:
                continue
            if seg.get("compression_ratio", 0.0) > 2.2:
                continue
            part = (seg.get("text") or "").strip()
            if part:
                valid_parts.append(part)

        text = " ".join(valid_parts).strip()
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
