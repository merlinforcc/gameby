extends Node
## 游戏音频管理器：加载仓库内置 game/assets/sgby/audio/ 下的 WAV 音效与 BGM，支持独立音量调节

var music_enabled: bool = true
var sfx_enabled: bool = true
var music_volume: float = 0.72  # 0.0 ~ 1.0
var sfx_volume: float = 0.85    # 0.0 ~ 1.0

var _bgm_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_idx: int = 0
var _streams: Dictionary = {}
var _last_play_ms: Dictionary = {}
var _current_bgm_key: String = ""

const SFX_POOL_SIZE := 12


func _ready() -> void:
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.volume_db = _vol_to_db(music_volume, -4.0)
	_bgm_player.finished.connect(_on_bgm_finished)
	add_child(_bgm_player)

	for _i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.volume_db = _vol_to_db(sfx_volume, 0.0)
		add_child(p)
		_sfx_players.append(p)

	_load_index()


func _vol_to_db(lin: float, base_offset_db: float = 0.0) -> float:
	if lin <= 0.005:
		return -80.0
	return linear_to_db(clampf(lin, 0.005, 1.0)) + base_offset_db


func _load_index() -> void:
	var idx_path := "res://assets/sgby/audio/audio_index.json"
	if not FileAccess.file_exists(idx_path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(idx_path))
	if parsed is Dictionary:
		for key in parsed.keys():
			var res_path := str(parsed[key])
			if ResourceLoader.exists(res_path):
				_streams[key] = load(res_path)


func play_bgm(key: String) -> void:
	_current_bgm_key = key
	if not music_enabled or music_volume <= 0.005:
		_bgm_player.stop()
		return
	if not _streams.has(key):
		return
	var st: AudioStream = _streams[key]
	if _bgm_player.stream == st and _bgm_player.playing:
		return
	_bgm_player.volume_db = _vol_to_db(music_volume, -4.0)
	_bgm_player.stream = st
	_bgm_player.play()


func _on_bgm_finished() -> void:
	if music_enabled and music_volume > 0.005 and _current_bgm_key != "" and _streams.has(_current_bgm_key):
		_bgm_player.play()


func set_music_enabled(enabled: bool) -> void:
	music_enabled = enabled
	if music_enabled and music_volume > 0.005:
		if _current_bgm_key != "":
			play_bgm(_current_bgm_key)
	else:
		_bgm_player.stop()


func set_sfx_enabled(enabled: bool) -> void:
	sfx_enabled = enabled


func set_music_volume(v: float) -> void:
	music_volume = clampf(v, 0.0, 1.0)
	_bgm_player.volume_db = _vol_to_db(music_volume, -4.0)
	if music_volume <= 0.005:
		_bgm_player.stop()
	elif music_enabled and not _bgm_player.playing and _current_bgm_key != "":
		play_bgm(_current_bgm_key)


func set_sfx_volume(v: float) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)


func play_sfx(key: String, cooldown_ms: int = 90, vol_db: float = -4.0) -> void:
	if not sfx_enabled or sfx_volume <= 0.005 or not _streams.has(key):
		return
	var now := Time.get_ticks_msec()
	var prev: int = int(_last_play_ms.get(key, 0))
	if now - prev < cooldown_ms:
		return
	_last_play_ms[key] = now

	var p := _sfx_players[_sfx_idx]
	_sfx_idx = (_sfx_idx + 1) % _sfx_players.size()
	p.stream = _streams[key]
	p.volume_db = _vol_to_db(sfx_volume, vol_db)
	p.play()
