class_name TimeWarpAudio
extends Node

const BUS_NAME := &"TimeWarp"
const EFFECT_COUNT := 4
const NORMAL_CUTOFF_HZ := 20500.0
const SUBMERGED_CUTOFF_HZ := 2600.0
const MAX_DELAY_TAP_1_DB := -18.0
const MAX_DELAY_TAP_2_DB := -22.0
const MAX_DELAY_FEEDBACK_DB := -26.0
const MAX_REVERB_WET := 0.22
const MAX_NOISE_VOLUME_DB := -32.0
const SILENT_DB := -60.0
const NOISE_MIX_RATE := 24000
const NOISE_LOOP_SECONDS := 2.0
const NOISE_SMOOTHING := 0.0494
const NOISE_SETTLE_FRAMES := 400
# The echo and the reverb are the costly effects; at rest they add nothing audible.
const DELAY_INDEX := 1
const REVERB_INDEX := 2

var intensity := 0.0
var low_pass: AudioEffectLowPassFilter
var delay: AudioEffectDelay
var reverb: AudioEffectReverb
var limiter: AudioEffectHardLimiter
var noise_player: AudioStreamPlayer


static func ensure_bus() -> int:
	var bus_index := AudioServer.get_bus_index(BUS_NAME)
	if bus_index < 0:
		AudioServer.add_bus()
		bus_index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus_index, BUS_NAME)
	AudioServer.set_bus_send(bus_index, &"Master")
	if AudioServer.get_bus_effect_count(bus_index) != EFFECT_COUNT:
		while AudioServer.get_bus_effect_count(bus_index) > 0:
			AudioServer.remove_bus_effect(bus_index, 0)
		_add_effects(bus_index)
	return bus_index


static func _add_effects(bus_index: int) -> void:
	var low_pass := AudioEffectLowPassFilter.new()
	low_pass.resource_name = "SubmergedLowPass"
	low_pass.cutoff_hz = NORMAL_CUTOFF_HZ
	low_pass.resonance = 0.18
	AudioServer.add_bus_effect(bus_index, low_pass)

	var delay := AudioEffectDelay.new()
	delay.resource_name = "FallingEcho"
	delay.dry = 1.0
	delay.tap1_active = true
	delay.tap1_delay_ms = 92.0
	delay.tap1_level_db = SILENT_DB
	delay.tap1_pan = -0.35
	delay.tap2_active = true
	delay.tap2_delay_ms = 137.0
	delay.tap2_level_db = SILENT_DB
	delay.tap2_pan = 0.35
	delay.feedback_active = true
	delay.feedback_delay_ms = 184.0
	delay.feedback_level_db = SILENT_DB
	delay.feedback_lowpass = 3400.0
	AudioServer.add_bus_effect(bus_index, delay)

	var reverb := AudioEffectReverb.new()
	reverb.resource_name = "TunnelDepth"
	reverb.room_size = 0.78
	reverb.damping = 0.82
	reverb.spread = 0.92
	reverb.hipass = 0.18
	reverb.dry = 1.0
	reverb.wet = 0.0
	AudioServer.add_bus_effect(bus_index, reverb)

	var limiter := AudioEffectHardLimiter.new()
	limiter.resource_name = "TimeWarpPeakGuard"
	limiter.ceiling_db = -0.8
	limiter.pre_gain_db = 0.0
	limiter.release = 0.10
	AudioServer.add_bus_effect(bus_index, limiter)


func setup() -> void:
	var bus_index := ensure_bus()
	low_pass = AudioServer.get_bus_effect(bus_index, 0) as AudioEffectLowPassFilter
	delay = AudioServer.get_bus_effect(bus_index, 1) as AudioEffectDelay
	reverb = AudioServer.get_bus_effect(bus_index, 2) as AudioEffectReverb
	limiter = AudioServer.get_bus_effect(bus_index, 3) as AudioEffectHardLimiter

	if _is_web_runtime():
		_apply_intensity()
		return

	noise_player = AudioStreamPlayer.new()
	noise_player.name = "SubmergedNoise"
	noise_player.stream = _noise_loop()
	noise_player.bus = BUS_NAME
	noise_player.volume_db = SILENT_DB
	add_child(noise_player)
	noise_player.play()
	_apply_intensity()


func _exit_tree() -> void:
	if is_instance_valid(noise_player):
		noise_player.stop()


func update_effect(value: float) -> void:
	var target := clampf(value, 0.0, 1.0)
	if target != intensity:
		intensity = target
		_apply_intensity()


func _apply_intensity() -> void:
	low_pass.cutoff_hz = exp(lerpf(log(NORMAL_CUTOFF_HZ), log(SUBMERGED_CUTOFF_HZ), intensity))
	low_pass.resonance = lerpf(0.18, 0.42, intensity)
	delay.tap1_level_db = lerpf(SILENT_DB, MAX_DELAY_TAP_1_DB, intensity)
	delay.tap2_level_db = lerpf(SILENT_DB, MAX_DELAY_TAP_2_DB, intensity)
	delay.feedback_level_db = lerpf(SILENT_DB, MAX_DELAY_FEEDBACK_DB, intensity)
	reverb.wet = MAX_REVERB_WET * intensity
	var active := intensity > 0.0
	var bus_index := AudioServer.get_bus_index(BUS_NAME)
	for effect_index: int in [DELAY_INDEX, REVERB_INDEX]:
		if AudioServer.is_bus_effect_enabled(bus_index, effect_index) != active:
			AudioServer.set_bus_effect_enabled(bus_index, effect_index, active)
	if noise_player != null:
		noise_player.volume_db = lerpf(SILENT_DB, MAX_NOISE_VOLUME_DB, intensity)
		noise_player.stream_paused = not active


# Soft low rumble: white noise through a one-pole low-pass, half shared between the ears.
func _noise_loop() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x13579BDF
	var frames := int(NOISE_MIX_RATE * NOISE_LOOP_SECONDS)
	var white := PackedVector2Array()
	white.resize(frames)
	for i in range(frames):
		white[i] = Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
	# Settling the filter on the end of the loop first makes the loop point seamless.
	var level := Vector2.ZERO
	for i in range(frames - NOISE_SETTLE_FRAMES, frames):
		level += (white[i] - level) * NOISE_SMOOTHING
	var data := PackedByteArray()
	data.resize(frames * 4)
	for i in range(frames):
		level += (white[i] - level) * NOISE_SMOOTHING
		var shared := (level.x + level.y) * 0.28
		data.encode_s16(i * 4, int((level.x * 0.72 + shared) * 23170.0))
		data.encode_s16(i * 4 + 2, int((level.y * 0.72 + shared) * 23170.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.stereo = true
	stream.mix_rate = NOISE_MIX_RATE
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = frames
	return stream


func _is_web_runtime() -> bool:
	return OS.get_name() == "Web" or OS.has_feature("web")
