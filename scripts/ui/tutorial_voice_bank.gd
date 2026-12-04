class_name TutorialVoiceBank
extends Resource

@export var lines: Dictionary


func caption(id: StringName) -> String:
	return lines.get(String(id), {}).get("caption", "")


func stream_for(id: StringName) -> AudioStream:
	return lines.get(String(id), {}).get("stream")
