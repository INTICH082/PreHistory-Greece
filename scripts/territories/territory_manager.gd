class_name TerritoryManager
extends Node

## Manages the 15 provinces, O(1) UV ID lookup, and 7 strategic map modes.

signal province_selected(province_data: Dictionary)
signal province_hovered(province_data: Dictionary)
signal subprovince_selected(sub_data: Dictionary)
signal subprovince_hovered(sub_data: Dictionary)
signal palette_updated
signal map_mode_changed(mode_id: String)

var provinces_by_id: Dictionary = {}
var provinces_by_numeric_id: Dictionary = {}
var subprovinces_by_id: Dictionary = {}
var subprovinces_by_numeric_id: Dictionary = {}
var id_image: Image
var sub_id_image: Image
var palette_image: Image
var palette_texture: ImageTexture
var sub_palette_image: Image
var sub_palette_texture: ImageTexture
var sub_siege_image: Image
var sub_siege_texture: ImageTexture
var fog_image: Image
var fog_texture: ImageTexture
var terrain_material: ShaderMaterial
var ocean_material: ShaderMaterial

var selected_numeric_id: int = 0
var hovered_numeric_id: int = 0
var selected_subprovince_id: int = 0
var hovered_subprovince_id: int = 0
var current_map_mode: String = "political"
var user_political_opacity: float = 0.42
var _fog_nid_grid: PackedInt32Array = PackedInt32Array()
var _fog_sub_nid_grid: PackedInt32Array = PackedInt32Array()
var _last_fog_key: String = ""
var _subprovince_deposit_map: Dictionary = {}

const RESOURCE_MAP_COLORS := {
	"gold": Color("#FACC15"),
	"silver": Color("#E2E8F0"),
	"bronze": Color("#D97706"),
	"iron": Color("#64748B"),
	"marble": Color("#A5F3FC"),
	"timber": Color("#16A34A"),
}


func setup(map_config: Dictionary, t_mat: ShaderMaterial, w_mat: ShaderMaterial = null) -> void:
	terrain_material = t_mat
	ocean_material = w_mat
	_load_territories_json("res://data/map/territories.json")
	_load_subprovinces_json("res://data/map/subprovinces.json")

	var assets: Dictionary = map_config.get("assets", {})
	id_image = _load_image_raw(str(assets.get("territory_id_map", "res://assets/map/territory_id_map.png")))
	var sub_map_path: String = str(assets.get("subprovince_id_map", "res://assets/map/subprovince_id_map.png"))
	if FileAccess.file_exists(sub_map_path):
		sub_id_image = _load_image_raw(sub_map_path)
	else:
		sub_id_image = id_image

	palette_image = _load_image_raw(str(assets.get("territory_palette", "res://assets/map/territory_palette.png")))
	if palette_image == null:
		palette_image = Image.create(256, 1, false, Image.FORMAT_RGBA8)
	palette_texture = ImageTexture.create_from_image(palette_image)

	sub_palette_image = Image.create(256, 1, false, Image.FORMAT_RGBA8)
	sub_palette_texture = ImageTexture.create_from_image(sub_palette_image)

	sub_siege_image = Image.create(256, 1, false, Image.FORMAT_RGBA8)
	sub_siege_image.fill(Color(0.0, 0.0, 0.0, 0.0))
	sub_siege_texture = ImageTexture.create_from_image(sub_siege_image)

	fog_image = Image.create(256, 256, false, Image.FORMAT_RGBA8)
	fog_image.fill(Color(1.0, 1.0, 1.0, 1.0))
	fog_texture = ImageTexture.create_from_image(fog_image)
	_build_fog_nid_cache()
	_build_subprovince_deposit_map()

	if terrain_material != null:
		terrain_material.set_shader_parameter("subprovince_palette_tex", sub_palette_texture)
		terrain_material.set_shader_parameter("subprovince_siege_tex", sub_siege_texture)
		terrain_material.set_shader_parameter("fog_mask_tex", fog_texture)
		terrain_material.set_shader_parameter("use_fog", true)
		if id_image != null:
			terrain_material.set_shader_parameter("territory_id_tex", ImageTexture.create_from_image(id_image))
		if sub_id_image != null:
			terrain_material.set_shader_parameter("subprovince_id_tex", ImageTexture.create_from_image(sub_id_image))
	if ocean_material != null:
		ocean_material.set_shader_parameter("fog_mask_tex", fog_texture)
		ocean_material.set_shader_parameter("use_fog", true)

	if is_inside_tree():
		var gs_node: Node = get_node_or_null("/root/GameState")
		if gs_node != null:
			if not gs_node.is_connected("fog_updated", refresh_fog_mask):
				gs_node.connect("fog_updated", refresh_fog_mask)
			if not gs_node.is_connected("armies_updated", refresh_fog_mask):
				gs_node.connect("armies_updated", refresh_fog_mask)
			if not gs_node.is_connected("mini_province_captured", _on_mini_province_captured):
				gs_node.connect("mini_province_captured", _on_mini_province_captured)
			if not gs_node.is_connected("turn_changed", _on_turn_changed_refresh_sieges):
				gs_node.connect("turn_changed", _on_turn_changed_refresh_sieges)

	refresh_ownership_colors()
	refresh_siege_overlay()
	refresh_fog_mask()


