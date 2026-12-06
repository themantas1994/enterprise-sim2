class_name StripUtil
extends RefCounted
## Safe readers shared by the Phase 9 strip models (deflector, weapons, pods): a missing or mistyped key gives the default, never an error.
## Pure static functions; no nodes.

const DEAD_STATES := ["cut", "destroyed"]


static func dict(v: Variant) -> Dictionary:
	return v if typeof(v) == TYPE_DICTIONARY else {}


static func num(v: Variant, fallback: float = 0.0) -> float:
	return float(v) if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT else fallback


static func flag(v: Variant, fallback: bool = false) -> bool:
	return bool(v) if typeof(v) == TYPE_BOOL else fallback


static func text(v: Variant, fallback: String = "") -> String:
	return str(v) if typeof(v) == TYPE_STRING else fallback


## The host's current snapshot, {} without a host.
static func snap_of(host: Node) -> Dictionary:
	return host.snapshot if host != null else {}


## `snap.ship.<name>` (ADR 0003 section 2).
static func section(snap: Dictionary, name: String) -> Dictionary:
	return dict(dict(snap.get("ship", {})).get(name, {}))


static func comp(snap: Dictionary, id: String) -> Dictionary:
	return dict(dict(snap.get("components", {})).get(id, {}))


## A component that is gone: state cut or destroyed, or no integrity left. An absent component is not dead (nothing known).
static func dead(c: Dictionary) -> bool:
	if c.is_empty():
		return false
	return DEAD_STATES.has(text(c.get("state", ""))) or num(c.get("integrity", 100.0), 100.0) <= 0.0
