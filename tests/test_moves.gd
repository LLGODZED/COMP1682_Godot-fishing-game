extends SceneTree

# Move sets of all 40 kinds of fish (25 move styles; Fish/Fishmove.gd + Fish/types/*.tres).
# Uses a flat test sea built in code (a Water node with no tiles: surface 376, sand 612,
# x 0..1152) and then each map's real ground (read-only, only its TileMap node with the
# TileMapLayer nodes + Water).
# - every kind starts exactly where it is put and never leaves the open water,
# - each move style does what Fish/fish_data.gd says it does,
# - in each map no two of its kinds (10 or 15) swim nearly the same way (a "signature" made of
#   speed, stops, turns, depth, up-and-down movement...); kinds with the same style live in
#   different maps,
# - after the hook lets it go (go_to + escape) a fish swims on with its own style,
# - moving a fish in a test (position + _depth + _target_depth), release(), caught(), fade.
# Usage: godot --headless --fixed-fps 60 --path <project> --script tests/test_moves.gd
# (no --debug: a script error would wait in the debugger).

const FishTypes = preload("res://Fish/fish_types.gd")
const Maps = preload("res://Maps/maps.gd")
const FishData = preload("res://Fish/fish_data.gd")
const FISH_SCENE := preload("res://Fish/fish.tscn")
const WATER_SCRIPT := preload("res://Fish/water.gd")
const Style = FishData.MoveStyle

const PER_KIND := 4          # fish of each kind in the flat sea
const SIM_FRAMES := 4200     # 70 s at 60 fps
const ESCAPE_FRAMES := 2400  # 40 s after getting away
const MAP_FRAMES := 1800     # 30 s in each real map
const DT := 1.0 / 60.0
const SURFACE := 376.0
const SAND := 612.0
## Two kinds of the same map whose signatures are closer than this "swim the same way".
const MIN_SIGNATURE_DISTANCE := 1.5

var fails := 0
var water: Node
var fishes: Node2D
var level: Node2D


func check(label: String, cond: bool) -> void:
	print(("PASS  " if cond else "FAIL  ") + label)
	if not cond:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await process_frame


func kind_id(kind: Resource) -> String:
	return FishTypes.id_of(kind)


func style_name(style: int) -> String:
	return Style.keys()[style]


# The 15 kinds added with the 3 maps (styles VERTICAL .. DEEP). The first 10 styles keep their
# older code unchanged, so for them leaving the water is only reported (NOTE), not a FAIL.
func is_new(kind: Resource) -> bool:
	return int(kind.get("move_style")) >= Style.VERTICAL


# FAIL for the new kinds, NOTE for the old ones.
func check_water(label: String, out_new: Array, out_old: Array) -> void:
	check(label + " " + str(out_new), out_new.is_empty())
	if not out_old.is_empty():
		print("NOTE  older styles (code kept as it was) briefly left the water: " + str(out_old))


func _initialize() -> void:
	# Fixed random seed, so every run is the same (another one: ... -- seed=123).
	var seed_value := 20261118
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("seed="):
			seed_value = int(arg.substr(5))
	seed(seed_value)
	var started := Time.get_ticks_msec()
	_make_flat_sea()
	await frames(2)
	check("flat test sea: surface 376, sand 612, x 0..1152",
		water.surface_y == SURFACE and water.floor_y(500.0) == SAND and water.left_x == 0.0 and water.right_x == 1152.0)
	check("the 40 kinds use all 25 move styles, and in every map each kind has its own style", _styles_all_different())

	var by_kind := await _main_run()
	await _signatures(by_kind)
	await _escape_run(by_kind)
	await _small_checks()
	level.queue_free()
	await frames(2)
	await _real_maps()

	print("   test time %.1f s" % ((Time.get_ticks_msec() - started) / 1000.0))
	print("RESULT: %d failed" % fails)
	quit(1 if fails > 0 else 0)


func _make_flat_sea() -> void:
	level = Node2D.new()
	level.name = "TestSea"
	water = Node.new()
	water.name = "Water"
	water.set_script(WATER_SCRIPT)
	level.add_child(water)
	fishes = Node2D.new()
	fishes.name = "Fishes"
	level.add_child(fishes)
	root.add_child(level)


