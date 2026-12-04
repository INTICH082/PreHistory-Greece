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
var _last_fog_key: String = ""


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

	fog_image = Image.create(128, 128, false, Image.FORMAT_RGBA8)
	fog_image.fill(Color(1.0, 1.0, 1.0, 1.0))
	fog_texture = ImageTexture.create_from_image(fog_image)
	_build_fog_nid_cache()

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
	const N: int = 128
	_fog_nid_grid.resize(N * N)
	if id_image == null:
		_fog_nid_grid.fill(0)
		return
	var iw: int = id_image.get_width()
	var ih: int = id_image.get_height()
	for fy in range(N):
		var py: int = clampi(int((float(fy) + 0.5) / float(N) * float(ih)), 0, ih - 1)
		for fx in range(N):
			var px: int = clampi(int((float(fx) + 0.5) / float(N) * float(iw)), 0, iw - 1)
			var c: Color = id_image.get_pixel(px, py)
			var nid: int = 0
			if c.a >= 0.5:
				var candidate: int = int(round(c.r * 255.0)) + int(round(c.g * 255.0)) * 256
				if candidate > 0 and provinces_by_numeric_id.has(candidate):
					nid = candidate
			_fog_nid_grid[fy * N + fx] = nid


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

	const N: int = 128
	const INF_D: float = 1000.0
	const SEA_REVEAL_INNER: float = 4.5
	const SEA_REVEAL_OUTER: float = 8.0

	if _fog_nid_grid.size() != N * N:
		_build_fog_nid_cache()

	var exp_map: Dictionary = {}
	var exp_all: Variant = gs_node.get("explored_provinces")
	if typeof(exp_all) == TYPE_DICTIONARY and (exp_all as Dictionary).has(player_id):
		for p_var in ((exp_all as Dictionary)[player_id] as Array):
			exp_map[str(p_var)] = true
	else:
		for p_id_var in provinces_by_id.keys():
			var pid_s: String = str(p_id_var)
			if bool(gs_node.call("is_province_explored", player_id, pid_s)):
				exp_map[pid_s] = true

	var exp_by_nid: PackedByteArray = PackedByteArray()
	exp_by_nid.resize(256)
	for nid_var in provinces_by_numeric_id.keys():
		var nid: int = int(nid_var)
		if nid > 0 and nid < 256:
			var pid_s: String = str(provinces_by_numeric_id[nid].get("id", ""))
			if exp_map.has(pid_s):
				exp_by_nid[nid] = 1

	var army_cells: Array[Vector2i] = []
	var armies_var: Variant = gs_node.call("get_country_armies", player_id)
	if typeof(armies_var) == TYPE_ARRAY:
		for a_var in (armies_var as Array):
			var a: Dictionary = a_var
			var uv_arr: Array = a.get("current_uv", [0.5, 0.5])
			var ax: int = clampi(int(round(float(uv_arr[0]) * float(N - 1))), 0, N - 1)
			var ay: int = clampi(int(round(float(uv_arr[1]) * float(N - 1))), 0, N - 1)
			army_cells.append(Vector2i(ax, ay))

	var exp_keys: Array = exp_map.keys()
	exp_keys.sort()
	var fog_key: String = "%s|%s|%s" % [player_id, str(exp_keys), str(army_cells)]
	if fog_key == _last_fog_key:
		return
	_last_fog_key = fog_key

	var is_land_arr := PackedByteArray()
	is_land_arr.resize(N * N)
	var land_exp_arr := PackedByteArray()
	land_exp_arr.resize(N * N)
	var dist := PackedFloat32Array()
	dist.resize(N * N)

	for idx in range(N * N):
		var nid: int = _fog_nid_grid[idx]
		if nid > 0 and nid < 256:
			is_land_arr[idx] = 1
			var e_ok: int = exp_by_nid[nid]
			land_exp_arr[idx] = e_ok
			dist[idx] = 0.0 if e_ok == 1 else INF_D
		else:
			is_land_arr[idx] = 0
			land_exp_arr[idx] = 0
			dist[idx] = INF_D

	for cell in army_cells:
		dist[cell.y * N + cell.x] = 0.0

	# Fast 2-pass Chamfer distance transform across 256x256 grid for smooth coastal & sea fog
	for fy in range(N):
		for fx in range(N):
			var idx: int = fy * N + fx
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
		for fx in range(N - 1, -1, -1):
			var idx: int = fy * N + fx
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

	for fy in range(N):
		for fx in range(N):
			var idx: int = fy * N + fx
			var val: float = 0.0
			if is_land_arr[idx] == 1:
				val = 1.0 if land_exp_arr[idx] == 1 else 0.0
			else:
				var d: float = dist[idx]
				if d <= SEA_REVEAL_INNER:
					val = 1.0
				elif d < SEA_REVEAL_OUTER:
					var t: float = (d - SEA_REVEAL_INNER) / (SEA_REVEAL_OUTER - SEA_REVEAL_INNER)
					val = 1.0 - (t * t * (3.0 - 2.0 * t))
				else:
					val = 0.0
			fog_image.set_pixel(fx, fy, Color(val, val, val, 1.0))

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

	const N: int = 72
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

		# Compute centroid and 2x2 covariance for PCA major/minor axes
		var sum_x: float = 0.0
		var sum_y: float = 0.0
		for idx in best_comp:
			sum_x += (float(idx % N) + 0.5) / float(N)
			sum_y += (float(int(idx / N)) + 0.5) / float(N)
		var cnt: float = float(best_comp.size())
		var mx: float = sum_x / cnt
		var my: float = sum_y / cnt

		var cxx: float = 0.0
		var cxy: float = 0.0
		var cyy: float = 0.0
		for idx in best_comp:
			var ux: float = (float(idx % N) + 0.5) / float(N) - mx
			var uy: float = (float(int(idx / N)) + 0.5) / float(N) - my
			cxx += ux * ux
			cxy += ux * uy
			cyy += uy * uy
		cxx /= cnt
		cxy /= cnt
		cyy /= cnt

		var angle_rad: float = 0.5 * atan2(2.0 * cxy, cxx - cyy)
		var dir: Vector2 = Vector2(cos(angle_rad), sin(angle_rad))
		if dir.x < 0.0:
			dir = -dir
		# Clamp steep angles so labels always remain legible left-to-right
		var deg: float = rad_to_deg(atan2(dir.y, dir.x))
		deg = clampf(deg, -52.0, 52.0)
		var clamped_rad: float = deg_to_rad(deg)
		dir = Vector2(cos(clamped_rad), sin(clamped_rad))
		var perp: Vector2 = Vector2(-dir.y, dir.x)

		var min_p: float = 1e9
		var max_p: float = -1e9
		var min_q: float = 1e9
		var max_q: float = -1e9
		var sum_mid_q: float = 0.0
		var mid_cnt: float = 0.0
		var sum_end_q: float = 0.0
		var end_cnt: float = 0.0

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
		for idx in best_comp:
			var dv := Vector2((float(idx % N) + 0.5) / float(N) - mx, (float(int(idx / N)) + 0.5) / float(N) - my)
			var p_rel: float = absf(dv.dot(dir) - p_mid) / p_half
			var q_proj: float = dv.dot(perp)
			if p_rel < 0.35:
				sum_mid_q += q_proj
				mid_cnt += 1.0
			elif p_rel > 0.65:
				sum_end_q += q_proj
				end_cnt += 1.0

		var bend_q: float = 0.0
		if mid_cnt > 0.0 and end_cnt > 0.0:
			bend_q = clampf((sum_mid_q / mid_cnt) - (sum_end_q / end_cnt), -p_half * 0.25, p_half * 0.25)

		# Snap center toward midpoint along major axis and gentle median perp offset
		var center_uv := Vector2(mx, my) + dir * p_mid + perp * (0.35 * bend_q)
		# Verify center_uv lies inside or close to the landmass; if not, snap to nearest pixel of best_comp
		var cgx: int = clampi(int(round(center_uv.x * float(N) - 0.5)), 0, N - 1)
		var cgy: int = clampi(int(round(center_uv.y * float(N) - 0.5)), 0, N - 1)
		if owner_grid[cgy * N + cgx] != oid:
			var best_d2: float = 1e9
			var snap_uv := center_uv
			for idx in best_comp:
				var puv := Vector2((float(idx % N) + 0.5) / float(N), (float(int(idx / N)) + 0.5) / float(N))
				var d2: float = puv.distance_squared_to(center_uv)
				if d2 < best_d2:
					best_d2 = d2
					snap_uv = puv
			center_uv = center_uv.lerp(snap_uv, 0.72)

		var major_span: float = clampf((max_p - min_p) * 0.84, 0.045, 0.55)
		var minor_span: float = clampf((max_q - min_q) * 0.65, 0.024, 0.24)
		layouts.append({
			"country_id": oid,
			"center_uv": center_uv,
			"dir_uv": dir,
			"perp_uv": perp,
			"angle_deg": deg,
			"major_span_uv": major_span,
			"minor_span_uv": minor_span,
			"bend_uv": bend_q,
			"pixel_count": best_comp.size(),
		})
	return layouts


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
			var scol: Color = _compute_province_mode_color(parent_pid, sub_owner, focus_country, gs, bio_override)
			sub_palette_image.set_pixel(snid, 0, scol)
		sub_palette_texture.update(sub_palette_image)

	palette_updated.emit()


