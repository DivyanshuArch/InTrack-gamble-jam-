extends Node

const SETTINGS_PATH := "user://settings.cfg"
const AUDIO_SECTION := "audio"

var master_volume := 0.85
var music_volume := 0.80
var sfx_volume := 0.85
var music_muted := false
var sfx_muted := false

var _bgm_player: AudioStreamPlayer
var _sfx_cache: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_settings()

	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.finished.connect(_on_bgm_finished)
	add_child(_bgm_player)

	_apply_audio_settings()
	play_bgm("res://assets/audio/bgm_race.ogg")


func _on_bgm_finished() -> void:
	if _bgm_player and _bgm_player.stream and not music_muted:
		_bgm_player.play()


func set_master_volume(val: float) -> void:
	master_volume = clampf(val, 0.0, 1.0)
	_apply_audio_settings()
	_save_settings()


func set_music_volume(val: float) -> void:
	music_volume = clampf(val, 0.0, 1.0)
	_apply_audio_settings()
	_save_settings()


func set_sfx_volume(val: float) -> void:
	sfx_volume = clampf(val, 0.0, 1.0)
	_apply_audio_settings()
	_save_settings()


func set_music_muted(muted: bool) -> void:
	music_muted = muted
	_apply_audio_settings()
	_save_settings()


func set_sfx_muted(muted: bool) -> void:
	sfx_muted = muted
	_apply_audio_settings()
	_save_settings()


func get_sfx_gain_db() -> float:
	if sfx_muted or sfx_volume <= 0.001:
		return -80.0
	return linear_to_db(sfx_volume)


func _apply_audio_settings() -> void:
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, master_volume <= 0.001)
		AudioServer.set_bus_volume_db(master_idx, linear_to_db(maxf(master_volume, 0.001)))

	if _bgm_player:
		if music_muted or music_volume <= 0.001:
			_bgm_player.volume_db = -80.0
			_bgm_player.stream_paused = true
		else:
			_bgm_player.stream_paused = false
			_bgm_player.volume_db = linear_to_db(music_volume) - 6.0


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	master_volume = float(cfg.get_value(AUDIO_SECTION, "master_volume", 0.85))
	music_volume = float(cfg.get_value(AUDIO_SECTION, "music_volume", 0.80))
	sfx_volume = float(cfg.get_value(AUDIO_SECTION, "sfx_volume", 0.85))
	music_muted = bool(cfg.get_value(AUDIO_SECTION, "music_muted", false))
	sfx_muted = bool(cfg.get_value(AUDIO_SECTION, "sfx_muted", false))


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value(AUDIO_SECTION, "master_volume", master_volume)
	cfg.set_value(AUDIO_SECTION, "music_volume", music_volume)
	cfg.set_value(AUDIO_SECTION, "sfx_volume", sfx_volume)
	cfg.set_value(AUDIO_SECTION, "music_muted", music_muted)
	cfg.set_value(AUDIO_SECTION, "sfx_muted", sfx_muted)
	cfg.save(SETTINGS_PATH)


func load_wav(path: String, loop: bool = false) -> AudioStream:
	if _sfx_cache.has(path):
		return _sfx_cache[path]

	var base := path.get_basename()
	var candidates := [path, base + ".ogg", base + ".mp3", base + ".wav"]
	var stream: AudioStream = null
	for cand in candidates:
		if ResourceLoader.exists(cand):
			stream = ResourceLoader.load(cand) as AudioStream
			if stream:
				break
		elif cand.ends_with(".ogg") and FileAccess.file_exists(cand):
			stream = AudioStreamOggVorbis.load_from_file(ProjectSettings.globalize_path(cand))
			if stream:
				break
		elif cand.ends_with(".wav") and FileAccess.file_exists(cand):
			stream = AudioStreamWAV.load_from_file(ProjectSettings.globalize_path(cand))
			if stream:
				break

	if not stream:
		return null

	if loop:
		if stream is AudioStreamWAV:
			var wav := stream as AudioStreamWAV
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			var channels := 2 if wav.stereo else 1
			var bytes_per_sample := 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
			var sample_count := int(wav.data.size() / (channels * bytes_per_sample))
			if sample_count > 0:
				wav.loop_begin = 0
				wav.loop_end = sample_count
		elif "loop" in stream:
			stream.set("loop", true)

	_sfx_cache[path] = stream
	return stream


func play_bgm(path: String) -> void:
	var stream := load_wav(path, true)
	if stream and _bgm_player.stream != stream:
		_bgm_player.stream = stream
		_bgm_player.play()
		_apply_audio_settings()


func play_sfx(path: String, volume_db: float = -4.0, pitch_scale: float = 1.0) -> void:
	if sfx_muted or sfx_volume <= 0.001:
		return
	var stream := load_wav(path, false)
	if not stream:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = volume_db + linear_to_db(sfx_volume)
	p.pitch_scale = pitch_scale
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