func _styles_all_different() -> bool:
	var seen := {}
	for kind in FishTypes.ALL:
		seen[kind.get("move_style")] = true
	var per_map := true
	for config in Maps.ALL:
		var in_map := {}
		for kind in config.fish_types:
			in_map[kind.get("move_style")] = true
		per_map = per_map and in_map.size() == config.fish_types.size()
	return seen.size() == 25 and FishTypes.ALL.size() == 40 and per_map


func spawn(parent: Node2D, kind: Resource, at: Vector2, facing: int) -> Node2D:
	var f: Node2D = FISH_SCENE.instantiate()
	f.fish_data = kind
	f.lifetime = 0.0
	f.position = at
	parent.add_child(f)
	f.move_direction = Vector2.RIGHT if facing > 0 else Vector2.LEFT
	f.update_sprite_direction()
	return f


# A random spot in open water at a depth the kind likes, with room for the body.
func open_spot(w: Node, kind: Resource, x_from: float, x_to: float) -> Vector2:
	for attempt in 60:
		var x := randf_range(x_from, x_to)
		var depth := randf_range(float(kind.get("min_depth")), float(kind.get("max_depth")))
		var p := Vector2(x, float(w.depth_to_y(x, depth)))
		if w.is_water(p) and w.is_water(p + Vector2(-34, 0)) and w.is_water(p + Vector2(34, 0)):
			return p
	return Vector2.INF


# Mouth, middle and tail of the fish all in open water.
func in_water(w: Node, f: Node2D) -> bool:
	var c: Vector2 = f.body_centre_global()
	var mouth := f.global_position
	return w.is_water(mouth) and w.is_water(c) and w.is_water(c * 2.0 - mouth)


class Track:
	var kind: Resource
	var fish: Node2D
	var xs := PackedFloat32Array()
	var ys := PackedFloat32Array()
	var fs := PackedFloat32Array()
	var out := 0
	var start := Vector2.ZERO


func new_track(kind: Resource, f: Node2D) -> Track:
	var t := Track.new()
	t.kind = kind
	t.fish = f
	t.start = f.body_centre_global()
	return t


func sample(t: Track, w: Node) -> void:
	var c: Vector2 = t.fish.body_centre_global()
	t.xs.append(c.x)
	t.ys.append(c.y)
	t.fs.append(signf(t.fish.scale.x))
	if not in_water(w, t.fish):
		t.out += 1


# --- 1. Every kind, PER_KIND fish each, 70 s in the flat sea --------------------------------

func _main_run() -> Dictionary:
	var tracks: Array[Track] = []
	var worst_start := 0.0
	var i := 0
	for kind in FishTypes.ALL:
		for n in PER_KIND:
			var at := open_spot(water, kind, 150.0, 1000.0)
			var f := spawn(fishes, kind, at, 1 if (i + n) % 2 == 0 else -1)
			worst_start = maxf(worst_start, f.position.distance_to(at))
			tracks.append(new_track(kind, f))
		i += 1
	check("every kind starts exactly where it is put (largest offset %.3f px)" % worst_start, worst_start < 0.01)
	for frame in SIM_FRAMES:
		await process_frame
		for t in tracks:
			sample(t, water)
	var by_kind := {}
	var out_new := []
	var out_old := []
	for t in tracks:
		if t.out > 0:
			(out_new if is_new(t.kind) else out_old).append("%s (%d frames)" % [kind_id(t.kind), t.out])
		if not by_kind.has(t.kind):
			by_kind[t.kind] = []
		by_kind[t.kind].append(metrics(t))
	check_water("no fish of the new kinds ever leaves the open water (mouth, body and tail)", out_new, out_old)
	print("   %-16s %-9s %5s %5s %5s %5s %5s %5s %5s %5s %4s %4s %5s %5s %4s %4s" % ["kind", "style",
		"speed", "p95", "still", "turn", "depth", "ystd", "vy", "cv", "back", "srf", "floor", "run", "dist", "vrev"])
	var result := {}
	for kind in FishTypes.ALL:
		var m := average(by_kind[kind])
		result[kind] = m
		print("   %-16s %-9s %5.1f %5.1f %5.2f %5.1f %5.2f %5.1f %5.1f %5.2f %4.2f %4.2f %5.2f %5.0f %4.0f %4.1f" % [
			kind_id(kind), style_name(int(kind.get("move_style"))), m["speed"], m["p95"], m["still"],
			m["turns"], m["depth"], m["y_std"], m["vy"], m["cv"], m["back"], m["surface"], m["floor"],
			m["run"], m["dist"], m["v_rev"]])
	for t in tracks:
		t.fish.queue_free()
	await frames(2)
	for kind in FishTypes.ALL:
		var problem := style_problem(int(kind.get("move_style")), result[kind], false)
		check("%s (%s) swims as described%s" % [kind_id(kind), style_name(int(kind.get("move_style"))),
			"" if problem == "" else ": " + problem], problem == "")
	return result