func _compute_province_mode_color(pid: String, owner_id: String, focus_country: String, gs: Node, biome_override: String = "") -> Color:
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
			match best_res:
				"gold": return Color("#FACC15")
				"silver": return Color("#E2E8F0")
				"bronze": return Color("#D97706")
				"iron": return Color("#64748B")
				"marble": return Color("#F8FAFC")
				"timber": return Color("#16A34A")
				_: return Color("#9CA3AF")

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
			return "[color=#FACC15]■[/color] Золото  [color=#E2E8F0]■[/color] Серебро  [color=#D97706]■[/color] Бронза  [color=#64748B]■[/color] Железо  [color=#F8FAFC]■[/color] Мрамор  [color=#16A34A]■[/color] Лес"
		"army":
			return "Военный потенциал и гарнизоны: [color=#FDE047]■[/color] Слабый  →  [color=#F97316]■[/color] Средний  →  [color=#DC2626]■[/color] Сильный"
		"government":
			return "[color=#EAB308]■[/color] Басилея  [color=#9333EA]■[/color] Олигархия  [color=#B91C1C]■[/color] Тирания  [color=#2563EB]■[/color] Демократия  [color=#0D9488]■[/color] Федерация"
		"biomes":
			return "[color=#A9C47A]■[/color] Прибр. равнина  [color=#8BB563]■[/color] Долина  [color=#B8AD6E]■[/color] Холмы  [color=#628B56]■[/color] Нагорье  [color=#8D7F6E]■[/color] Хребты  [color=#9CC28C]■[/color] Острова"
		_:
			return ""