func _build_fog_nid_cache() -> void:
	const N: int = 256
	_fog_nid_grid.resize(N * N)
	_fog_sub_nid_grid.resize(N * N)
	if id_image == null:
		_fog_nid_grid.fill(0)
		_fog_sub_nid_grid.fill(0)
		return
	var iw: int = id_image.get_width()
	var ih: int = id_image.get_height()
	var has_sub: bool = (sub_id_image != null)
	var sw: int = sub_id_image.get_width() if has_sub else iw
	var sh: int = sub_id_image.get_height() if has_sub else ih
	for fy in range(N):
		var py: int = clampi(int((float(fy) + 0.5) / float(N) * float(ih)), 0, ih - 1)
		var spy: int = clampi(int((float(fy) + 0.5) / float(N) * float(sh)), 0, sh - 1)
		for fx in range(N):
			var px: int = clampi(int((float(fx) + 0.5) / float(N) * float(iw)), 0, iw - 1)
			var c: Color = id_image.get_pixel(px, py)
			var nid: int = 0
			if c.a >= 0.5:
				var candidate: int = int(round(c.r * 255.0)) + int(round(c.g * 255.0)) * 256
				if candidate > 0 and provinces_by_numeric_id.has(candidate):
					nid = candidate
			_fog_nid_grid[fy * N + fx] = nid

			var snid: int = 0
			if has_sub:
				var spx: int = clampi(int((float(fx) + 0.5) / float(N) * float(sw)), 0, sw - 1)
				var sc: Color = sub_id_image.get_pixel(spx, spy)
				if sc.a >= 0.5:
					var scandidate: int = int(round(sc.r * 255.0)) + int(round(sc.g * 255.0)) * 256
					if scandidate > 0 and subprovinces_by_numeric_id.has(scandidate):
						snid = scandidate
			_fog_sub_nid_grid[fy * N + fx] = snid


func is_uv_visible(uv: Vector2, threshold: float = 0.40) -> bool:
	if fog_image == null:
		return true
	var gs_node: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
	if gs_node == null or not bool(gs_node.get("is_game_active")):
		return true
	var fw: int = fog_image.get_width()
	var fh: int = fog_image.get_height()
	var px: int = clampi(int(round(clampf(uv.x, 0.0, 1.0) * float(fw - 1))), 0, fw - 1)
	var py: int = clampi(int(round(clampf(uv.y, 0.0, 1.0) * float(fh - 1))), 0, fh - 1)
	return fog_image.get_pixel(px, py).r >= threshold


func is_subprovince_visible(sub_id: String) -> bool:
	if sub_id.is_empty():
		return false
	var gs_node: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
	if gs_node == null or not bool(gs_node.get("is_game_active")):
		return true
	var player_id: String = str(gs_node.get("player_country_id"))
	if bool(gs_node.call("is_subprovince_explored", player_id, sub_id)):
		return true
	var sub: Dictionary = subprovinces_by_id.get(sub_id, {})
	if sub.is_empty():
		return false
	var cuv: Array = sub.get("center_uv", [0.5, 0.5])
	return is_uv_visible(Vector2(float(cuv[0]), float(cuv[1])), 0.45)