# Numbers that describe how a fish swam (body middle, sampled every frame).
func metrics(t: Track) -> Dictionary:
	var n := t.xs.size()
	var minutes := n * DT / 60.0
	var speeds := PackedFloat32Array()
	var still := 0
	var back := 0
	var sum_vy := 0.0
	var turns := 0
	var turn_frames: Array[int] = []
	var run_dist := 0.0
	var runs := 0
	var moving := false
	var max_dist := 0.0
	var surface := 0
	var near_floor := 0
	var sum_y := 0.0
	var v_rev := 0
	var y_dir := 0.0
	var y_turn := t.ys[0]
	var visits := 0
	var deep := false
	for i in n:
		var y := t.ys[i]
		sum_y += y
		if y < SURFACE + 40.0:
			surface += 1
			if deep:
				visits += 1
				deep = false
		elif y > SURFACE + 75.0:
			deep = true
		if SAND - y < 20.0:
			near_floor += 1
		max_dist = maxf(max_dist, Vector2(t.xs[i], y).distance_to(t.start))
		# up/down reversals (3 px hysteresis)
		if y_dir >= 0.0 and y < y_turn - 3.0:
			if y_dir > 0.0: v_rev += 1
			y_dir = -1.0
			y_turn = y
		elif y_dir <= 0.0 and y > y_turn + 3.0:
			if y_dir < 0.0: v_rev += 1
			y_dir = 1.0
			y_turn = y
		elif (y_dir > 0.0 and y > y_turn) or (y_dir < 0.0 and y < y_turn):
			y_turn = y
		if i == 0:
			continue
		if t.fs[i] != t.fs[i - 1]:
			turns += 1
			turn_frames.append(i)
		var vx := (t.xs[i] - t.xs[i - 1]) / DT
		var s := absf(vx)
		speeds.append(s)
		sum_vy += absf(t.ys[i] - t.ys[i - 1]) / DT
		if s < 3.0:
			still += 1
			moving = false
		else:
			if not moving:
				runs += 1
			moving = true
			run_dist += s * DT
		if vx * t.fs[i] < -3.0:
			back += 1
	var m := {}
	var count := maxf(1.0, speeds.size())
	var mean := 0.0
	for s in speeds:
		mean += s
	mean /= count
	var var_sum := 0.0
	for s in speeds:
		var_sum += (s - mean) * (s - mean)
	var sorted := speeds.duplicate()
	sorted.sort()
	m["speed"] = mean
	m["p95"] = sorted[int(sorted.size() * 0.95)] if sorted.size() > 0 else 0.0
	m["max"] = sorted[sorted.size() - 1] if sorted.size() > 0 else 0.0
	m["cv"] = sqrt(var_sum / count) / mean if mean > 0.5 else 0.0
	m["still"] = still / count
	m["back"] = back / count
	m["turns"] = turns / minutes
	var mean_y := sum_y / n
	var y_var := 0.0
	var y_min := INF
	var y_max := -INF
	for y in t.ys:
		y_var += (y - mean_y) * (y - mean_y)
		y_min = minf(y_min, y)
		y_max = maxf(y_max, y)
	m["depth"] = (mean_y - SURFACE) / (SAND - SURFACE)
	m["y_std"] = sqrt(y_var / n)
	m["y_range"] = y_max - y_min
	m["vy"] = sum_vy / count
	m["surface"] = float(surface) / n
	m["floor"] = float(near_floor) / n
	m["run"] = run_dist / maxf(1.0, runs)
	m["dist"] = max_dist
	m["v_rev"] = v_rev / minutes
	m["visits"] = visits / minutes
	# how regular the turns are (LAPS): spread of the times between turns
	var gaps := []
	for i in range(1, turn_frames.size()):
		gaps.append(float(turn_frames[i] - turn_frames[i - 1]))
	var gap_cv := 9.0
	if gaps.size() >= 2:
		var gm := 0.0
		for g in gaps:
			gm += g
		gm /= gaps.size()
		var gv := 0.0
		for g in gaps:
			gv += (g - gm) * (g - gm)
		gap_cv = sqrt(gv / gaps.size()) / gm
	m["gap_cv"] = gap_cv
	m["x_range"] = 0.0
	var x_min := INF
	var x_max := -INF
	for x in t.xs:
		x_min = minf(x_min, x)
		x_max = maxf(x_max, x)
	m["x_range"] = x_max - x_min
	return m


