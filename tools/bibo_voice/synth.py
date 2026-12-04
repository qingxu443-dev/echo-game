"""PolyBLEP sawtooth + dual SVF bandpass synthesizer modeled on hakihakii/bibibobo (MIT).

Copyright (c) 2026 hakihakii (Lumoswitch) — original bibibobo DSP pipeline (MIT License).
Zero-dependency Python standard library implementation producing 44.1 kHz 16-bit mono WAV.
"""

from __future__ import annotations

from array import array
import io
import math
from pathlib import Path
from typing import Any
import wave

SAMPLE_RATE = 44100
TAU = math.pi * 2.0


def _render_voice_into(
    out: list[float],
    sample_rate: int,
    t_sec: float,
    midi: float,
    dur_sec: float,
    vowel_pair: tuple[float, float],
    formant: float,
    chirp: float,
    glide: float,
    gain: float,
    q1: float,
    q2: float,
    vib_depth: float,
    vib_hz: float,
) -> None:
    start = int(t_sec * sample_rate)
    n = int(dur_sec * sample_rate)
    end = min(len(out), start + n)
    if end <= start or n <= 0:
        return

    inv_sr = 1.0 / sample_rate
    inv_dur = 1.0 / dur_sec
    fc1 = min(vowel_pair[0] * formant, sample_rate / 6.0)
    fc2 = min(vowel_pair[1] * formant, sample_rate / 6.0)
    f1_coef = 2.0 * math.sin(math.pi * fc1 * inv_sr)
    f2_coef = 2.0 * math.sin(math.pi * fc2 * inv_sr)
    inv_q1 = 1.0 / max(0.5, q1)
    inv_q2 = 1.0 / max(0.5, q2)
    vib_omega = TAU * vib_hz

    ph = 0.0
    lp1 = 0.0
    bp1 = 0.0
    lp2 = 0.0
    bp2 = 0.0

    for i in range(end - start):
        x = i * inv_sr
        m_now = midi + glide * (x * inv_dur) + chirp * math.exp(-x * 30.0)
        pitch = 440.0 * (2.0 ** ((m_now - 69.0) / 12.0)) * (1.0 + vib_depth * math.sin(vib_omega * x))

        dt = pitch * inv_sr
        ph += dt
        if ph >= 1.0:
            ph -= 1.0
        s = 2.0 * ph - 1.0
        if ph < dt:
            u = ph / dt
            s -= u + u - u * u - 1.0
        elif ph > 1.0 - dt:
            u = (ph - 1.0) / dt
            s -= u * u + u + u + 1.0

        hp1 = s - lp1 - bp1 * inv_q1
        bp1 += f1_coef * hp1
        lp1 += f1_coef * bp1

        hp2 = s - lp2 - bp2 * inv_q2
        bp2 += f2_coef * hp2
        lp2 += f2_coef * bp2

        a_env = x * 200.0
        if a_env > 1.0:
            a_env = 1.0
        r_env = (dur_sec - x) * 40.0
        if r_env > 1.0:
            r_env = 1.0
        elif r_env < 0.0:
            r_env = 0.0

        out[start + i] += (bp1 + 0.7 * bp2) * (a_env * r_env) * gain


def render_score(score: dict[str, Any], sample_rate: int = SAMPLE_RATE) -> bytes:
    """Render a bibibobo pitch-contour score to 16-bit mono PCM bytes."""
    total_s = max(0.15, float(score.get("total_ms", 200.0)) / 1000.0)
    out = [0.0] * int(math.ceil(total_s * sample_rate))

    voice = score["voice"]
    vowels = score.get("vowels") or [
        {"f1": 800, "f2": 1200},
        {"f1": 400, "f2": 2200},
        {"f1": 350, "f2": 800},
        {"f1": 600, "f2": 1700},
        {"f1": 300, "f2": 2600},
    ]
    formant = float(voice.get("formant", 1.15))
    chirp = float(voice.get("chirp", 0.0))
    gain = float(voice.get("gain", 0.16))
    q1 = float(voice.get("q1", 4.0))
    q2 = float(voice.get("q2", 5.0))
    vib_depth = float(voice.get("vibrato_depth", 0.012))
    vib_hz = float(voice.get("vibrato_hz", 6.0))
    drive = max(0.5, float(voice.get("drive", 2.4)))

    for tok in score.get("tokens", []):
        if tok.get("kind") != "syllable":
            continue
        v_obj = vowels[int(tok.get("vowel", 0)) % len(vowels)]
        pair = (float(v_obj["f1"]), float(v_obj["f2"]))
        _render_voice_into(
            out=out,
            sample_rate=sample_rate,
            t_sec=float(tok["start_ms"]) / 1000.0,
            midi=float(tok["midi"]),
            dur_sec=float(tok["duration_ms"]) / 1000.0,
            vowel_pair=pair,
            formant=formant,
            chirp=chirp,
            glide=float(tok.get("glide", 0.0)),
            gain=gain,
            q1=q1,
            q2=q2,
            vib_depth=vib_depth,
            vib_hz=vib_hz,
        )

    pcm = array(
        "h",
        (max(-32767, min(32767, int(round(math.tanh(x * drive) * 32767.0)))) for x in out),
    )
    return pcm.tobytes()


def render_syllable_clip(
    voice: dict[str, Any],
    vowel_index: int = 0,
    midi: float | None = None,
    dur_sec: float | None = None,
    vowels: list[dict[str, Any]] | None = None,
    sample_rate: int = SAMPLE_RATE,
) -> bytes:
    """Render one crisp syllable clip for real-time engine playback voice banks."""
    scale = voice.get("scale") or [71, 74, 76, 79, 81]
    chosen_midi = float(midi) if midi is not None else float(scale[len(scale) // 2])
    chosen_dur = float(dur_sec) if dur_sec is not None else min(
        float(voice.get("step", 0.14)) * float(voice.get("hold", 0.8)),
        float(voice.get("max_dur", 0.14)),
    )
    score = {
        "voice": voice,
        "vowels": vowels,
        "total_ms": (chosen_dur + 0.06) * 1000.0,
        "tokens": [{
            "index": 0,
            "kind": "syllable",
            "start_ms": 8.0,
            "duration_ms": chosen_dur * 1000.0,
            "midi": chosen_midi,
            "glide": 0.0,
            "vowel": vowel_index,
        }],
    }
    return render_score(score, sample_rate=sample_rate)


def pcm_to_wav_bytes(pcm_bytes: bytes, sample_rate: int = SAMPLE_RATE) -> bytes:
    mem = io.BytesIO()
    with wave.open(mem, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sample_rate)
        wf.writeframes(pcm_bytes)
    return mem.getvalue()


def save_wav(path: Path, pcm_bytes: bytes, sample_rate: int = SAMPLE_RATE) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sample_rate)
        wf.writeframes(pcm_bytes)
    return path