func refresh_fog_mask() -> void:
	if fog_image == null or id_image == null:
		return
	var gs_node: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
	var game_active: bool = gs_node != null and bool(gs_node.get("is_game_active"))
	var player_id: String = str(gs_node.get("player_country_id")) if gs_node != null else ""

	if not game_active or player_id.is_empty():
		if _last_fog_key == "__inactive__":
			return
		_last_fog_key = "__inactive__"
		fog_image.fill(Color(1.0, 1.0, 1.0, 1.0))
		if fog_texture != null:
			fog_texture.update(fog_image)
		return

	const N: int = 256
	const INF_D: float = 1000.0
	# Distance-based vision radii in 256x256 grid cells (~3.85 km/cell):
	# Territory borders reveal ~12-23 km beyond own/explored lands; armies reveal ~22-36 km
	const TERR_REVEAL_INNER: float = 3.0
	const TERR_REVEAL_OUTER: float = 6.0
	const ARMY_REVEAL_INNER: float = 5.6
	const ARMY_REVEAL_OUTER: float = 9.4

	if _fog_nid_grid.size() != N * N or _fog_sub_nid_grid.size() != N * N:
		_build_fog_nid_cache()

	var exp_sub_by_snid := PackedByteArray()
	exp_sub_by_snid.resize(256)
	var exp_sub_keys: Array[String] = []
	for snid_var in subprovinces_by_numeric_id.keys():
		var snid: int = int(snid_var)
		if snid > 0 and snid < 256:
			var sid_s: String = str(subprovinces_by_numeric_id[snid].get("id", ""))
			if bool(gs_node.call("is_subprovince_explored", player_id, sid_s)):
				exp_sub_by_snid[snid] = 1
				exp_sub_keys.append(sid_s)
	exp_sub_keys.sort()

	var army_cells: Array[Vector2] = []
	var armies_var: Variant = gs_node.call("get_country_armies", player_id)
	if typeof(armies_var) == TYPE_ARRAY:
		for a_var in (armies_var as Array):
			var a: Dictionary = a_var
			var uv_arr: Array = a.get("current_uv", [0.5, 0.5])
			var ax: float = clampf(float(uv_arr[0]) * float(N - 1), 0.0, float(N - 1))
			var ay: float = clampf(float(uv_arr[1]) * float(N - 1), 0.0, float(N - 1))
			army_cells.append(Vector2(ax, ay))

	var fog_key: String = "%s|%s|%s" % [player_id, str(exp_sub_keys), str(army_cells)]
	if fog_key == _last_fog_key:
		return
	_last_fog_key = fog_key

	var dist := PackedFloat32Array()
	dist.resize(N * N)

	for idx in range(N * N):
		var snid: int = _fog_sub_nid_grid[idx]
		if snid > 0 and snid < 256 and exp_sub_by_snid[snid] == 1:
			dist[idx] = 0.0
		else:
			dist[idx] = INF_D

	# Fast 2-pass Chamfer distance transform across 256x256 grid for smooth land & sea vision
	for fy in range(N):
		var row_off: int = fy * N
		for fx in range(N):
			var idx: int = row_off + fx
			var d: float = dist[idx]
			if fx > 0:
				d = minf(d, dist[idx - 1] + 1.0)
			if fy > 0:
				d = minf(d, dist[idx - N] + 1.0)
				if fx > 0:
					d = minf(d, dist[idx - N - 1] + 1.414)
				if fx < N - 1:
					d = minf(d, dist[idx - N + 1] + 1.414)
			dist[idx] = d

	for fy in range(N - 1, -1, -1):
		var row_off: int = fy * N
		for fx in range(N - 1, -1, -1):
			var idx: int = row_off + fx
			var d: float = dist[idx]
			if fx < N - 1:
				d = minf(d, dist[idx + 1] + 1.0)
			if fy < N - 1:
				d = minf(d, dist[idx + N] + 1.0)
				if fx < N - 1:
					d = minf(d, dist[idx + N + 1] + 1.414)
				if fx > 0:
					d = minf(d, dist[idx + N - 1] + 1.414)
			dist[idx] = d

	# Initialize fog alpha values from territory distance on BOTH land and sea
	var fog_vals := PackedFloat32Array()
	fog_vals.resize(N * N)
	for idx in range(N * N):
		var d: float = dist[idx]
		var val: float = 0.0
		if d <= TERR_REVEAL_INNER:
			val = 1.0
		elif d < TERR_REVEAL_OUTER:
			var t: float = (d - TERR_REVEAL_INNER) / (TERR_REVEAL_OUTER - TERR_REVEAL_INNER)
			val = 1.0 - (t * t * (3.0 - 2.0 * t))
		fog_vals[idx] = val

	# Stamp circular Euclidean vision radius around each player army
	var r_ceil: int = int(ceil(ARMY_REVEAL_OUTER)) + 1
	var r_outer_sq: float = ARMY_REVEAL_OUTER * ARMY_REVEAL_OUTER
	for ac in army_cells:
		var cx0: int = clampi(int(floor(ac.x)) - r_ceil, 0, N - 1)
		var cx1: int = clampi(int(ceil(ac.x)) + r_ceil, 0, N - 1)
		var cy0: int = clampi(int(floor(ac.y)) - r_ceil, 0, N - 1)
		var cy1: int = clampi(int(ceil(ac.y)) + r_ceil, 0, N - 1)
		for fy in range(cy0, cy1 + 1):
			var dy: float = float(fy) - ac.y
			var row_off: int = fy * N
			for fx in range(cx0, cx1 + 1):
				var dx: float = float(fx) - ac.x
				var d2: float = dx * dx + dy * dy
				if d2 >= r_outer_sq:
					continue
				var d: float = sqrt(d2)
				var aval: float = 1.0
				if d > ARMY_REVEAL_INNER:
					var at: float = (d - ARMY_REVEAL_INNER) / (ARMY_REVEAL_OUTER - ARMY_REVEAL_INNER)
					aval = 1.0 - (at * at * (3.0 - 2.0 * at))
				var idx: int = row_off + fx
				if aval > fog_vals[idx]:
					fog_vals[idx] = aval

	var bytes := PackedByteArray()
	bytes.resize(N * N * 4)
	for idx in range(N * N):
		var b: int = clampi(int(round(fog_vals[idx] * 255.0)), 0, 255)
		var off: int = idx * 4
		bytes[off] = b
		bytes[off + 1] = b
		bytes[off + 2] = b
		bytes[off + 3] = 255
	fog_image.set_data(N, N, false, Image.FORMAT_RGBA8, bytes)

	if fog_texture != null:
		fog_texture.update(fog_image)


func _load_territories_json(path: String) -> void:
	provinces_by_id.clear()
	provinces_by_numeric_id.clear()
	if not FileAccess.file_exists(path):
		push_error("TerritoryManager: missing %s" % path)
		return
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var parsed_dict: Dictionary = parsed as Dictionary
	for p_var in parsed_dict.get("provinces", []):
		var p: Dictionary = p_var
		provinces_by_id[str(p["id"])] = p
		provinces_by_numeric_id[int(p["numeric_id"])] = p


func _on_mini_province_captured(_sub_id: String, _old_owner: String, _new_owner: String) -> void:
	refresh_ownership_colors()
	refresh_siege_overlay()
	refresh_fog_mask()


func _on_turn_changed_refresh_sieges(_t: int, _y: int) -> void:
	refresh_siege_overlay()


func set_ai_active_territory_id(nid: int) -> void:
	if terrain_material != null:
		terrain_material.set_shader_parameter("ai_active_territory_id", nid)


