---
name: echo-bibo-voice
description: Generate deterministic 44.1kHz Celeste/bibibobo-style character speech WAVs, pitch-contour score JSONs, voice banks, or manage character voice profiles in ECHO using tools/bibo_voice/cli.py (zero-dependency Python stdlib). Use whenever a collaborator asks for tutorial voiceover, character talking blips, batch dialogue audio, or creating/tuning a character voice.
---

# ECHO Bibo Voice — Agent Skill

Zero-dependency Python 3 stdlib voice synthesizer at `tools/bibo_voice/` (PolyBLEP sawtooth + dual SVF bandpass, inspired by `hakihakii/bibibobo`, MIT). Every Web Studio feature is exposed in `tools/bibo_voice/cli.py` with `--json` output.

## Fast Decision Tree

1. **Inspect available voices, moods & vowels**:
   ```bash
   python tools/bibo_voice/cli.py list-voices --json
   ```
2. **Use `-` as a 1-cell time rest (`1 * step`, scaled by `--speed`)**:
   - Example: `"我--是---大-肥鱼！"` inserts exact 2-beat, 3-beat, and 1-beat rests.
3. **Plan / inspect per-syllable indices, timing & MIDI pitches before fine-tuning**:
   ```bash
   python tools/bibo_voice/cli.py plan --voice guide --speed 1.15 --text "点击--移动一格！" --json
   ```
4. **Generate one line (WAV + optional per-character timeline JSON)**:
   ```bash
   python tools/bibo_voice/cli.py speak --voice guide --mood encourage --speed 1.15 --text "点击高亮绿色格子--移动一格即可无伤闪避。" --out out.wav --score-out out.score.json --json
   ```
   - Supports per-syllable `--overrides` with `midi`, `vowel` (`0..4`), `glide`, `dur`, `start_ms`, `offset_ms`.
   - Prefer `--text-file <utf8.txt>` and `--overrides <file.json>` on Windows PowerShell.
5. **Batch-generate tutorial / dialogue audio**:
   ```bash
   python tools/bibo_voice/cli.py batch --input lines.json --out-dir out_dir --with-scores --json
   ```
6. **Create or update a reusable character voice in `tools/bibo_voice/voices.json`**:
   ```bash
   python tools/bibo_voice/cli.py save-voice --voice new_hero --from guide --name "新角色" --tag "清亮干脆" --scale "67,69,72,74,76" --formant 1.08 --chirp 0.9 --fall -1.0 --step 0.13 --json
   ```
7. **Export 5 vowel clips for real-time Godot typewriter playback**:
   ```bash
   python tools/bibo_voice/cli.py export-bank --voice guide --out-dir bank_dir --json
   ```
8. **Verify after any change**:
   ```bash
   python tools/bibo_voice/cli.py verify
   ```

See `tools/bibo_voice/README.md` for the full parameter table, archetype tuning reference, and JSON schemas.
