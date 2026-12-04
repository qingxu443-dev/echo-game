"""Build the tutorial WAVs and Godot voice bank from the checked-in Bibo script."""

import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


def string(value: str) -> str:
    return json.dumps(value, ensure_ascii=False)


def main() -> None:
    tool = Path(__file__).resolve().parent
    root = tool.parents[1]
    assets = root / "assets" / "audio" / "tutorial"
    assets.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as cache:
        rendered = Path(cache)
        subprocess.run(
            [sys.executable, str(tool / "cli.py"), "batch", "--input",
             str(tool / "tutorial_lines.json"), "--out-dir", str(rendered)],
            check=True,
        )
        lines = json.loads((rendered / "manifest.json").read_text(encoding="utf-8"))["entries"]
        output = [
            '[gd_resource type="Resource" script_class="TutorialVoiceBank" format=3]',
            "",
            '[ext_resource type="Script" path="res://scripts/ui/tutorial_voice_bank.gd" id="1_bank"]',
        ]
        records = []
        for index, line in enumerate(lines, start=2):
            resource_id = f"{index}_clip"
            wav = line["wav"]
            shutil.copyfile(rendered / wav, assets / wav)
            output.append(f'[ext_resource type="AudioStream" path="res://assets/audio/tutorial/{wav}" id="{resource_id}"]')
            records.append(
                f'{string(line["id"])}: {{ "voice": {string(line["voice"])}, '
                f'"caption": {string(line["text"])}, "stream": ExtResource("{resource_id}") }}'
            )
        output += ["", "[resource]", 'script = ExtResource("1_bank")', "lines = {"]
        output += [",\n".join(records), "}", ""]
        (assets / "tutorial_voice.tres").write_text("\n".join(output), encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