func refresh_siege_overlay() -> void:
	if sub_siege_image == null or sub_siege_texture == null:
		return
	sub_siege_image.fill(Color(0.0, 0.0, 0.0, 0.0))
	var gs: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
	if gs != null:
		var prog_var: Variant = gs.get("mini_province_capture_progress")
		if typeof(prog_var) == TYPE_DICTIONARY:
			var prog: Dictionary = prog_var as Dictionary
			for sid_var in prog.keys():
				var sid: String = str(sid_var)
				var sub: Dictionary = subprovinces_by_id.get(sid, {})
				var snid: int = int(sub.get("numeric_id", 0))
				if snid <= 0 or snid >= 256:
					continue
				var entry: Dictionary = prog[sid_var]
				var atk_id: String = str(entry.get("attacker_id", ""))
				var req_t: float = maxf(1.0, float(entry.get("required", 1)))
				var cur_t: float = float(entry.get("turns", 0))
				var atk_prov: Dictionary = provinces_by_id.get(atk_id, {})
				var col: Color = Color.from_string(str(atk_prov.get("color_hex", "#DC2626")), Color(0.88, 0.24, 0.20))
				var intensity: float = clampf(0.45 + 0.55 * (cur_t / req_t), 0.45, 1.0)
				sub_siege_image.set_pixel(snid, 0, Color(col.r, col.g, col.b, intensity))
	sub_siege_texture.update(sub_siege_image)


