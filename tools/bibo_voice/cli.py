"""CLI entrypoint for ECHO Bibo Voice — 100% feature parity for humans & AI agents (stdlib only).

DSP pipeline (PolyBLEP saw + dual SVF bandpass) inspired by hakihakii/bibibobo (MIT License).
"""

from __future__ import annotations

import argparse
from array import array
import hashlib
import json
from pathlib import Path
import re
import sys
import tempfile
from typing import Any
import wave

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from tools.bibo_voice.prosody import build_score, load_voice_catalog, save_voice_catalog
from tools.bibo_voice.synth import SAMPLE_RATE, render_score, render_syllable_clip, save_wav

VOICE_ID_RE = re.compile(r"^[a-z][a-z0-9_]{1,31}$")
BUILTIN_VOICES = {"guide", "sakura", "sevrin", "dest_lee", "echo_sprite"}


def _sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _parse_json_arg(raw: str | None) -> Any:
    if not raw:
        return None
    candidate = Path(raw)
    if candidate.exists() and candidate.is_file():
        return json.loads(candidate.read_text(encoding="utf-8"))
    return json.loads(raw)


def _parse_scale_arg(raw: str | None) -> list[float] | None:
    if not raw:
        return None
    parts = [p.strip() for p in raw.replace("[", "").replace("]", "").split(",") if p.strip()]
    scale = [float(p) for p in parts]
    if not scale:
        raise ValueError("--scale must contain at least one MIDI note number (e.g. 71,74,76,79,81)")
    for m in scale:
        if m < 36.0 or m > 96.0:
            raise ValueError(f"MIDI note {m} out of valid range 36..96")
    return scale


def _resolve_text(args: argparse.Namespace) -> str:
    if getattr(args, "text_file", None):
        return Path(args.text_file).read_text(encoding="utf-8")
    if getattr(args, "text", None) is not None:
        return str(args.text)
    raise ValueError("Either --text or --text-file is required.")


def _collect_voice_overrides(args: argparse.Namespace) -> dict[str, Any]:
    ov: dict[str, Any] = {}
    if getattr(args, "voice_json", None):
        loaded = _parse_json_arg(args.voice_json)
        if not isinstance(loaded, dict):
            raise ValueError("--voice-json must decode to a JSON object")
        ov.update(loaded)
    scale = _parse_scale_arg(getattr(args, "scale", None))
    if scale is not None:
        ov["scale"] = scale
    field_map = (
        ("midi_shift", "midi_shift"),
        ("formant", "formant"),
        ("step", "step"),
        ("gap", "gap"),
        ("max_dur", "max_dur"),
        ("hold", "hold"),
        ("chirp", "chirp"),
        ("fall", "fall"),
        ("gain", "gain"),
        ("q1", "q1"),
        ("q2", "q2"),
        ("vibrato_depth", "vibrato_depth"),
        ("vibrato_hz", "vibrato_hz"),
        ("drive", "drive"),
    )
    for arg_name, key in field_map:
        val = getattr(args, arg_name, None)
        if val is not None:
            ov[key] = val
    return ov


