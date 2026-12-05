class_name CommsSystem
extends ShipSystem
## Subspace communications, medium power (D-COMM-001): 20 transceiver nodes with a total maximum load of 143 MW (manual
## 8.3, book p96). The manual gives a maximum, not a duty, so the consumer comms_medium draws that maximum times a share
## that depends on the mode (estimate D-COMM-003, ship file systems.comms.mode_share): busy at alert, almost idle in
## Reduced Power. Shed priority 7 in every mode profile (systems.modes.priorities). Holds no state of its own.

const ID := "comms_medium"


func update(_snap: Dictionary) -> void:
	var shares: Dictionary = rt.tune("comms", "mode_share")
	var share := float(shares.get(rt.modes.mode, 1.0))
	rt.set_demand(ID, float(rt.def(ID)["demand"]) * share)