func compute_live_country_label_layouts() -> Array[Dictionary]:
	var layouts: Array[Dictionary] = []
	if sub_id_image == null:
		return layouts
	var gs: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
	var game_active: bool = gs != null and bool(gs.get("is_game_active"))
	var mini_owners: Dictionary = {}
	if game_active:
		var mo_var: Variant = gs.get("mini_province_owners")
		if typeof(mo_var) == TYPE_DICTIONARY:
			mini_owners = mo_var as Dictionary

	# Map subprovince numeric ID -> owning country ID
	var snid_to_owner: Dictionary = {}
	for snid_var in subprovinces_by_numeric_id.keys():
		var snid: int = int(snid_var)
		var sub: Dictionary = subprovinces_by_numeric_id[snid]
		var sid: String = str(sub.get("id", ""))
		var parent_pid: String = str(sub.get("parent_province_id", ""))
		var owner_id: String = str(mini_owners.get(sid, parent_pid)) if game_active else parent_pid
		snid_to_owner[snid] = owner_id

	const N: int = 144
	var iw: int = sub_id_image.get_width()
	var ih: int = sub_id_image.get_height()
	var owner_grid: Array[String] = []
	owner_grid.resize(N * N)
	var pixels_by_owner: Dictionary = {}

	for gy in range(N):
		var py: int = clampi(int((float(gy) + 0.5) / float(N) * float(ih)), 0, ih - 1)
		for gx in range(N):
			var px: int = clampi(int((float(gx) + 0.5) / float(N) * float(iw)), 0, iw - 1)
			var c: Color = sub_id_image.get_pixel(px, py)
			var idx: int = gy * N + gx
			if c.a < 0.5:
				owner_grid[idx] = ""
				continue
			var snid: int = int(round(c.r * 255.0)) + int(round(c.g * 255.0)) * 256
			var oid: String = str(snid_to_owner.get(snid, ""))
			owner_grid[idx] = oid
			if not oid.is_empty():
				if not pixels_by_owner.has(oid):
					pixels_by_owner[oid] = PackedInt32Array()
				var arr: PackedInt32Array = pixels_by_owner[oid]
				arr.append(idx)
				pixels_by_owner[oid] = arr

	var visited := PackedByteArray()
	visited.resize(N * N)
	var comp_mask := PackedByteArray()
	comp_mask.resize(N * N)
	var interior_d := PackedFloat32Array()
	interior_d.resize(N * N)

	for oid_var in pixels_by_owner.keys():
		var oid: String = str(oid_var)
		var all_pts: PackedInt32Array = pixels_by_owner[oid]
		if all_pts.size() < 4:
			continue

		# Find largest contiguous connected component for this country
		var best_comp: PackedInt32Array = PackedInt32Array()
		for seed_idx in all_pts:
			if visited[seed_idx] == 1:
				continue
			var queue: PackedInt32Array = PackedInt32Array([seed_idx])
			visited[seed_idx] = 1
			var comp: PackedInt32Array = PackedInt32Array()
			var head: int = 0
			while head < queue.size():
				var cur: int = queue[head]
				head += 1
				comp.append(cur)
				var cx: int = cur % N
				var cy: int = int(cur / N)
				for dy in range(-1, 2):
					var ny: int = cy + dy
					if ny < 0 or ny >= N:
						continue
					for dx in range(-1, 2):
						if dx == 0 and dy == 0:
							continue
						var nx: int = cx + dx
						if nx < 0 or nx >= N:
							continue
						var nidx: int = ny * N + nx
						if visited[nidx] == 0 and owner_grid[nidx] == oid:
							visited[nidx] = 1
							queue.append(nidx)
			if comp.size() > best_comp.size():
				best_comp = comp

		if best_comp.size() < 3:
			continue

		# Compute interior distance transform on best_comp to locate thickest land spine
		var min_gx: int = N
		var max_gx: int = 0
		var min_gy: int = N
		var max_gy: int = 0
		for idx in best_comp:
			comp_mask[idx] = 1
			interior_d[idx] = 999.0
			var gx: int = idx % N
			var gy: int = int(idx / N)
			min_gx = mini(min_gx, gx)
			max_gx = maxi(max_gx, gx)
			min_gy = mini(min_gy, gy)
			max_gy = maxi(max_gy, gy)

		for gy in range(maxi(0, min_gy), mini(N, max_gy + 1)):
			for gx in range(maxi(0, min_gx), mini(N, max_gx + 1)):
				var idx: int = gy * N + gx
				if comp_mask[idx] == 0:
					interior_d[idx] = 0.0
					continue
				var d: float = 1.0
				if gx > 0 and gy > 0 and gx < N - 1 and gy < N - 1:
					d = minf(interior_d[idx - 1] + 1.0, interior_d[idx - N] + 1.0)
					d = minf(d, interior_d[idx - N - 1] + 1.414)
					d = minf(d, interior_d[idx - N + 1] + 1.414)
				interior_d[idx] = d

		var max_int_d: float = 1.0
		var pole_uv := Vector2(0.5, 0.5)
		for gy in range(mini(N - 1, max_gy), maxi(-1, min_gy - 1), -1):
			for gx in range(mini(N - 1, max_gx), maxi(-1, min_gx - 1), -1):
				var idx: int = gy * N + gx
				if comp_mask[idx] == 0:
					continue
				var d: float = interior_d[idx]
				if gx < N - 1 and gy < N - 1 and gx > 0:
					d = minf(d, interior_d[idx + 1] + 1.0)
					d = minf(d, interior_d[idx + N] + 1.0)
					d = minf(d, interior_d[idx + N + 1] + 1.414)
					d = minf(d, interior_d[idx + N - 1] + 1.414)
				interior_d[idx] = d
				if d > max_int_d:
					max_int_d = d
					pole_uv = Vector2((float(gx) + 0.5) / float(N), (float(gy) + 0.5) / float(N))

		# Interior-weighted centroid & PCA major/minor axes
		var sum_x: float = 0.0
		var sum_y: float = 0.0
		var sum_w: float = 0.0
		for idx in best_comp:
			var w: float = 0.4 + interior_d[idx]
			sum_x += ((float(idx % N) + 0.5) / float(N)) * w
			sum_y += ((float(int(idx / N)) + 0.5) / float(N)) * w
			sum_w += w
		var mx: float = sum_x / maxf(sum_w, 0.001)
		var my: float = sum_y / maxf(sum_w, 0.001)

		var cxx: float = 0.0
		var cxy: float = 0.0
		var cyy: float = 0.0
		for idx in best_comp:
			var w: float = 0.4 + interior_d[idx]
			var ux: float = (float(idx % N) + 0.5) / float(N) - mx
			var uy: float = (float(int(idx / N)) + 0.5) / float(N) - my
			cxx += ux * ux * w
			cxy += ux * uy * w
			cyy += uy * uy * w
		cxx /= maxf(sum_w, 0.001)
		cxy /= maxf(sum_w, 0.001)
		cyy /= maxf(sum_w, 0.001)

		var angle_rad: float = 0.5 * atan2(2.0 * cxy, cxx - cyy)
		var dir: Vector2 = Vector2(cos(angle_rad), sin(angle_rad))
		if dir.x < 0.0:
			dir = -dir
		var deg: float = clampf(rad_to_deg(atan2(dir.y, dir.x)), -54.0, 54.0)
		var clamped_rad: float = deg_to_rad(deg)
		dir = Vector2(cos(clamped_rad), sin(clamped_rad))
		var perp: Vector2 = Vector2(-dir.y, dir.x)

		var min_p: float = 1e9
		var max_p: float = -1e9
		var min_q: float = 1e9
		var max_q: float = -1e9
		for idx in best_comp:
			var dv := Vector2((float(idx % N) + 0.5) / float(N) - mx, (float(int(idx / N)) + 0.5) / float(N) - my)
			var p_proj: float = dv.dot(dir)
			var q_proj: float = dv.dot(perp)
			min_p = minf(min_p, p_proj)
			max_p = maxf(max_p, p_proj)
			min_q = minf(min_q, q_proj)
			max_q = maxf(max_q, q_proj)

		var p_mid: float = 0.5 * (min_p + max_p)
		var p_half: float = maxf(0.015, 0.5 * (max_p - min_p))
		var sum_mid_q: float = 0.0
		var mid_w: float = 0.0
		var sum_end_q: float = 0.0
		var end_w: float = 0.0
		for idx in best_comp:
			var w: float = 0.4 + interior_d[idx]
			var dv := Vector2((float(idx % N) + 0.5) / float(N) - mx, (float(int(idx / N)) + 0.5) / float(N) - my)
			var p_rel: float = absf(dv.dot(dir) - p_mid) / p_half
			var q_proj: float = dv.dot(perp)
			if p_rel < 0.35:
				sum_mid_q += q_proj * w
				mid_w += w
			elif p_rel > 0.65:
				sum_end_q += q_proj * w
				end_w += w

		var bend_q: float = 0.0
		if mid_w > 0.0 and end_w > 0.0:
			bend_q = clampf((sum_mid_q / mid_w) - (sum_end_q / end_w), -p_half * 0.25, p_half * 0.25)

		var center_uv := Vector2(mx, my) + dir * p_mid + perp * (0.35 * bend_q)
		var cgx: int = clampi(int(round(center_uv.x * float(N) - 0.5)), 0, N - 1)
		var cgy: int = clampi(int(round(center_uv.y * float(N) - 0.5)), 0, N - 1)
		if comp_mask[cgy * N + cgx] == 0:
			center_uv = center_uv.lerp(pole_uv, 0.78)

		for idx in best_comp:
			comp_mask[idx] = 0
			interior_d[idx] = 0.0

		var major_span: float = clampf((max_p - min_p) * 0.90, 0.055, 0.62)
		var minor_span: float = clampf((max_q - min_q) * 0.72, 0.030, 0.28)
		var thickness_uv: float = clampf((2.0 * max_int_d) / float(N), 0.022, 0.24)
		layouts.append({
			"country_id": oid,
			"center_uv": center_uv,
			"dir_uv": dir,
			"perp_uv": perp,
			"angle_deg": deg,
			"major_span_uv": major_span,
			"minor_span_uv": minor_span,
			"thickness_uv": thickness_uv,
			"bend_uv": bend_q,
			"pixel_count": best_comp.size(),
		})
	return layouts


