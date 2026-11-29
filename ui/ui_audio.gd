class_name UiAudio
extends Node
## Procedural touch chirps (no audio files): short sine notes with a fast decay, generated into AudioStreamWAV
## data in code. One chirp on every button touch, a distinct note sequence per alert level for alert changes.
## Buses: "Master" (volume and mute from UiSettings) and "UI" (created at runtime, sends to Master).
## `played` is the call layer: every chirp that is actually handed to the player (never while muted or at
## volume 0), so tests assert on it, not on sound. Haptic tick on Android through Input.vibrate_handheld.

const MIX_RATE := 22050
const BUS_UI := "UI"
const BUS_MASTER := "Master"
const PEAK := 0.5            # linear amplitude of a note before the bus volume
const ATTACK_MS := 3.0       # fade-in against clicks
const DECAY := 4.0           # envelope exp(-DECAY * t / note length)
const HAPTIC_MS := 15
const PLAYED_MAX := 256
## kind -> [[frequency Hz, length ms], ...]
const CHIRPS := {
	"tap": [[880.0, 40.0]],
	"green": [[784.0, 80.0], [523.25, 110.0]],
	"yellow": [[660.0, 90.0], [880.0, 90.0], [660.0, 90.0]],
	"red": [[988.0, 70.0], [622.25, 70.0], [988.0, 70.0], [622.25, 70.0]],
}

static var instance: UiAudio
static var played: Array[String] = []
static var haptic_calls := 0
static var platform_feature := "android"
static var _streams := {}

var _player: AudioStreamPlayer


static func reset_log() -> void:
	played.clear()
	haptic_calls = 0


## Whether a chirp would be heard now.
static func audible() -> bool:
	return not UiSettings.muted and UiSettings.master_volume > 0.0


static func touch() -> void:
	haptic()
	_dispatch("tap")


static func alert(level: String) -> void:
	if CHIRPS.has(level):
		_dispatch(level)


static func haptic_available() -> bool:
	return OS.has_feature(platform_feature)


static func haptic() -> void:
	if haptic_available():
		haptic_calls += 1
		Input.vibrate_handheld(HAPTIC_MS)


static func _dispatch(kind: String) -> void:
	if not audible():
		return
	played.append(kind)
	if played.size() > PLAYED_MAX:
		played.remove_at(0)
	if instance != null and is_instance_valid(instance):
		instance._play(kind)


static func ensure_buses() -> void:
	if AudioServer.get_bus_index(BUS_UI) == -1:
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, BUS_UI)
		AudioServer.set_bus_send(idx, BUS_MASTER)
	apply_settings()


## Master volume and mute from UiSettings onto the Master bus.
static func apply_settings() -> void:
	var m := AudioServer.get_bus_index(BUS_MASTER)
	if m < 0:
		return
	AudioServer.set_bus_volume_db(m, linear_to_db(maxf(UiSettings.master_volume, 0.0001)))
	AudioServer.set_bus_mute(m, UiSettings.muted)


## 16-bit mono stream of the notes of `kind`.
static func stream_for(kind: String) -> AudioStreamWAV:
	if _streams.has(kind):
		return _streams[kind]
	var data := PackedByteArray()
	for note: Array in CHIRPS.get(kind, []):
		var hz: float = note[0]
		var n := int(MIX_RATE * float(note[1]) / 1000.0)
		var att := maxf(1.0, MIX_RATE * ATTACK_MS / 1000.0)
		var start := data.size()
		data.resize(start + n * 2)
		for i in n:
			var env := minf(1.0, float(i) / att) * exp(-DECAY * float(i) / float(n))
			var v := sin(TAU * hz * float(i) / MIX_RATE) * env * PEAK
			data.encode_s16(start + i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = MIX_RATE
	s.stereo = false
	s.data = data
	_streams[kind] = s
	return s


func _ready() -> void:
	ensure_buses()
	_player = AudioStreamPlayer.new()
	_player.bus = BUS_UI
	add_child(_player)
	instance = self
	UiSettings.bus.changed.connect(_on_setting)


func _exit_tree() -> void:
	if instance == self:
		instance = null
	if UiSettings.bus.changed.is_connected(_on_setting):
		UiSettings.bus.changed.disconnect(_on_setting)


func _on_setting(_key: String) -> void:
	apply_settings()


func _play(kind: String) -> void:
	if _player == null:
		return
	_player.stream = stream_for(kind)
	_player.play()
