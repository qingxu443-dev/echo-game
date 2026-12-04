"""Prosody & pitch-contour planner modeled on hakihakii/bibibobo (MIT).

Copyright (c) 2026 hakihakii (Lumoswitch) — original bibibobo algorithm (MIT License).
Adapted for ECHO's standalone Python CLI & visual pitch-contour studio.

Supports:
- `-` / `－` as an explicit 1-cell time rest (`1 * step`), scaled by `speed`
- Spaces as a half-cell breath (`0.5 * step`)
- Per-syllable `start_ms` / `offset_ms` / `midi` / `vowel` / `glide` / `dur` overrides
"""

from __future__ import annotations

import json
from pathlib import Path
import re
from typing import Any

CATALOG_PATH = Path(__file__).resolve().parent / "voices.json"

SENTENCE_RE = re.compile(r"[^？?！!。.，,、；;…\n]+[？?！!。.，,、；;…]*")
ITEM_RE = re.compile(r"[-－]|[ \t]+|[A-Za-z_/.0-9]+|[\u4e00-\u9fff]")
SYLLABLE_RE = re.compile(r"[A-Za-z_/.0-9]+|[\u4e00-\u9fff]")
ASK_RE = re.compile(r"[？?]$")
SHOUT_RE = re.compile(r"[！!]")
SAD_RE = re.compile(r"(……|\.\.\.|…)$")


def load_voice_catalog(path: Path | None = None) -> dict[str, Any]:
    target = path or CATALOG_PATH
    return json.loads(target.read_text(encoding="utf-8"))