def _add_voice_tuning_flags(parser: argparse.ArgumentParser) -> None:
    parser.add_argument("--voice-json", default=None, help="JSON string or file path overriding voice fields.")
    parser.add_argument("--scale", default=None, help="Comma-separated MIDI scale notes (e.g. '71,74,76,79,81').")
    parser.add_argument("--midi-shift", type=float, default=None, help="Transpose whole voice in semitones (-12..+12).")
    parser.add_argument("--formant", type=float, default=None, help="Formant scale (>1 brighter/cuter, <1 deeper).")
    parser.add_argument("--step", type=float, default=None, help="Base seconds per syllable (e.g. 0.135).")
    parser.add_argument("--gap", type=float, default=None, help="Base pause seconds between clauses (e.g. 0.22).")
    parser.add_argument("--max-dur", type=float, default=None, help="Max single-syllable duration in seconds.")
    parser.add_argument("--hold", type=float, default=None, help="Syllable duty ratio of step (0.3..1.0).")
    parser.add_argument("--chirp", type=float, default=None, help="Attack pitch scoop/chirp in semitones (0..3.5).")
    parser.add_argument("--fall", type=float, default=None, help="Statement final-syllable glide in semitones (-5..+3).")
    parser.add_argument("--gain", type=float, default=None, help="Pre-limiter voice gain (default ~0.16).")
    parser.add_argument("--q1", type=float, default=None, help="First SVF bandpass Q factor (default 4.0).")
    parser.add_argument("--q2", type=float, default=None, help="Second SVF bandpass Q factor (default 5.0).")
    parser.add_argument("--vibrato-depth", type=float, default=None, help="Vibrato depth ratio (default 0.012).")
    parser.add_argument("--vibrato-hz", type=float, default=None, help="Vibrato rate in Hz (default 6.0).")
    parser.add_argument("--drive", type=float, default=None, help="Soft tanh limiter drive (default 2.4).")


def _cmd_list_voices(args: argparse.Namespace) -> int:
    catalog = load_voice_catalog(Path(args.catalog) if args.catalog else None)
    if args.json:
        print(json.dumps({
            "voices": {
                vid: {
                    "name": v["name"],
                    "tag": v.get("tag", ""),
                    "accent_color": v.get("accent_color", ""),
                    "scale": v.get("scale", []),
                    "formant": v.get("formant", 1.15),
                    "chirp": v.get("chirp", 0.0),
                    "fall": v.get("fall", 0.0),
                    "step": v.get("step", 0.14),
                }
                for vid, v in catalog["voices"].items()
            },
            "moods": catalog["moods"],
            "vowels": catalog["vowels"],
        }, ensure_ascii=False, indent=2))
        return 0
    print("Voices:")
    for vid, v in catalog["voices"].items():
        print(
            f"  - {vid:12s} | {v['name']} ({v.get('tag', '')}) | "
            f"scale={v['scale']} formant={v['formant']} chirp={v['chirp']} fall={v['fall']} step={v['step']}s"
        )
    print("\nMoods:")
    for mid, m in catalog["moods"].items():
        print(f"  - {mid:12s} | {m.get('label', mid)} (midi_shift={m['midi_shift']}, step_scale={m['step_scale']})")
    print("\nVowels (index 0..4):")
    for vw in catalog["vowels"]:
        print(f"  - v{vw['id']} | {vw['label']} (F1={vw['f1']}Hz, F2={vw['f2']}Hz)")
    return 0


def _cmd_show_voice(args: argparse.Namespace) -> int:
    catalog = load_voice_catalog(Path(args.catalog) if args.catalog else None)
    if args.voice not in catalog["voices"]:
        raise ValueError(f"Unknown voice '{args.voice}'. Available: {', '.join(sorted(catalog['voices']))}")
    payload = {"voice_id": args.voice, "profile": catalog["voices"][args.voice]}
    print(json.dumps(payload, ensure_ascii=False, indent=2))
    return 0


def _cmd_save_voice(args: argparse.Namespace) -> int:
    voice_id = args.voice.strip()
    if not VOICE_ID_RE.match(voice_id):
        raise ValueError("voice id must match ^[a-z][a-z0-9_]{1,31}$ (e.g. tutor_cat, boss_warden)")
    cat_path = Path(args.catalog) if args.catalog else None
    catalog = load_voice_catalog(cat_path)
    base_id = args.base if args.base else (voice_id if voice_id in catalog["voices"] else "guide")
    if base_id not in catalog["voices"]:
        raise ValueError(f"Unknown --from base voice '{base_id}'")
    profile = dict(catalog["voices"][base_id])
    overrides = _collect_voice_overrides(args)
    shift = float(overrides.pop("midi_shift", 0.0) or 0.0)
    profile.update(overrides)
    if abs(shift) > 1e-6 and isinstance(profile.get("scale"), list):
        profile["scale"] = [round(float(m) + shift, 1) for m in profile["scale"]]
    if args.name:
        profile["name"] = args.name
    elif voice_id not in catalog["voices"] and base_id != voice_id:
        profile["name"] = voice_id
    if args.tag is not None:
        profile["tag"] = args.tag
    if args.accent_color:
        profile["accent_color"] = args.accent_color

    catalog["voices"][voice_id] = profile
    save_voice_catalog(catalog, cat_path)
    result = {"ok": True, "voice_id": voice_id, "profile": profile}
    if args.json:
        print(json.dumps(result, ensure_ascii=False, indent=2))
    else:
        print(f"Saved voice '{voice_id}' ({profile['name']}) to {cat_path or 'tools/bibo_voice/voices.json'}")
    return 0