func _build_subprovince_deposit_map() -> void:
	_subprovince_deposit_map.clear()
	var gd: Node = get_node_or_null("/root/GameData") if is_inside_tree() else null
	if gd == null:
		return
	var subs_by_prov: Dictionary = {}
	for s_var in subprovinces_by_id.values():
		var s: Dictionary = s_var
		var pid: String = str(s.get("parent_province_id", ""))
		if pid.is_empty():
			continue
		if not subs_by_prov.has(pid):
			subs_by_prov[pid] = []
		(subs_by_prov[pid] as Array).append(s)

	for pid_var in subs_by_prov.keys():
		var pid: String = str(pid_var)
		var gp: Dictionary = gd.call("get_province", pid)
		var deposits: Dictionary = gp.get("trade_resource_deposits", {})
		if deposits.is_empty():
			continue
		var dep_list: Array[Dictionary] = []
		for r_var in deposits.keys():
			dep_list.append({"id": str(r_var), "amount": int(deposits[r_var])})
		dep_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if int(a["amount"]) != int(b["amount"]):
				return int(a["amount"]) > int(b["amount"])
			return str(a["id"]) < str(b["id"])
		)
		var subs: Array = subs_by_prov[pid] as Array
		subs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var a_cap: bool = bool(a.get("is_capital", false))
			var b_cap: bool = bool(b.get("is_capital", false))
			if a_cap != b_cap:
				return a_cap
			return int(a.get("numeric_id", 0)) < int(b.get("numeric_id", 0))
		)
		for i in range(mini(dep_list.size(), subs.size())):
			var sub_d: Dictionary = subs[i] as Dictionary
			var sid: String = str(sub_d.get("id", ""))
			var rid: String = str(dep_list[i]["id"])
			var amt: int = int(dep_list[i]["amount"])
			var cuv: Array = sub_d.get("center_uv", [0.5, 0.5])
			_subprovince_deposit_map[sid] = {
				"sub_id": sid,
				"province_id": pid,
				"resource_id": rid,
				"amount": amt,
				"color": RESOURCE_MAP_COLORS.get(rid, Color("#9CA3AF")),
				"uv": Vector2(float(cuv[0]), float(cuv[1])),
			}


func get_resource_map_markers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d_var in _subprovince_deposit_map.values():
		out.append(d_var as Dictionary)
	return out


func _load_subprovinces_json(path: String) -> void:
	subprovinces_by_id.clear()
	subprovinces_by_numeric_id.clear()
	if not FileAccess.file_exists(path):
		return
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var parsed_dict: Dictionary = parsed as Dictionary
	for s_var in parsed_dict.get("subprovinces", []):
		var s: Dictionary = s_var
		subprovinces_by_id[str(s.get("id", ""))] = s
		subprovinces_by_numeric_id[int(s.get("numeric_id", 0))] = s


func _load_image_raw(path: String) -> Image:
	if not FileAccess.file_exists(path):
		push_error("TerritoryManager: missing image %s" % path)
		return null
	var img: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
	return img


func get_numeric_id_at_uv(uv: Vector2) -> int:
	if id_image == null:
		return 0
	if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
		return 0
	var px: int = clampi(int(floor(uv.x * float(id_image.get_width()))), 0, id_image.get_width() - 1)
	var py: int = clampi(int(floor(uv.y * float(id_image.get_height()))), 0, id_image.get_height() - 1)
	var col: Color = id_image.get_pixel(px, py)
	if col.a < 0.5:
		return 0
	var low: int = int(round(col.r * 255.0))
	var high: int = int(round(col.g * 255.0))
	return low + (high * 256)


func get_province_at_uv(uv: Vector2) -> Dictionary:
	var nid: int = get_numeric_id_at_uv(uv)
	if nid <= 0:
		return {}
	return provinces_by_numeric_id.get(nid, {})


func get_subprovince_numeric_id_at_uv(uv: Vector2) -> int:
	if sub_id_image == null:
		return get_numeric_id_at_uv(uv)
	if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
		return 0
	var px: int = clampi(int(floor(uv.x * float(sub_id_image.get_width()))), 0, sub_id_image.get_width() - 1)
	var py: int = clampi(int(floor(uv.y * float(sub_id_image.get_height()))), 0, sub_id_image.get_height() - 1)
	var col: Color = sub_id_image.get_pixel(px, py)
	if col.a < 0.5:
		return 0
	var low: int = int(round(col.r * 255.0))
	var high: int = int(round(col.g * 255.0))
	return low + (high * 256)


