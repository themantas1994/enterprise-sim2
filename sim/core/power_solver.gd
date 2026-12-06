class_name PowerSolver
extends RefCounted
## Priority power solver. One call per tick; writes power and load into the component dictionaries.
##
## Convention: consumer priority is an integer, LOWER NUMBER = MORE IMPORTANT. Consumers are served in
## ascending (priority, array order); when supply is short the highest numbers are shed first and the
## consumer at the boundary receives partial service.
## Method (greedy, deterministic):
##   1. Producers offer their capacity (output setting * efficiency; reactors only while online or overload).
##      Stores offer min(max_discharge * efficiency, charge / dt) but only as a second tier.
##   2. Each consumer, in priority order, repeatedly takes the nearest (fewest conduits, ties by conduit
##      array order) source with supply left over a path of conduits that still have capacity, first from
##      producers, then from stores. Along a path, conduit i carries delivered / prod(1 - loss) of the
##      conduits from i to the end, which must fit its remaining capacity (capacity * efficiency).
##      Cut or destroyed conduits are never used, so flow reroutes over what is left. The greedy choice is
##      not a global optimum (it can strand capacity on topologies with shared bottlenecks); it is stable
##      and documented, which is what the tests rely on.
##   3. Stores that did not discharge then charge from leftover producer supply, up to max_charge and room.
## Per-component output: power = power drawn from a producer, signed store flow (+ discharge, - charge),
## power entering a conduit, power delivered to a consumer. load = power / rated (0 when rated is 0).
## Nodes with integrity 0, and reactors in breach or ejected, never carry power (not as source, relay or sink).
## A consumer sets reachable = false when no usable conduit path leads to any present source node.

const TOL := 1e-9


static func producer_capacity(c: Dictionary) -> float:
	if c["integrity"] <= 0.0:
		return 0.0
	if c["reactor"] and not ReactorFsm.provides_power(c):
		return 0.0
	return c["output_limit"] * c["efficiency"]


static func _conduit_usable(c: Dictionary) -> bool:
	return not c["cut"] and c["integrity"] > 0.0 and c["capacity"] * c["efficiency"] > TOL


static func _node_ok(comps: Dictionary, id: String) -> bool:
	var n: Dictionary = comps[id]
	if n["integrity"] <= 0.0:
		return false
	return not (n["kind"] == "producer" and n["reactor"] and not ReactorFsm.present(n))