def save_voice_catalog(catalog: dict[str, Any], path: Path | None = None) -> None:
    target = path or CATALOG_PATH
    target.write_text(
        json.dumps(catalog, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )


def bibo_hash(token: str) -> int:
    """Exact deterministic character hash from bibibobo: same word, same note & vowel."""
    h = 7
    for ch in token:
        h = (h * 31 + ord(ch)) % 9973
    return h


def mtof(midi: float) -> float:
    return 440.0 * (2.0 ** ((midi - 69.0) / 12.0))


def split_syllables(segment: str) -> list[str]:
    return SYLLABLE_RE.findall(segment)


def build_score(
    text: str,
    voice_id: str = "guide",
    mood_id: str = "neutral",
    speed: float = 1.0,
    seed: int = 0,
    voice_overrides: dict[str, Any] | None = None,
    token_overrides: dict[str, dict[str, Any]] | None = None,
    catalog: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Build a deterministic bibibobo pitch-contour score from Chinese/ASCII text."""
    data = catalog if catalog is not None else load_voice_catalog()
    voices = data["voices"]
    moods = data["moods"]
    vowels = data["vowels"]
    if voice_id not in voices:
        raise ValueError(f"Unknown voice_id '{voice_id}'. Available: {', '.join(sorted(voices))}")
    if mood_id not in moods:
        raise ValueError(f"Unknown mood_id '{mood_id}'. Available: {', '.join(sorted(moods))}")

    voice = dict(voices[voice_id])
    if voice_overrides:
        voice.update(voice_overrides)
    mood = moods[mood_id]

    scale = [float(m) for m in voice.get("scale", [71, 74, 76, 79, 81])]
    if not scale:
        scale = [71.0, 74.0, 76.0, 79.0, 81.0]

    speed_val = max(0.4, min(2.5, float(speed)))
    midi_shift = float(mood.get("midi_shift", 0.0)) + float(voice.get("midi_shift", 0.0))
    step = max(0.035, float(voice.get("step", 0.14)) * float(mood.get("step_scale", 1.0)) / speed_val)
    gap = max(0.03, float(voice.get("gap", 0.22)) / speed_val)
    max_dur = max(0.035, float(voice.get("max_dur", 0.14)) / speed_val)
    tail_extra = 0.1 / speed_val
    hold = max(0.3, min(1.0, float(voice.get("hold", 0.8))))
    fall = float(voice.get("fall", 0.0)) + float(mood.get("fall_delta", 0.0))
    chirp = max(0.0, float(voice.get("chirp", 0.0)) + float(mood.get("chirp_delta", 0.0)))

    effective_voice = dict(voice)
    effective_voice["step"] = round(step, 4)
    effective_voice["gap"] = round(gap, 4)
    effective_voice["max_dur"] = round(max_dur, 4)
    effective_voice["chirp"] = round(chirp, 3)
    effective_voice["fall"] = round(fall, 3)

    sentences = []
    for seg in SENTENCE_RE.findall(text):
        items = ITEM_RE.findall(seg)
        if any(it not in ("-", "－") and not it.isspace() for it in items) or any(it in ("-", "－") for it in items):
            sentences.append((seg, items))

    tokens: list[dict[str, Any]] = []
    t = 0.02
    syllable_idx = 0
    overrides_map = token_overrides or {}
    max_end_ms = 200.0

    for clause_index, (seg, items) in enumerate(sentences):
        ask = bool(ASK_RE.search(seg))
        shout = bool(SHOUT_RE.search(seg))
        sad = bool(SAD_RE.search(seg))
        punct = seg[len(seg.rstrip("？?！!。.，,、；;…")) :]

        last_syl_pos = -1
        for pos, it in enumerate(items):
            if it not in ("-", "－") and not it.isspace():
                last_syl_pos = pos

        for pos, word in enumerate(items):
            if word in ("-", "－"):
                tokens.append({
                    "index": -1,
                    "char": "-",
                    "kind": "rest",
                    "clause": clause_index,
                    "start_ms": round(t * 1000.0, 2),
                    "duration_ms": round(step * 1000.0, 2),
                })
                t += step
                continue
            if word.isspace():
                t += step * min(2.0, 0.5 * len(word))
                continue

            last = pos == last_syl_pos
            h = bibo_hash(word) + (seed * 17 if seed else 0)
            midi = scale[h % len(scale)] + midi_shift + (3.0 if shout else 0.0) - (3.0 if sad else 0.0)
            dur = min(step * hold, max_dur) + (tail_extra if (last and (ask or shout or sad)) else 0.0)
            glide = 5.0 if (last and ask) else (-4.0 if (last and sad) else (fall if last else 0.0))
            vowel = h % len(vowels)
            start_ms = t * 1000.0

            ov = overrides_map.get(str(syllable_idx)) or overrides_map.get(syllable_idx)
            if isinstance(ov, dict):
                if "midi" in ov:
                    midi = max(36.0, min(96.0, float(ov["midi"])))
                if "vowel" in ov:
                    vowel = int(ov["vowel"]) % len(vowels)
                if "glide" in ov:
                    glide = max(-12.0, min(12.0, float(ov["glide"])))
                if "dur" in ov:
                    dur = max(0.04, min(0.6, float(ov["dur"])))
                if "start_ms" in ov:
                    start_ms = max(0.0, float(ov["start_ms"]))
                elif "offset_ms" in ov:
                    start_ms = max(0.0, start_ms + float(ov["offset_ms"]))

            dur_ms = round(dur * 1000.0, 2)
            start_ms_rounded = round(start_ms, 2)
            max_end_ms = max(max_end_ms, start_ms_rounded + dur_ms + 320.0)

            tokens.append({
                "index": syllable_idx,
                "char": word,
                "kind": "syllable",
                "clause": clause_index,
                "start_ms": start_ms_rounded,
                "duration_ms": dur_ms,
                "midi": round(midi, 2),
                "freq_hz": round(mtof(midi), 2),
                "glide": round(glide, 2),
                "vowel": vowel,
            })
            t += step
            syllable_idx += 1

        if punct:
            tokens.append({
                "index": -1,
                "char": punct,
                "kind": "pause",
                "clause": clause_index,
                "start_ms": round(t * 1000.0, 2),
                "duration_ms": round(gap * 1000.0, 2),
            })
        t += gap

    total_ms = max(max_end_ms, (t + 0.4) * 1000.0) if sentences else 200.0
    return {
        "version": 2,
        "text": text,
        "voice_id": voice_id,
        "mood_id": mood_id,
        "speed": round(speed_val, 3),
        "step_ms": round(step * 1000.0, 2),
        "seed": seed,
        "voice": effective_voice,
        "mood": mood,
        "vowels": vowels,
        "total_ms": round(total_ms, 1),
        "syllable_count": syllable_idx,
        "tokens": tokens,
    }