func get_subprovince_at_uv(uv: Vector2) -> Dictionary:
	var snid: int = get_subprovince_numeric_id_at_uv(uv)
	if snid <= 0:
		return {}
	return subprovinces_by_numeric_id.get(snid, {})


func set_hovered_numeric_id(nid: int) -> void:
	if nid == hovered_numeric_id:
		return
	hovered_numeric_id = nid
	if terrain_material != null:
		terrain_material.set_shader_parameter("hovered_territory_id", hovered_numeric_id)
	province_hovered.emit(provinces_by_numeric_id.get(nid, {}))


func set_hovered_subprovince_id(snid: int) -> void:
	if snid == hovered_subprovince_id:
		return
	hovered_subprovince_id = snid
	if terrain_material != null:
		terrain_material.set_shader_parameter("hovered_subprovince_id", hovered_subprovince_id)
	subprovince_hovered.emit(subprovinces_by_numeric_id.get(snid, {}))


func set_selected_numeric_id(nid: int) -> void:
	selected_numeric_id = nid
	if terrain_material != null:
		terrain_material.set_shader_parameter("selected_territory_id", selected_numeric_id)
	province_selected.emit(provinces_by_numeric_id.get(nid, {}))
	if current_map_mode in ["diplomacy", "empire"]:
		refresh_ownership_colors()


func set_selected_subprovince_id(snid: int) -> void:
	selected_subprovince_id = snid
	if terrain_material != null:
		terrain_material.set_shader_parameter("selected_subprovince_id", selected_subprovince_id)
	subprovince_selected.emit(subprovinces_by_numeric_id.get(snid, {}))


func set_political_opacity(alpha: float) -> void:
	user_political_opacity = clampf(alpha, 0.0, 1.0)
	if terrain_material != null and current_map_mode != "biomes":
		terrain_material.set_shader_parameter("political_opacity", user_political_opacity)


func set_map_mode(mode_id: String) -> void:
	current_map_mode = mode_id
	if terrain_material != null:
		if mode_id == "biomes":
			terrain_material.set_shader_parameter("political_opacity", 0.0)
		elif mode_id == "political":
			terrain_material.set_shader_parameter("political_opacity", user_political_opacity)
		elif mode_id == "resources":
			terrain_material.set_shader_parameter("political_opacity", maxf(user_political_opacity, 0.54))
		else:
			terrain_material.set_shader_parameter("political_opacity", maxf(user_political_opacity, 0.62))
	refresh_ownership_colors()
	map_mode_changed.emit(mode_id)


func refresh_ownership_colors(owners_override: Dictionary = {}) -> void:
	if palette_image == null or palette_texture == null:
		return
	var owners: Dictionary = owners_override
	var gs: Node = null
	if is_inside_tree():
		gs = get_node_or_null("/root/GameState")
	if owners.is_empty() and gs != null:
		owners = gs.get("province_owners")

	var focus_country: String = ""
	if gs != null:
		focus_country = str(gs.get("player_country_id"))
	if selected_numeric_id > 0 and provinces_by_numeric_id.has(selected_numeric_id):
		var sel_prov: Dictionary = provinces_by_numeric_id[selected_numeric_id]
		var sel_pid: String = str(sel_prov["id"])
		focus_country = str(owners.get(sel_pid, sel_pid))

	for nid_var in provinces_by_numeric_id.keys():
		var nid: int = int(nid_var)
		var prov: Dictionary = provinces_by_numeric_id[nid]
		var pid: String = str(prov["id"])
		var owner_id: String = str(owners.get(pid, pid))
		var col: Color = _compute_province_mode_color(pid, owner_id, focus_country, gs)
		palette_image.set_pixel(nid, 0, col)

	palette_texture.update(palette_image)

	if sub_palette_image != null and sub_palette_texture != null:
		var mini_owners: Dictionary = {}
		if gs != null:
			var mo_var: Variant = gs.get("mini_province_owners")
			if typeof(mo_var) == TYPE_DICTIONARY:
				mini_owners = mo_var as Dictionary
		for snid_var in subprovinces_by_numeric_id.keys():
			var snid: int = int(snid_var)
			var sub: Dictionary = subprovinces_by_numeric_id[snid]
			var sid: String = str(sub.get("id", ""))
			var parent_pid: String = str(sub.get("parent_province_id", ""))
			var sub_owner: String = str(mini_owners.get(sid, owners.get(parent_pid, parent_pid)))
			var bio_override: String = str(sub.get("dominant_biome", "")) if current_map_mode == "biomes" else ""
			var scol: Color = _compute_province_mode_color(parent_pid, sub_owner, focus_country, gs, bio_override, sid)
			sub_palette_image.set_pixel(snid, 0, scol)
		sub_palette_texture.update(sub_palette_image)

	palette_updated.emit()