## `cache` is the caller's own dictionary for the fixed shape of the grid (node indices, conduit ends); a Sim keeps one for its life
## because ids, kinds and conduit ends never change after loading. Without one the shape is rebuilt on every call (same result).
static func solve(comps: Dictionary, order: Array, dt: float, cache: Dictionary = {}) -> void:
	var topo := _topology(comps, order, cache)
	var names: Array = topo["names"]
	var cfrom: PackedInt32Array = topo["from"]  # node index -> from end index (conduits), -1 otherwise
	var cto: PackedInt32Array = topo["to"]
	var n := names.size()
	# everything below is indexed by node index (the position in `order`); 0.0 means "not a member"
	# NOTE: the five mutable pools are plain Arrays on purpose: GDScript passes Packed*Arrays to functions by value, so
	# _pull would update copies. Plain Arrays are shared by reference.
	var producers: Array = []  # remaining capacity
	var stores: Array = []  # remaining discharge power
	var rem_cap: Array = []
	var flow_in: Array = []
	var drawn: Array = []
	var present := PackedByteArray()  # source nodes that physically exist (read only after filling)
	for pool: Array in [producers, stores, rem_cap, flow_in, drawn]:
		pool.resize(n)
		pool.fill(0.0)
	present.resize(n)
	var producer_list := PackedInt32Array()  # members of `producers`, for the "any supply left" test
	var store_list := PackedInt32Array()  # members of `stores`
	var adj: Array = []  # node index -> Array of conduit node indices (array order), null when none
	adj.resize(n)
	var store_ids: Array[int] = []
	var consumer_keys: Array = []
	var conduit_ids: Array[int] = []
	for i in n:
		var c: Dictionary = comps[names[i]]
		c["power"] = 0.0
		c["load"] = 0.0
		match c["kind"]:
			"producer":
				var cap := producer_capacity(c)
				if cap > TOL:
					producers[i] = cap
					producer_list.append(i)
				if c["integrity"] > 0.0 and (not c["reactor"] or ReactorFsm.present(c)):
					present[i] = 1
			"store":
				store_ids.append(i)
				if c["integrity"] > 0.0:
					present[i] = 1
					var d := minf(c["max_discharge"] * c["efficiency"], c["charge"] / dt)
					if d > TOL:
						stores[i] = d
						store_list.append(i)
			"conduit":
				conduit_ids.append(i)
			"consumer":
				consumer_keys.append([c["priority"], consumer_keys.size(), i])
	# A node whose integrity is 0, or a reactor in breach or ejected, is not part of any path: it cannot be a
	# source, a relay or a sink, so conduits touching it carry nothing.
	for i: int in conduit_ids:
		var c: Dictionary = comps[names[i]]
		if not _conduit_usable(c) or not _node_ok(comps, c["from"]) or not _node_ok(comps, c["to"]):
			continue
		rem_cap[i] = c["capacity"] * c["efficiency"]
		if adj[cfrom[i]] == null:
			adj[cfrom[i]] = []  # a plain Array: appending to a Packed*Array fetched from an Array would change a copy
		(adj[cfrom[i]] as Array).append(i)
		if adj[cto[i]] == null:
			adj[cto[i]] = []
		(adj[cto[i]] as Array).append(i)
	consumer_keys.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	for key: Array in consumer_keys:
		var i: int = key[2]
		var c: Dictionary = comps[names[i]]
		var want := 0.0
		if c["integrity"] > 0.0:
			want = c["demand"] * c["allocation"]
		var got := 0.0
		if want > TOL:
			got = _pull(i, want, producers, producer_list, adj, cfrom, cto, comps, names, rem_cap, flow_in, drawn, topo)
			if want - got > TOL:
				got += _pull(i, want - got, stores, store_list, adj, cfrom, cto, comps, names, rem_cap, flow_in, drawn, topo)
		c["power"] = got
		c["reachable"] = true
		if want - got > TOL:
			c["reachable"] = _reaches_source(i, present, adj, cfrom, cto, topo)
	for i: int in store_ids:
		var c: Dictionary = comps[names[i]]
		if c["integrity"] <= 0.0:
			continue
		if drawn[i] > 0.0:
			c["power"] = drawn[i]
			c["charge"] = maxf(0.0, c["charge"] - drawn[i] * dt)
			continue
		var room: float = (c["capacity"] - c["charge"]) / dt
		var want := minf(room, c["max_charge"] * c["efficiency"])
		if want > TOL:
			var got := _pull(i, want, producers, producer_list, adj, cfrom, cto, comps, names, rem_cap, flow_in, drawn, topo)
			c["charge"] = minf(c["capacity"], c["charge"] + got * dt)
			c["power"] = -got
	for i in n:
		var c: Dictionary = comps[names[i]]
		match c["kind"]:
			"producer":
				c["power"] = drawn[i]
			"conduit":
				c["power"] = flow_in[i]
		if c["kind"] != "consumer" and c["kind"] != "junction" and c["rated"] > TOL:
			c["load"] = absf(c["power"]) / c["rated"]


## Node indices (position in `order`) and the conduit ends as indices; built once per grid and kept in `cache`.
static func _topology(comps: Dictionary, order: Array, cache: Dictionary) -> Dictionary:
	var n := order.size()
	if cache.get("n", -1) == n and n > 0 and cache["names"][0] == order[0] and cache["names"][n - 1] == order[n - 1]:
		return cache
	var nid := {}
	for i in n:
		nid[order[i]] = i
	var from := PackedInt32Array()
	var to := PackedInt32Array()
	from.resize(n)
	to.resize(n)
	from.fill(-1)
	to.fill(-1)
	for i in n:
		var c: Dictionary = comps[order[i]]
		if c["kind"] == "conduit":
			from[i] = nid[c["from"]]
			to[i] = nid[c["to"]]
	cache["n"] = n
	cache["names"] = order.duplicate()
	cache["from"] = from
	cache["to"] = to
	# BFS scratch buffers (plain Arrays, shared by reference): `via` is -2 and `seen` 0 between searches, a search resets only what it visited
	var via: Array = []
	var seen: Array = []
	var prev: Array = []
	var queue: Array = []
	via.resize(n)
	via.fill(-2)
	seen.resize(n)
	seen.fill(0)
	prev.resize(n)
	queue.resize(n)
	cache["via"] = via
	cache["seen"] = seen
	cache["prev"] = prev
	cache["queue"] = queue
	return cache


