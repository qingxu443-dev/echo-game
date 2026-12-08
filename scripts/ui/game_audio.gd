class_name GameAudio
extends Node

const CUES := {"ui": "confirm", "pause": "chime", "move": "step", "hit": "impact"}
const DEFAULT_MUSIC_DB := -15.0
const DEFAULT_EFFECTS_DB := -9.0
const DEFAULT_NARRATION_DB := -6.0
const VOLUME_LEVELS := [0, 25, 50, 75, 100]
const VOLUME_LABELS := {"music": "音乐音量", "effects": "音效音量", "narration": "教学拟声音量"}
const VoiceBank = preload("res://assets/audio/tutorial/tutorial_voice.tres")
var music_enabled: bool = true
var effects_enabled: bool = true
var music_volume: int = 100
var effects_volume: int = 100
var narration_volume: int = 100
var settings_path: String = ""
var music: AudioStreamPlayer
var narration: AudioStreamPlayer
var narration_line: StringName = &""
var voices: Array[AudioStreamPlayer] = []
var cue_streams: Dictionary = {}
var voice_index: int = 0
var last_hit: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if settings_path.is_empty():
		settings_path = "user://audio_settings.cfg" if DisplayServer.get_name() != "headless" else "user://audio_test_%d.cfg" % OS.get_process_id()
	for bus in ["Music", "SFX", "Narration"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	var config := ConfigFile.new()
	if config.load(settings_path) == OK:
		music_enabled = bool(config.get_value("audio", "music", true))
		effects_enabled = bool(config.get_value("audio", "effects", true))
		music_volume = _load_volume(config, "music")
		effects_volume = _load_volume(config, "effects")
		narration_volume = _load_volume(config, "narration")
	_apply()
	music = AudioStreamPlayer.new()
	music.bus = "Music"
	var loop: AudioStreamWAV = load("res://assets/audio/dusk_ambient.wav").duplicate()
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin = 0
	var total_frames: int = roundi(loop.get_length() * float(loop.mix_rate))
	loop.loop_end = total_frames if total_frames > 0 else loop.data.size() / 2
	music.stream = loop
	add_child(music)
	narration = AudioStreamPlayer.new()
	narration.bus = "Narration"
	add_child(narration)
	for cue in CUES:
		cue_streams[cue] = load("res://assets/audio/%s.wav" % CUES[cue])
	for index in range(6):
		var player := AudioStreamPlayer.new()
		player.bus = "SFX"
		add_child(player)
		voices.append(player)
	if DisplayServer.get_name() != "headless": music.play()


func _apply() -> void:
	_apply_channel("Music", DEFAULT_MUSIC_DB, music_enabled, music_volume)
	_apply_channel("SFX", DEFAULT_EFFECTS_DB, effects_enabled, effects_volume)
	_apply_channel("Narration", DEFAULT_NARRATION_DB, true, narration_volume)
	if narration_volume == 0 and narration != null: speak_lesson(&"")


func _apply_channel(bus: String, base_db: float, enabled: bool, volume: int) -> void:
	var index := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_volume_db(index, base_db + linear_to_db(maxi(1, volume) / 100.0))
	AudioServer.set_bus_mute(index, not enabled or volume == 0)


func _load_volume(config: ConfigFile, channel: String) -> int:
	var value: Variant = config.get_value("audio", channel + "_volume", 100)
	return value if value is int and VOLUME_LEVELS.has(value) else 100


func set_enabled(channel: String, enabled: bool) -> bool:
	if channel not in ["music", "effects"]: return false
	return _save_settings(enabled if channel == "music" else music_enabled,
		enabled if channel == "effects" else effects_enabled, music_volume, effects_volume, narration_volume)


func set_volume(channel: String, value: int) -> bool:
	if not VOLUME_LABELS.has(channel) or not VOLUME_LEVELS.has(value): return false
	return _save_settings(music_enabled, effects_enabled,
		value if channel == "music" else music_volume, value if channel == "effects" else effects_volume,
		value if channel == "narration" else narration_volume)


func reset_settings() -> bool:
	return _save_settings(true, true, 100, 100, 100)


func _save_settings(music_on: bool, effects_on: bool, music_level: int, effects_level: int, narration_level: int) -> bool:
	var config := ConfigFile.new()
	if FileAccess.file_exists(settings_path):
		if config.load(settings_path) != OK: return false
		for field in ["music", "effects"]:
			if not config.get_value("audio", field, true) is bool: return false
	config.set_value("audio", "music", music_on)
	config.set_value("audio", "effects", effects_on)
	config.set_value("audio", "music_volume", music_level)
	config.set_value("audio", "effects_volume", effects_level)
	config.set_value("audio", "narration_volume", narration_level)
	if not SaveFile.write_config(settings_path, config): return false
	music_enabled = music_on
	effects_enabled = effects_on
	music_volume = music_level
	effects_volume = effects_level
	narration_volume = narration_level
	_apply()
	return true


func speak_lesson(line: StringName) -> void:
	if narration_volume == 0: line = &""
	if line == narration_line: return
	narration_line = line
	narration.stop()
	narration.stream = VoiceBank.stream_for(line)
	if narration.stream != null:
		narration.play()


func play_cue(cue: String) -> void:
	if not effects_enabled or not cue_streams.has(cue) or voices.is_empty(): return
	if cue == "hit":
		var now := Time.get_ticks_msec()
		if now - last_hit < 65: return
		last_hit = now
	var player := voices[voice_index]
	voice_index = (voice_index + 1) % voices.size()
	player.stream = cue_streams[cue]
	player.play()


func _exit_tree() -> void:
	if music != null: music.stop()
	if narration != null: narration.stop()
	for player in voices: player.stop()
