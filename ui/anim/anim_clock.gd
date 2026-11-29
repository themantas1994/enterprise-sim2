class_name AnimClock
extends RefCounted
## The one animation phase accumulator of the Phase 8 displays (ADR 0005). `phase` runs 0.0 up to (not including) 1.0 once per
## LOOP_SECONDS. It is frozen under reduced motion and while `hold` is set (tests and screenshots); views also stop calling
## `advance` while hidden. Shaders take `phase` as a uniform set from script, never from TIME. LOOP_SECONDS: ledger row D-ANIM-001.

const LOOP_SECONDS := 2.4

var phase := 0.0
var hold := false


func is_moving() -> bool:
	return not hold and not UiSettings.reduced_motion


func advance(delta: float) -> void:
	if not is_moving() or delta <= 0.0:
		return
	set_phase(phase + delta / LOOP_SECONDS)


func set_phase(p: float) -> void:
	var v := fposmod(p, 1.0)
	phase = 0.0 if v >= 1.0 else v
