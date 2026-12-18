extends Node

const GAME_START_STREAM: AudioStreamMP3 = preload("res://docs/Sound/freesound_community-game-start-6104.mp3")
const MOVE_STREAM: AudioStreamMP3 = preload("res://docs/Sound/moves over .mp3")
const BLOCKED_STREAM: AudioStreamMP3 = preload("res://docs/Sound/on Tap bloack.mp3")
const BACKGROUND_STREAM: AudioStreamMP3 = preload("res://docs/Sound/play back background .mp3")
const LEVEL_COMPLETE_STREAM: AudioStreamMP3 = preload("res://docs/Sound/level complete.mp3")

var sound_enabled: bool = true
var _ad_paused: bool = false
var music_player: AudioStreamPlayer
var effects_player: AudioStreamPlayer


func set_ad_paused(paused: bool) -> void:
	_ad_paused = paused
	if music_player == null:
		return
	if _ad_paused:
		music_player.stream_paused = true
		if effects_player != null:
			effects_player.stop()
	else:
		music_player.stream_paused = false
		if sound_enabled and not music_player.playing:
			music_player.play()


func _ready() -> void:
	name = "AudioManager"
	music_player = AudioStreamPlayer.new()
	music_player.name = "BackgroundMusic"
	var looping_stream: AudioStreamMP3 = BACKGROUND_STREAM.duplicate() as AudioStreamMP3
	looping_stream.loop = true
	music_player.stream = looping_stream
	music_player.volume_db = -18.0
	add_child(music_player)

	effects_player = AudioStreamPlayer.new()
	effects_player.name = "SoundEffects"
	effects_player.volume_db = -4.0
	add_child(effects_player)
	if sound_enabled:
		music_player.play()


func set_sound_enabled(enabled: bool) -> void:
	sound_enabled = enabled
	if music_player == null:
		return
	if sound_enabled:
		if not music_player.playing:
			music_player.play()
	else:
		music_player.stop()
		effects_player.stop()


func play_game_start() -> void:
	_play_effect(GAME_START_STREAM)


func play_mirror_move() -> void:
	_play_effect(MOVE_STREAM)


func play_blocked_tap() -> void:
	_play_effect(BLOCKED_STREAM)


func play_level_complete() -> void:
	_play_effect(LEVEL_COMPLETE_STREAM)


func _play_effect(stream: AudioStream) -> void:
	if not sound_enabled or effects_player == null:
		return
	effects_player.stream = stream
	effects_player.play()