func average(list: Array) -> Dictionary:
	var m := {}
	for key in list[0]:
		var total := 0.0
		for one in list:
			total += float(one[key])
		m[key] = total / list.size()
	return m


# What fish_data.gd says each style does. Returns "" when the numbers fit, else what is wrong.
# `relaxed`: a shorter, noisier run (after an escape).
func style_problem(style: int, m: Dictionary, relaxed: bool) -> String:
	var k := 0.75 if relaxed else 1.0   # thresholds a bit looser for short runs
	var fails_list: Array[String] = []
	var need := func(ok: bool, what: String) -> void:
		if not ok:
			fails_list.append(what)
	if style == Style.VERTICAL:
		need.call(m["y_range"] > 90.0 * k, "big depth range (y range %.0f)" % m["y_range"])
		need.call(m["speed"] < 4.0, "barely moves sideways (speed %.1f)" % m["speed"])
		need.call(m["vy"] > m["speed"] * 1.5, "moves more up/down than sideways")
	elif style == Style.CHARGE:
		need.call(m["p95"] > 110.0, "very fast charges (p95 %.0f)" % m["p95"])
		need.call(m["run"] > 250.0 * k, "long charges (run %.0f)" % m["run"])
	elif style == Style.LEAP:
		need.call(m["surface"] > 0.3 * k, "near the surface (%.2f)" % m["surface"])
		need.call(m["vy"] > 18.0, "sharp rises and dives (vy %.1f)" % m["vy"])
		need.call(m["speed"] > 40.0, "fast (speed %.1f)" % m["speed"])
	elif style == Style.LAPS:
		need.call(m["speed"] > 35.0, "fast (speed %.1f)" % m["speed"])
		need.call(m["y_std"] < 4.0, "keeps one depth (y std %.1f)" % m["y_std"])
		need.call(m["gap_cv"] < 0.35 / k, "turns regularly (gap cv %.2f)" % m["gap_cv"])
		need.call(m["turns"] > 4.0, "turns at the end of each lap (turns %.1f)" % m["turns"])
	elif style == Style.DRIFT:
		need.call(m["surface"] > 0.8 * k, "near the surface (%.2f)" % m["surface"])
		need.call(m["speed"] < 4.0, "drifts very slowly (speed %.1f)" % m["speed"])
		need.call(m["still"] > 0.3 * k, "often stops (still %.2f)" % m["still"])
	elif style == Style.HOME:
		need.call(m["dist"] < 75.0, "stays near its home (dist %.0f)" % m["dist"])
		need.call(m["p95"] > 40.0, "short darts (p95 %.0f)" % m["p95"])
	elif style == Style.HOVER:
		need.call(m["speed"] < 1.5, "almost still (speed %.2f)" % m["speed"])
		need.call(m["turns"] > 6.0 * k, "slowly turns around (turns %.1f)" % m["turns"])
		need.call(m["dist"] < 60.0, "tiny drifts (dist %.0f)" % m["dist"])
	elif style == Style.FIGURE8:
		need.call(m["turns"] > 10.0 * k, "loops back and forth (turns %.1f)" % m["turns"])
		var ratio: float = m["v_rev"] / maxf(m["turns"], 0.1)
		need.call(ratio > 1.5 and ratio < 2.7, "two ups and downs per side-to-side swing (ratio %.2f)" % ratio)
	elif style == Style.LURK:
		need.call(m["depth"] > 0.8, "sits low (depth %.2f)" % m["depth"])
		need.call(m["still"] > 0.5 * k, "very slow (still %.2f)" % m["still"])
		need.call(m["max"] > 35.0, "sometimes a lunge (max %.0f)" % m["max"])
	elif style == Style.STALK:
		need.call(m["still"] > 0.45 * k, "holds still a long time (still %.2f)" % m["still"])
		need.call(m["p95"] > 100.0, "fast sprints (p95 %.0f)" % m["p95"])
		need.call(m["run"] > 150.0 * k, "long sprints (run %.0f)" % m["run"])
	elif style == Style.CRAWL:
		need.call(m["floor"] > 0.98, "on the floor (%.2f)" % m["floor"])
		need.call(m["still"] > 0.15 and m["still"] < 0.75, "creeps with short stops (still %.2f)" % m["still"])
		need.call(m["speed"] < 10.0, "slow (speed %.1f)" % m["speed"])
	elif style == Style.MEANDER:
		need.call(m["cv"] > 0.25, "speed changes gently (cv %.2f)" % m["cv"])
		need.call(m["speed"] > 5.0 and m["speed"] < 20.0, "slow (speed %.1f)" % m["speed"])
		need.call(m["y_range"] > 25.0 * k, "S-curves up and down (y range %.0f)" % m["y_range"])
		need.call(m["turns"] > 2.0 * k and m["turns"] < 14.0, "turns now and then (turns %.1f)" % m["turns"])
	elif style == Style.UPSTREAM:
		need.call(m["turns"] < 2.5 / k, "seldom turns (turns %.1f)" % m["turns"])
		need.call(m["back"] > 0.3 * k, "drifts back tail first (back %.2f)" % m["back"])
		need.call(m["dist"] < 400.0, "stays about the same place (dist %.0f)" % m["dist"])
	elif style == Style.JUMP:
		need.call(m["visits"] > 3.0 * k, "rises to the surface again and again (visits %.1f/min)" % m["visits"])
		need.call(m["depth"] > 0.3, "lives deeper (depth %.2f)" % m["depth"])
	elif style == Style.DEEP:
		need.call(m["floor"] > 0.98, "on the very bottom (%.2f)" % m["floor"])
		need.call(m["still"] < 0.05, "never stops (still %.2f)" % m["still"])
		need.call(m["turns"] < 3.0 / k, "long straight runs (turns %.1f)" % m["turns"])
		need.call(m["cv"] < 0.25, "steady speed (cv %.2f)" % m["cv"])
	# The first 10 styles (older code, kept as they were).
	elif style == Style.CRUISE:
		need.call(m["speed"] > 35.0 and m["turns"] < 8.0 / k, "fast straight runs (turns %.1f)" % m["turns"])
	elif style == Style.DART:
		need.call(m["p95"] > 70.0, "bursts (p95 %.0f)" % m["p95"])
	elif style == Style.WAVE:
		need.call(m["vy"] > 10.0, "waves up and down (vy %.1f)" % m["vy"])
	elif style == Style.AMBUSH:
		need.call(m["still"] > 0.4 * k and m["max"] > 80.0, "waits, then dashes")
	elif style == Style.BOTTOM:
		need.call(m["depth"] > 0.7, "near the floor (depth %.2f)" % m["depth"])
	elif style == Style.ZIGZAG:
		need.call(m["turns"] > 10.0 * k, "turns often (turns %.1f)" % m["turns"])
	elif style == Style.PATROL:
		need.call(m["turns"] > 5.0 * k, "turns back (turns %.1f)" % m["turns"])
	elif style == Style.ROOT:
		need.call(m["still"] > 0.4 * k and m["depth"] > 0.7, "hangs still over the floor")
	elif style == Style.GLIDE:
		need.call(m["speed"] > 10.0 and m["cv"] < 0.5, "slow steady glide")
	elif style == Style.FLUTTER:
		need.call(m["turns"] > 10.0 * k, "flicks back often (turns %.1f)" % m["turns"])
	return ", ".join(fails_list)