def _cmd_delete_voice(args: argparse.Namespace) -> int:
    voice_id = args.voice.strip()
    cat_path = Path(args.catalog) if args.catalog else None
    catalog = load_voice_catalog(cat_path)
    if voice_id not in catalog["voices"]:
        raise ValueError(f"Unknown voice '{voice_id}'")
    if voice_id in BUILTIN_VOICES and not args.force:
        raise ValueError(f"'{voice_id}' is a built-in ECHO voice. Pass --force to delete it.")
    del catalog["voices"][voice_id]
    save_voice_catalog(catalog, cat_path)
    if args.json:
        print(json.dumps({"ok": True, "deleted": voice_id}, ensure_ascii=False, indent=2))
    else:
        print(f"Deleted voice '{voice_id}'")
    return 0


def _cmd_plan(args: argparse.Namespace) -> int:
    catalog = load_voice_catalog(Path(args.catalog) if args.catalog else None)
    text = _resolve_text(args)
    voice_overrides = _collect_voice_overrides(args)
    token_overrides = _parse_json_arg(args.overrides)
    score = build_score(
        text=text,
        voice_id=args.voice,
        mood_id=args.mood,
        speed=args.speed,
        seed=args.seed,
        voice_overrides=voice_overrides or None,
        token_overrides=token_overrides,
        catalog=catalog,
    )
    if args.out:
        out_path = Path(args.out)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(json.dumps(score, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    if args.json or not args.out:
        if args.json:
            print(json.dumps(score, ensure_ascii=False, indent=2))
        else:
            print(f"Score: voice={args.voice} mood={args.mood} speed={score['speed']}x step={score['step_ms']}ms total={score['total_ms']}ms ({score['syllable_count']} syllables)")
            for tok in score["tokens"]:
                if tok["kind"] == "syllable":
                    print(
                        f"  [{tok['index']:02d}] {tok['char']:4s} | t={tok['start_ms']:6.1f}ms dur={tok['duration_ms']:5.1f}ms "
                        f"| midi={tok['midi']:5.1f} ({tok['freq_hz']:6.1f}Hz) glide={tok['glide']:+4.1f} v{tok['vowel']}"
                    )
                elif tok["kind"] == "rest":
                    print(f"  [--] -    | rest  {tok['duration_ms']:.1f}ms (1 beat)")
                else:
                    print(f"  [--] {tok['char']:4s} | pause {tok['duration_ms']:.1f}ms")
    else:
        print(f"Wrote score ({score['syllable_count']} syllables, {score['total_ms']}ms) to {args.out}")
    return 0


def _cmd_speak(args: argparse.Namespace) -> int:
    catalog = load_voice_catalog(Path(args.catalog) if args.catalog else None)
    text = _resolve_text(args)
    voice_overrides = _collect_voice_overrides(args)
    token_overrides = _parse_json_arg(args.overrides)
    score = build_score(
        text=text,
        voice_id=args.voice,
        mood_id=args.mood,
        speed=args.speed,
        seed=args.seed,
        voice_overrides=voice_overrides or None,
        token_overrides=token_overrides,
        catalog=catalog,
    )
    pcm = render_score(score)
    out_path = Path(args.out)
    save_wav(out_path, pcm)
    score_path: Path | None = None
    if args.score_out:
        score_path = Path(args.score_out)
        score_path.parent.mkdir(parents=True, exist_ok=True)
        score_path.write_text(json.dumps(score, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    summary = {
        "wav": str(out_path),
        "score": str(score_path) if score_path else None,
        "voice": args.voice,
        "mood": args.mood,
        "speed": score["speed"],
        "syllable_count": score["syllable_count"],
        "duration_ms": round(len(pcm) / 2 / SAMPLE_RATE * 1000.0, 1),
        "sample_rate": SAMPLE_RATE,
        "sha256": _sha256_file(out_path),
    }
    if args.json:
        print(json.dumps(summary, ensure_ascii=False, indent=2))
    else:
        print(
            f"Rendered {out_path} ({summary['duration_ms']} ms, "
            f"{summary['syllable_count']} syllables, {summary['speed']}x, 44.1kHz, sha256={summary['sha256'][:12]})"
        )
    return 0


def _cmd_batch(args: argparse.Namespace) -> int:
    script_path = Path(args.input)
    payload = json.loads(script_path.read_text(encoding="utf-8"))
    lines = payload["lines"] if isinstance(payload, dict) and "lines" in payload else payload
    if not isinstance(lines, list):
        raise ValueError("Batch input must be a JSON array or {\"lines\": [...]}.")

    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    catalog = load_voice_catalog(Path(args.catalog) if args.catalog else None)
    manifest_entries: list[dict[str, Any]] = []

    for idx, entry in enumerate(lines):
        line_id = str(entry.get("id") or f"line_{idx + 1:03d}")
        text = str(entry["text"])
        voice_id = str(entry.get("voice", args.default_voice))
        mood_id = str(entry.get("mood", "neutral"))
        speed = float(entry.get("speed", args.speed))
        seed = int(entry.get("seed", 0))
        voice_overrides = entry.get("voice_overrides")
        token_overrides = entry.get("overrides")

        score = build_score(
            text=text,
            voice_id=voice_id,
            mood_id=mood_id,
            speed=speed,
            seed=seed,
            voice_overrides=voice_overrides,
            token_overrides=token_overrides,
            catalog=catalog,
        )
        pcm = render_score(score)
        wav_path = out_dir / f"{line_id}.wav"
        save_wav(wav_path, pcm)
        score_rel: str | None = None
        if args.with_scores:
            score_path = out_dir / f"{line_id}.score.json"
            score_path.write_text(json.dumps(score, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
            score_rel = score_path.name

        manifest_entries.append({
            "id": line_id,
            "voice": voice_id,
            "mood": mood_id,
            "speed": score["speed"],
            "text": text,
            "wav": wav_path.name,
            "score": score_rel,
            "syllable_count": score["syllable_count"],
            "duration_ms": round(len(pcm) / 2 / SAMPLE_RATE * 1000.0, 1),
            "sha256": _sha256_file(wav_path),
        })

    manifest = {
        "version": 2,
        "source": str(script_path),
        "sample_rate": SAMPLE_RATE,
        "count": len(manifest_entries),
        "entries": manifest_entries,
    }
    manifest_path = out_dir / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    if args.json:
        print(json.dumps(manifest, ensure_ascii=False, indent=2))
    else:
        print(f"Rendered {len(manifest_entries)} lines into {out_dir} (manifest: {manifest_path.name})")
    return 0


def _cmd_export_bank(args: argparse.Namespace) -> int:
    catalog = load_voice_catalog(Path(args.catalog) if args.catalog else None)
    if args.voice not in catalog["voices"]:
        raise ValueError(f"Unknown voice '{args.voice}'")
    voice = dict(catalog["voices"][args.voice])
    voice.update(_collect_voice_overrides(args))
    vowels = catalog["vowels"]
    scale = voice.get("scale") or [71, 74, 76, 79, 81]
    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    clips: list[dict[str, Any]] = []
    for v_idx, v_obj in enumerate(vowels):
        midi = float(scale[v_idx % len(scale)]) + float(voice.get("midi_shift", 0.0))
        clip_name = f"{args.voice}_v{v_idx}.wav"
        pcm = render_syllable_clip(voice=voice, vowel_index=v_idx, midi=midi, vowels=vowels)
        wav_path = out_dir / clip_name
        save_wav(wav_path, pcm)
        clips.append({
            "vowel": v_idx,
            "label": v_obj["label"],
            "midi": midi,
            "wav": clip_name,
            "duration_ms": round(len(pcm) / 2 / SAMPLE_RATE * 1000.0, 1),
            "sha256": _sha256_file(wav_path),
        })

    bank = {
        "version": 2,
        "voice_id": args.voice,
        "voice": voice,
        "sample_rate": SAMPLE_RATE,
        "clips": clips,
    }
    bank_path = out_dir / "bank.json"
    bank_path.write_text(json.dumps(bank, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    if args.json:
        print(json.dumps(bank, ensure_ascii=False, indent=2))
    else:
        print(f"Exported {len(clips)} vowel clips for '{args.voice}' into {out_dir}")
    return 0


def _inspect_wav(path: Path) -> tuple[int, float, int]:
    with wave.open(str(path), "rb") as wf:
        assert wf.getnchannels() == 1, f"{path}: expected mono"
        assert wf.getsampwidth() == 2, f"{path}: expected 16-bit PCM"
        assert wf.getframerate() == SAMPLE_RATE, f"{path}: expected {SAMPLE_RATE}Hz"
        frames = wf.readframes(wf.getnframes())
    samples = array("h")
    samples.frombytes(frames)
    assert len(samples) > SAMPLE_RATE // 10, f"{path}: clip unexpectedly short"
    peak = max(abs(x) for x in samples)
    rms = (sum(x * x for x in samples) / len(samples)) ** 0.5 / 32767.0
    assert peak <= 32767, f"{path}: invalid peak={peak}"
    assert rms > 0.02, f"{path}: silent or too quiet rms={rms:.4f}"
    return len(samples), rms, peak


def _cmd_verify(args: argparse.Namespace) -> int:
    # `verify` 全靠 assert 做断言，而 `python -O` 会把 assert 整体去掉：那样"自检"
    # 会静默全绿、等于什么都没查。宁可直接拒绝运行。
    if not __debug__:
        print("bibo_voice verify: 依赖 assert 做断言，请不要用 python -O 运行。", file=sys.stderr)
        return 2
    if getattr(args, "json", False):
        # 机器读模式：阶段输出（含子命令自身的 JSON 与人话）全部走 stderr，
        # stdout 只留一个最终对象，`json.loads(stdout)` 才是合法的。
        real_stdout = sys.stdout
        sys.stdout = sys.stderr
        try:
            result = _verify_body()
        finally:
            sys.stdout = real_stdout
        print(json.dumps(result, ensure_ascii=False, indent=2))
        return 0 if result.get("ok") else 1
    result = _verify_body()
    print(result["summary"])
    return 0 if result.get("ok") else 1


def _verify_body() -> dict:
    catalog = load_voice_catalog()
    sample_text = "准备好了？准备好了！准备好了……"
    with tempfile.TemporaryDirectory(prefix="bibo_voice_verify_") as tmp:
        root = Path(tmp)
        checked = 0
        for vid in catalog["voices"]:
            p1 = root / f"{vid}_1.wav"
            p2 = root / f"{vid}_2.wav"
            s1 = build_score(sample_text, voice_id=vid, mood_id="neutral", catalog=catalog)
            s2 = build_score(sample_text, voice_id=vid, mood_id="neutral", catalog=catalog)
            assert s1 == s2, f"{vid}: score not deterministic"
            assert s1["syllable_count"] == 12, f"{vid}: expected 12 syllables"
            syls = [t for t in s1["tokens"] if t["kind"] == "syllable"]
            assert syls[3]["glide"] == 5.0, f"{vid}: question tail glide"
            assert syls[4]["midi"] == syls[0]["midi"] + 3.0, f"{vid}: exclamation pitch lift"
            assert syls[8]["midi"] == syls[0]["midi"] - 3.0, f"{vid}: ellipsis pitch drop"
            assert syls[11]["glide"] == -4.0, f"{vid}: ellipsis tail drop"
            save_wav(p1, render_score(s1))
            save_wav(p2, render_score(s2))
            assert _sha256_file(p1) == _sha256_file(p2), f"{vid}: WAV output not byte-deterministic"
            _inspect_wav(p1)
            checked += 1

        for mid in catalog["moods"]:
            mp = root / f"mood_{mid}.wav"
            sc = build_score("准备好了吗？开始教学啦！", voice_id="guide", mood_id=mid, catalog=catalog)
            save_wav(mp, render_score(sc))
            _inspect_wav(mp)
            checked += 1

        # Speed scaling keeps pitch contour identical
        sc_1x = build_score("点击高亮绿色格子移动一格。", voice_id="guide", speed=1.0, catalog=catalog)
        sc_2x = build_score("点击高亮绿色格子移动一格。", voice_id="guide", speed=2.0, catalog=catalog)
        assert sc_2x["total_ms"] < sc_1x["total_ms"] * 0.72, "2x speed should shorten utterance"
        assert [t["midi"] for t in sc_1x["tokens"] if t["kind"] == "syllable"] == [
            t["midi"] for t in sc_2x["tokens"] if t["kind"] == "syllable"
        ], "speed change must preserve pitch contour"

        # `-` rest delimiter adds exact 1-step time cells
        sc_no_rest = build_score("你好", voice_id="guide", speed=1.0, catalog=catalog)
        sc_three_rest = build_score("你---好", voice_id="guide", speed=1.0, catalog=catalog)
        syl_a = [t for t in sc_no_rest["tokens"] if t["kind"] == "syllable"]
        syl_b = [t for t in sc_three_rest["tokens"] if t["kind"] == "syllable"]
        expected_delta = round(3.0 * sc_three_rest["step_ms"], 1)
        actual_delta = round(syl_b[1]["start_ms"] - syl_a[1]["start_ms"], 1)
        assert abs(actual_delta - expected_delta) <= 0.5, f"3 '-' rests shifted {actual_delta}ms vs {expected_delta}ms"

        # Horizontal start_ms override moves syllable & extends total_ms
        sc_moved = build_score("你好", voice_id="guide", token_overrides={"1": {"start_ms": 950.0}}, catalog=catalog)
        syl_m = [t for t in sc_moved["tokens"] if t["kind"] == "syllable"]
        assert syl_m[1]["start_ms"] == 950.0 and sc_moved["total_ms"] >= 1200.0

        # Voice CRUD + plan in isolated catalog
        sandbox_cat = root / "voices_copy.json"
        save_voice_catalog(catalog, sandbox_cat)
        assert main([
            "save-voice", "--catalog", str(sandbox_cat),
            "--voice", "test_npc", "--from", "guide", "--name", "测试NPC", "--tag", "测试用",
            "--scale", "65,67,70,72", "--formant", "1.05", "--chirp", "0.8", "--json",
        ]) == 0
        assert main([
            "plan", "--catalog", str(sandbox_cat),
            "--voice", "test_npc", "--text", "你好--测试！", "--speed", "1.2",
            "--overrides", '{"0":{"midi":80,"vowel":1,"start_ms":40.0}}', "--out", str(root / "plan.json"),
        ]) == 0
        planned = json.loads((root / "plan.json").read_text(encoding="utf-8"))
        assert planned["tokens"][0]["midi"] == 80.0 and planned["tokens"][0]["start_ms"] == 40.0
        assert main(["delete-voice", "--catalog", str(sandbox_cat), "--voice", "test_npc", "--json"]) == 0

        bank_dir = root / "bank"
        assert main(["export-bank", "--voice", "guide", "--out-dir", str(bank_dir)]) == 0
        bank_meta = json.loads((bank_dir / "bank.json").read_text(encoding="utf-8"))
        assert len(bank_meta["clips"]) == len(catalog["vowels"])
        for clip in bank_meta["clips"]:
            _inspect_wav(bank_dir / clip["wav"])
            checked += 1

        example_batch = Path(__file__).resolve().parent / "examples" / "tutorial_lines.json"
        if example_batch.exists():
            batch_dir = root / "batch"
            assert main([
                "batch", "--input", str(example_batch), "--out-dir", str(batch_dir),
                "--default-voice", "guide", "--speed", "1.0", "--with-scores",
            ]) == 0
            manifest = json.loads((batch_dir / "manifest.json").read_text(encoding="utf-8"))
            assert manifest["count"] >= 4
            for item in manifest["entries"]:
                _inspect_wav(batch_dir / item["wav"])
                checked += 1

    summary = f"bibo_voice verify: ok ({checked} wav checks + '-' rest + 2D start_ms + voice CRUD passed)"
    print(summary)
    return {
        "ok": True,
        "command": "verify",
        "wav_checks": checked,
        "checks": ["byte-deterministic wav", "'-' rest cells", "2D start_ms", "voice CRUD"],
        "summary": summary,
    }


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="bibo_voice",
        description="ECHO Bibo Voice — PolyBLEP + dual-SVF character speech synthesizer (100% CLI parity for AI agents).",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    p_list = sub.add_parser("list-voices", help="List available character voices, moods, and vowel slots.")
    p_list.add_argument("--catalog", default=None, help="Optional custom voices.json path.")
    p_list.add_argument("--json", action="store_true", help="Print machine-readable JSON.")
    p_list.set_defaults(func=_cmd_list_voices)

    p_show = sub.add_parser("show-voice", help="Print the full JSON parameters of one voice profile.")
    p_show.add_argument("--voice", required=True, help="Voice profile id.")
    p_show.add_argument("--catalog", default=None, help="Optional custom voices.json path.")
    p_show.add_argument("--json", action="store_true", help="Accepted for CLI parity; this command always prints JSON.")
    p_show.set_defaults(func=_cmd_show_voice)

    p_save = sub.add_parser("save-voice", help="Create or update a reusable character voice in voices.json.")
    p_save.add_argument("--voice", required=True, help="Target voice id (^[a-z][a-z0-9_]{1,31}$).")
    p_save.add_argument("--from", dest="base", default=None, help="Base voice id to clone from.")
    p_save.add_argument("--name", default=None, help="Display name.")
    p_save.add_argument("--tag", default=None, help="Short trait summary for humans & AI.")
    p_save.add_argument("--accent-color", default=None, help="Hex UI theme color.")
    p_save.add_argument("--catalog", default=None, help="Optional custom voices.json path.")
    _add_voice_tuning_flags(p_save)
    p_save.add_argument("--json", action="store_true", help="Print machine-readable JSON.")
    p_save.set_defaults(func=_cmd_save_voice)

    p_del = sub.add_parser("delete-voice", help="Delete a voice profile from voices.json.")
    p_del.add_argument("--voice", required=True, help="Voice id to remove.")
    p_del.add_argument("--force", action="store_true", help="Allow deleting built-in ECHO voices.")
    p_del.add_argument("--catalog", default=None, help="Optional custom voices.json path.")
    p_del.add_argument("--json", action="store_true", help="Print machine-readable JSON.")
    p_del.set_defaults(func=_cmd_delete_voice)

    p_plan = sub.add_parser("plan", help="Inspect pitch-contour score without writing WAV.")
    p_plan.add_argument("--text", default=None, help="Input line (use '-' for 1-cell time rest).")
    p_plan.add_argument("--text-file", default=None, help="Read input line from a UTF-8 file.")
    p_plan.add_argument("--voice", default="guide", help="Voice profile id.")
    p_plan.add_argument("--mood", default="neutral", help="Mood modifier id.")
    p_plan.add_argument("--speed", type=float, default=1.0, help="Playback speed multiplier (0.4..2.5).")
    p_plan.add_argument("--seed", type=int, default=0, help="Optional hash offset seed.")
    p_plan.add_argument("--overrides", default=None, help="Per-syllable override JSON string or file path.")
    p_plan.add_argument("--catalog", default=None, help="Optional custom voices.json path.")
    _add_voice_tuning_flags(p_plan)
    p_plan.add_argument("--out", default=None, help="Optional path to save the planned score JSON.")
    p_plan.add_argument("--json", action="store_true", help="Print full score JSON to stdout.")
    p_plan.set_defaults(func=_cmd_plan)

    p_speak = sub.add_parser("speak", help="Synthesize one line to 44.1kHz WAV (and optional score JSON).")
    p_speak.add_argument("--text", default=None, help="Input line (use '-' for 1-cell time rest).")
    p_speak.add_argument("--text-file", default=None, help="Read input line from a UTF-8 file.")
    p_speak.add_argument("--voice", default="guide", help="Voice profile id.")
    p_speak.add_argument("--mood", default="neutral", help="Mood modifier id.")
    p_speak.add_argument("--speed", type=float, default=1.0, help="Playback speed multiplier (0.4..2.5).")
    p_speak.add_argument("--seed", type=int, default=0, help="Optional hash offset seed.")
    p_speak.add_argument("--overrides", default=None, help="Per-syllable override JSON string or file path.")
    p_speak.add_argument("--catalog", default=None, help="Optional custom voices.json path.")
    _add_voice_tuning_flags(p_speak)
    p_speak.add_argument("--out", required=True, help="Output WAV path.")
    p_speak.add_argument("--score-out", default=None, help="Optional output path for pitch-contour score JSON.")
    p_speak.add_argument("--json", action="store_true", help="Print machine-readable summary JSON.")
    p_speak.set_defaults(func=_cmd_speak)

    p_batch = sub.add_parser("batch", help="Batch-render a JSON dialogue script into WAVs + manifest.json.")
    p_batch.add_argument("--input", required=True, help="Path to JSON dialogue script.")
    p_batch.add_argument("--out-dir", required=True, help="Directory to write WAVs and manifest.json.")
    p_batch.add_argument("--default-voice", default="guide", help="Fallback voice id if an entry omits 'voice'.")
    p_batch.add_argument("--speed", type=float, default=1.0, help="Default speed multiplier if an entry omits 'speed'.")
    p_batch.add_argument("--with-scores", action="store_true", help="Also emit <id>.score.json for each line.")
    p_batch.add_argument("--catalog", default=None, help="Optional custom voices.json path.")
    p_batch.add_argument("--json", action="store_true", help="Print manifest JSON to stdout.")
    p_batch.set_defaults(func=_cmd_batch)

    p_bank = sub.add_parser("export-bank", help="Export 5 vowel WAV clips for real-time engine playback.")
    p_bank.add_argument("--voice", required=True, help="Voice profile id.")
    p_bank.add_argument("--out-dir", required=True, help="Directory to write clips and bank.json.")
    p_bank.add_argument("--catalog", default=None, help="Optional custom voices.json path.")
    _add_voice_tuning_flags(p_bank)
    p_bank.add_argument("--json", action="store_true", help="Print bank JSON to stdout.")
    p_bank.set_defaults(func=_cmd_export_bank)

    p_verify = sub.add_parser("verify", help="Run full deterministic synthesis, '-' rest, 2D timing & CRUD self-tests.")
    p_verify.add_argument("--json", action="store_true", help="Emit a single JSON report on stdout; progress goes to stderr.")
    p_verify.set_defaults(func=_cmd_verify)

    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    return int(args.func(args))


if __name__ == "__main__":
    raise SystemExit(main())