## Moves up to `need` delivered power to node `start` from the sources in `pool` (`members`: the nodes with supply when it was
## filled). Returns the amount delivered.
static func _pull(start: int, need: float, pool: Array, members: PackedInt32Array, adj: Array, cfrom: PackedInt32Array, cto: PackedInt32Array, comps: Dictionary, names: Array, rem_cap: Array, flow_in: Array, drawn: Array, topo: Dictionary) -> float:
	var got := 0.0
	var guard := 0
	while need - got > TOL and guard < 256:
		guard += 1
		if not _has_other_supply(start, pool, members):
			break  # nothing left to find: the search below would walk the whole graph and return []
		var found := _find_path(start, pool, adj, cfrom, cto, rem_cap, topo)
		if found.is_empty():
			break
		var src: int = found[0]
		var path: Array = found[1]
		var k := path.size()
		var surv: Array[float] = []
		surv.resize(k + 1)
		surv[k] = 1.0
		for i in range(k - 1, -1, -1):
			surv[i] = surv[i + 1] * (1.0 - comps[names[path[i]]]["loss"])
		var d := minf(need - got, pool[src] * surv[0])
		for i in k:
			d = minf(d, rem_cap[path[i]] * surv[i])
		if d <= TOL:
			break
		for i in k:
			var cid: int = path[i]
			var entering := d / surv[i]
			rem_cap[cid] -= entering
			flow_in[cid] += entering
		var draw := d / surv[0]
		pool[src] -= draw
		drawn[src] += draw
		got += d
	return got


## True when some source other than `start` still has supply (the condition under which _find_path can succeed).
static func _has_other_supply(start: int, pool: Array, members: PackedInt32Array) -> bool:
	for i: int in members:
		if i != start and pool[i] > TOL:
			return true
	return false


## Breadth-first search from `start` over conduits with spare capacity to the nearest node in `pool` with supply left.
## Returns [source index, conduit indices in flow order (source to start)] or [].
static func _find_path(start: int, pool: Array, adj: Array, cfrom: PackedInt32Array, cto: PackedInt32Array, rem_cap: Array, topo: Dictionary) -> Array:
	var via: Array = topo["via"]  # conduit used to reach a node; -2 not reached yet, -1 the start
	var prev: Array = topo["prev"]
	var queue: Array = topo["queue"]
	via[start] = -1
	queue[0] = start
	var head := 0
	var tail := 1
	var result: Array = []
	while head < tail:
		var node: int = queue[head]
		head += 1
		if node != start and pool[node] > TOL:
			var path: Array = []
			var cur := node
			while cur != start:
				path.append(via[cur])
				cur = prev[cur]
			result = [node, path]
			break
		var edges: Variant = adj[node]
		if edges == null:
			continue
		for cid: int in (edges as Array):
			if rem_cap[cid] <= TOL:
				continue
			var other: int = cto[cid] if cfrom[cid] == node else cfrom[cid]
			if via[other] != -2:
				continue
			via[other] = cid
			prev[other] = node
			queue[tail] = other
			tail += 1
	for i in tail:
		via[queue[i]] = -2
	return result


static func _reaches_source(start: int, present: PackedByteArray, adj: Array, cfrom: PackedInt32Array, cto: PackedInt32Array, topo: Dictionary) -> bool:
	var seen: Array = topo["seen"]
	var queue: Array = topo["queue"]
	seen[start] = 1
	queue[0] = start
	var head := 0
	var tail := 1
	var found := false
	while head < tail:
		var node: int = queue[head]
		head += 1
		if node != start and present[node] == 1:
			found = true
			break
		var edges: Variant = adj[node]
		if edges == null:
			continue
		for cid: int in (edges as Array):
			var other: int = cto[cid] if cfrom[cid] == node else cfrom[cid]
			if seen[other] == 1:
				continue
			seen[other] = 1
			queue[tail] = other
			tail += 1
	for i in tail:
		seen[queue[i]] = 0
	return found