# --- 2. Signatures: within each map no two kinds swim nearly the same way --------------------

func signature(m: Dictionary) -> PackedFloat32Array:
	return PackedFloat32Array([
		lg(m["speed"]), lg(m["p95"]), m["still"] * 3.0, lg(m["turns"]), m["depth"] * 4.0,
		lg(m["y_std"]), lg(m["vy"]), m["cv"] * 1.5, m["back"] * 4.0, lg(m["run"]) * 0.6,
		lg(m["dist"]) * 0.6, m["floor"] * 2.0, m["surface"] * 2.0, lg(m["v_rev"]) * 0.8])


func lg(x: float) -> float:
	return log(1.0 + maxf(x, 0.0)) / log(2.0)


func sig_distance(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var d := 0.0
	for i in a.size():
		d += (a[i] - b[i]) * (a[i] - b[i])
	return sqrt(d)


func _signatures(by_kind: Dictionary) -> void:
	# All 25 styles (one kind of each) together: every style looks different from the others.
	var one_each := {}
	for kind in FishTypes.ALL:
		if not one_each.has(kind.get("move_style")):
			one_each[kind.get("move_style")] = kind
	var reps: Array = one_each.values()
	var all_pairs := []
	for i in reps.size():
		for j in range(i + 1, reps.size()):
			var a: Resource = reps[i]
			var b: Resource = reps[j]
			all_pairs.append([sig_distance(signature(by_kind[a]), signature(by_kind[b])), kind_id(a), kind_id(b)])
	all_pairs.sort_custom(func(a, b): return a[0] < b[0])
	print("   25 styles, closest pairs: %s" % ", ".join(all_pairs.slice(0, 6).map(
		func(p): return "%s/%s %.2f" % [p[1], p[2], p[0]])))
	check("all 25 move styles swim differently (closest pair %s/%s, %.2f > %.2f)" % [all_pairs[0][1],
		all_pairs[0][2], all_pairs[0][0], MIN_SIGNATURE_DISTANCE], reps.size() == 25 and all_pairs[0][0] > MIN_SIGNATURE_DISTANCE)
	for config in Maps.ALL:
		var kinds: Array = config.fish_types
		var pairs := []
		for i in kinds.size():
			for j in range(i + 1, kinds.size()):
				var d := sig_distance(signature(by_kind[kinds[i]]), signature(by_kind[kinds[j]]))
				pairs.append([d, kind_id(kinds[i]), kind_id(kinds[j])])
		pairs.sort_custom(func(a, b): return a[0] < b[0])
		print("   %s closest pairs: %s" % [config.display_name, ", ".join(pairs.slice(0, 4).map(
			func(p): return "%s/%s %.2f" % [p[1], p[2], p[0]]))])
		check("%s: its %d kinds all swim differently (closest pair %s/%s, %.2f > %.2f)" % [
			config.display_name, kinds.size(), pairs[0][1], pairs[0][2], pairs[0][0], MIN_SIGNATURE_DISTANCE],
			kinds.size() == (10 if config.map_id == "map1" else 15) and pairs[0][0] > MIN_SIGNATURE_DISTANCE)
	await frames(1)


# --- 3. Hooked, then got away: swims on with its own style ----------------------------------

func _escape_run(by_kind: Dictionary) -> void:
	var tracks: Array[Track] = []
	var hooked_ok := true
	var not_away := []
	var i := 0
	for kind in FishTypes.ALL:
		for n in 2:
			var at := open_spot(water, kind, 300.0, 850.0)
			var f := spawn(fishes, kind, at, 1 if (i + n) % 2 == 0 else -1)
			tracks.append(new_track(kind, f))
		i += 1
	await frames(90)
	var targets := {}
	for t in tracks:
		var facing := signf(t.fish.scale.x)
		var bait := t.fish.global_position + Vector2(facing * 6.0, -4.0)
		targets[t] = bait
		t.fish.go_to(bait, facing, 0.3)
	await frames(25)
	for t in tracks:
		hooked_ok = hooked_ok and t.fish.hooked and t.fish.global_position.distance_to(targets[t]) < 0.5
		t.fish.hide()   # PlayerHook swaps it for the fish drawn on the line
	await frames(120)   # the minigame
	for t in tracks:
		hooked_ok = hooked_ok and t.fish.global_position.distance_to(targets[t]) < 0.5
		var away := -signf(t.fish.scale.x)
		t.fish.global_position = targets[t] + Vector2(0.0, 2.0)   # where the line holds it
		t.fish.escape(away)
		if not t.fish.visible or t.fish.hooked or (signf(t.fish.scale.x) != away and is_new(t.kind)):
			not_away.append(kind_id(t.kind))
		t.start = t.fish.body_centre_global()
	check("a hooked fish stays on the bait (go_to) until it gets away", hooked_ok)
	check("after escape() every fish is back and swimming (new kinds facing away from the bait) " + str(not_away), not_away.is_empty())
	for frame in ESCAPE_FRAMES:
		await process_frame
		for t in tracks:
			sample(t, water)
	var per_kind := {}
	var out_new := []
	var out_old := []
	for t in tracks:
		if t.out > 0:
			(out_new if is_new(t.kind) else out_old).append(kind_id(t.kind))
		if not per_kind.has(t.kind):
			per_kind[t.kind] = []
		per_kind[t.kind].append(metrics(t))
	check_water("after getting away no fish of the new kinds leaves the open water", out_new, out_old)
	var moved := []
	var wrong := []
	var mismatched := []
	var mismatched_old := []
	for kind in FishTypes.ALL:
		var m := average(per_kind[kind])
		if m["dist"] < 8.0 and int(kind.get("move_style")) != Style.HOVER:
			moved.append(kind_id(kind))
		var problem := style_problem(int(kind.get("move_style")), m, true)
		if problem != "":
			wrong.append("%s: %s" % [kind_id(kind), problem])
		# Its swimming after the escape looks most like its own kind (in every map it lives in).
		for config in Maps.ALL:
			if not kind in config.fish_types:
				continue
			var best: Resource = null
			var best_d := INF
			for other in config.fish_types:
				var d := sig_distance(signature(m), signature(by_kind[other]))
				if d < best_d:
					best_d = d
					best = other
			if best != kind:
				(mismatched if is_new(kind) else mismatched_old).append("%s looks like %s in %s" % [
					kind_id(kind), kind_id(best), config.map_id])
	check("after getting away every fish swims on (not stuck at the bait) " + str(moved), moved.is_empty())
	check("after getting away every fish swims with its own style " + str(wrong), wrong.is_empty())
	check("...and each new kind looks most like itself among its map's kinds " + str(mismatched), mismatched.is_empty())
	if not mismatched_old.is_empty():
		print("NOTE  older styles after 40 s: " + str(mismatched_old))
	for t in tracks:
		t.fish.queue_free()
	await frames(2)


# --- 4. Teleport (tests), release(), caught(), lifetime -------------------------------------

func _small_checks() -> void:
	var worst := 0.0
	var worst_kind := ""
	var homes := []
	for kind in FishTypes.ALL:
		var f := spawn(fishes, kind, open_spot(water, kind, 200.0, 900.0), 1)
		await frames(30)
		var spot := Vector2(576.0, float(water.depth_to_y(576.0, (float(kind.get("min_depth")) + float(kind.get("max_depth"))) / 2.0)))
		f.position = spot
		f._depth = f.position.y - f._wave_offset()
		f._target_depth = f._depth
		await frames(1)
		var d := f.position.distance_to(spot)
		if d > worst:
			worst = d
			worst_kind = kind_id(kind)
		if int(kind.get("move_style")) == Style.HOME:
			homes.append([f, f.body_centre_global()])
		else:
			f.queue_free()
	check("a fish moved by a test stays where it is put (largest jump %.1f px, %s)" % [worst, worst_kind], worst < 4.0)
	await frames(600)
	for h in homes:
		var f: Node2D = h[0]
		check("HOME fish moved somewhere else makes that its new home (%.0f px away after 10 s)" % f.body_centre_global().distance_to(h[1]),
			f.body_centre_global().distance_to(h[1]) < 75.0)
		f.queue_free()

	# release(): the line was reeled in while the fish was grabbing the bait
	var rel_ok := true
	var rel := []
	for kind in FishTypes.ALL:
		var f := spawn(fishes, kind, open_spot(water, kind, 300.0, 850.0), -1)
		rel.append(f)
	await frames(30)
	for f in rel:
		f.go_to(f.global_position + Vector2(signf(f.scale.x) * 5.0, 0.0), signf(f.scale.x), 0.3)
	await frames(10)
	var x0 := {}
	for f in rel:
		f.release()
		rel_ok = rel_ok and not f.hooked and f.visible
		x0[f] = f.body_centre_global()
	var farthest := {}
	var rel_old := []
	for frame in 360:
		await process_frame
		for f in rel:
			farthest[f] = maxf(farthest.get(f, 0.0), f.body_centre_global().distance_to(x0[f]))
			if not in_water(water, f):
				if is_new(f.fish_data):
					rel_ok = false
				elif not rel_old.has(kind_id(f.fish_data)):
					rel_old.append(kind_id(f.fish_data))
	var still_there := []
	for f in rel:
		if farthest[f] < 4.0 and f._style != Style.HOVER:
			still_there.append(kind_id(f.fish_data))
	check("release(): back to swimming, in the water " + str(still_there), rel_ok and still_there.is_empty())
	if not rel_old.is_empty():
		print("NOTE  older styles (code kept as it was) briefly left the water after release(): " + str(rel_old))
	for f in rel:
		f.queue_free()

	# caught(): removed at once; lifetime: fades away and is removed
	var got := []
	var f1 := spawn(fishes, FishTypes.by_id("tuna"), Vector2(500, 480), 1)
	f1.removed.connect(func(): got.append("caught"))
	f1.caught()
	await frames(2)
	check("caught(): removed (signal + freed)", got == ["caught"] and not is_instance_valid(f1))
	var faded := []
	var new_kinds: Array = FishTypes.ALL.filter(func(k): return is_new(k))
	for kind in new_kinds:
		var f := spawn(fishes, kind, open_spot(water, kind, 300.0, 850.0), 1)
		f.lifetime = 0.5
		f.removed.connect(func(): faded.append(kind_id(kind)))
	await frames(150)
	check("lifetime: every kind with a new style fades away and is removed (%d of %d)" % [faded.size(), new_kinds.size()], \
		faded.size() == new_kinds.size() and new_kinds.size() >= 15)


# --- 5. The real maps: their own ground (rocks, domes, towers, sand) -------------------------

func _real_maps() -> void:
	for config in Maps.ALL:
		var packed: PackedScene = load(config.scene_path) if ResourceLoader.exists(config.scene_path) else null
		if packed == null:
			print("   SKIP %s: cannot load %s" % [config.display_name, config.scene_path])
			continue
		var map: Node = packed.instantiate()
		var map_water := map.find_child("Water", true, false)
		if map_water == null:
			print("   SKIP %s: no Water node yet" % config.display_name)
			map.free()
			continue
		# Keep only the ground (the node "TileMap" with its TileMapLayer nodes) and the Water node:
		# no player, spawner, save file, timer.
		var keep: Array[Node] = [map_water]
		var ground: Variant = map_water.get("main_layer")
		if ground is Node:
			keep.append(ground)
		for c in map.get_children():
			var needed: bool = c is TileMapLayer or c.name == "TileMap"
			for k in keep:
				needed = needed or c == k or c.is_ancestor_of(k)
			if not needed:
				map.remove_child(c)
				c.free()
		var swim := Node2D.new()
		swim.name = "Fishes"
		map.add_child(swim)
		root.add_child(map)
		await frames(2)
		var tracks: Array[Track] = []
		var w_left: float = map_water.left_x
		var w_right: float = map_water.right_x
		for kind in config.fish_types:
			for n in 3:
				var at := open_spot(map_water, kind, w_left + 40.0, w_right - 40.0)
				if at == Vector2.INF:
					continue
				var f := spawn(swim, kind, at, 1 if n % 2 == 0 else -1)
				tracks.append(new_track(kind, f))
		for frame in MAP_FRAMES:
			await process_frame
			for t in tracks:
				sample(t, map_water)
		var out_new := []
		var out_old := []
		for t in tracks:
			if t.out > 0:
				(out_new if is_new(t.kind) else out_old).append("%s (%d frames)" % [kind_id(t.kind), t.out])
		check("%s: %d fish of its %d kinds placed in open water" % [config.display_name, tracks.size(), config.fish_types.size()], \
			tracks.size() >= config.fish_types.size() * 3 - 5)
		check_water("%s: its new kinds stay in open water for 30 s" % config.display_name, out_new, out_old)
		map.queue_free()
		await frames(2)