func _compute_province_mode_color(pid: String, owner_id: String, focus_country: String, gs: Node, biome_override: String = "", sub_id: String = "") -> Color:
	var prov: Dictionary = provinces_by_id.get(pid, {})
	match current_map_mode:
		"diplomacy":
			if focus_country.is_empty() or gs == null:
				return Color("#CBD5E1")
			if owner_id == focus_country:
				return Color("#22C55E")
			if gs.call("are_at_war", focus_country, owner_id):
				return Color("#EF4444")
			if gs.call("are_allied", focus_country, owner_id):
				return Color("#38BDF8")
			var countries_dict: Dictionary = gs.get("countries")
			var owner_c: Dictionary = countries_dict.get(owner_id, {})
			if str(owner_c.get("vassal_of", "")) == focus_country:
				return Color("#A855F7")
			var rel: int = int(gs.call("get_relation", focus_country, owner_id))
			if rel >= 20:
				return Color("#86EFAC")
			if rel <= -20:
				return Color("#FB923C")
			return Color("#D6D3D1")

		"empire":
			if focus_country.is_empty() or gs == null:
				return Color("#94A3B8")
			if owner_id == focus_country:
				return Color("#2563EB")
			var countries_dict: Dictionary = gs.get("countries")
			var owner_c: Dictionary = countries_dict.get(owner_id, {})
			if str(owner_c.get("vassal_of", "")) == focus_country:
				return Color("#60A5FA")
			if gs.call("are_allied", focus_country, owner_id):
				return Color("#34D399")
			return Color("#94A3B8")

		"resources":
			if not sub_id.is_empty():
				if _subprovince_deposit_map.has(sub_id):
					return (_subprovince_deposit_map[sub_id] as Dictionary).get("color", Color("#9CA3AF")) as Color
				return Color("#6B7280")
			var gd: Node = get_node_or_null("/root/GameData") if is_inside_tree() else null
			var gp: Dictionary = gd.call("get_province", pid) if gd != null else {}
			var deposits: Dictionary = gp.get("trade_resource_deposits", {})
			var best_res: String = ""
			var best_val: int = -1
			for r_var in deposits.keys():
				var val: int = int(deposits[r_var])
				if val > best_val:
					best_val = val
					best_res = str(r_var)
			return RESOURCE_MAP_COLORS.get(best_res, Color("#9CA3AF")) as Color

		"army":
			var score: float = float(gs.call("get_province_military_score", pid)) if gs != null else 1.0
			var t: float = clampf((score - 0.9) / 1.4, 0.0, 1.0)
			if t < 0.5:
				return Color("#FDE047").lerp(Color("#F97316"), t * 2.0)
			return Color("#F97316").lerp(Color("#DC2626"), (t - 0.5) * 2.0)

		"government":
			var countries_dict: Dictionary = gs.get("countries") if gs != null else {}
			var owner_c: Dictionary = countries_dict.get(owner_id, {})
			var gov: String = str(owner_c.get("government", "monarchy"))
			match gov:
				"monarchy": return Color("#EAB308")
				"oligarchy": return Color("#9333EA")
				"tyranny": return Color("#B91C1C")
				"democracy": return Color("#2563EB")
				"federation": return Color("#0D9488")
				_: return Color("#9CA3AF")

		"biomes":
			var bio_id: String = biome_override if not biome_override.is_empty() else str(prov.get("dominant_biome", "mediterranean_hills"))
			var gd: Node = get_node_or_null("/root/GameData") if is_inside_tree() else null
			if gd != null:
				var bio: Dictionary = gd.call("get_biome", bio_id)
				return Color.from_string(str(bio.get("color_hex", "#B8AD6E")), Color.OLIVE)
			return Color("#B8AD6E")

		_:
			var owner_prov: Dictionary = provinces_by_id.get(owner_id, prov)
			return Color.from_string(str(owner_prov.get("color_hex", "#888888")), Color.GRAY)


func get_map_mode_legend(mode_id: String) -> String:
	match mode_id:
		"political":
			return "Политическая карта: границы и цвета 15 государств Эллады"
		"diplomacy":
			return "[color=#22C55E]■[/color] Свои  [color=#38BDF8]■[/color] Союз  [color=#A855F7]■[/color] Вассал  [color=#86EFAC]■[/color] Дружба  [color=#D6D3D1]■[/color] Нейтр.  [color=#FB923C]■[/color] Вражда  [color=#EF4444]■[/color] Война"
		"empire":
			return "[color=#2563EB]■[/color] Держава  [color=#60A5FA]■[/color] Вассалы  [color=#34D399]■[/color] Союзники  [color=#94A3B8]■[/color] Прочие"
		"resources":
			return "[color=#FACC15]■[/color] Золото  [color=#E2E8F0]■[/color] Серебро  [color=#D97706]■[/color] Бронза  [color=#64748B]■[/color] Железо  [color=#A5F3FC]■[/color] Мрамор  [color=#16A34A]■[/color] Лес"
		"army":
			return "Военный потенциал и гарнизоны: [color=#FDE047]■[/color] Слабый  →  [color=#F97316]■[/color] Средний  →  [color=#DC2626]■[/color] Сильный"
		"government":
			return "[color=#EAB308]■[/color] Басилея  [color=#9333EA]■[/color] Олигархия  [color=#B91C1C]■[/color] Тирания  [color=#2563EB]■[/color] Демократия  [color=#0D9488]■[/color] Федерация"
		"biomes":
			return "[color=#A9C47A]■[/color] Прибр. равнина  [color=#8BB563]■[/color] Долина  [color=#B8AD6E]■[/color] Холмы  [color=#628B56]■[/color] Нагорье  [color=#8D7F6E]■[/color] Хребты  [color=#9CC28C]■[/color] Острова"
		_:
			return ""
