class_name TerrainManager
extends Node3D

## Builds chunked LOD terrain meshes from real Copernicus DEM + GEBCO heightmap and OceanMesh.

signal terrain_ready

@export var chunk_parent_path: NodePath = NodePath("TerrainChunks")
@export var ocean_mesh_path: NodePath = NodePath("OceanMesh")

var coords: MapCoordinates
var heightmap_image: Image
var terrain_material: ShaderMaterial
var ocean_material: ShaderMaterial
var chunk_nodes: Array[MeshInstance3D] = []
var chunk_lod_meshes: Array[Dictionary] = []
var chunk_grid_x: int = 8
var chunk_grid_y: int = 8
var base_chunk_vertices: int = 257
var current_exaggeration: float = 1.8

var _raw_heights: PackedFloat32Array


func setup(p_coords: MapCoordinates, map_config: Dictionary, t_mat: ShaderMaterial, w_mat: ShaderMaterial) -> void:
	coords = p_coords
	terrain_material = t_mat
	ocean_material = w_mat

	var cgrid: Array = map_config.get("chunk_grid", [8, 8])
	chunk_grid_x = int(cgrid[0])
	chunk_grid_y = int(cgrid[1])
	base_chunk_vertices = int(map_config.get("chunk_vertices", 257))
	current_exaggeration = float(map_config.get("visual_elevation_exaggeration", 1.8))
	terrain_material.set_shader_parameter("elevation_exaggeration", current_exaggeration)

	var assets: Dictionary = map_config.get("assets", {})
	var raw_path: String = assets.get("heightmap_raw", "res://assets/map/heightmap_f32.raw")
	_load_heightmap_raw(raw_path)
	_build_ocean_mesh()
	_build_terrain_chunks()
	terrain_ready.emit()


func _load_heightmap_raw(raw_path: String) -> void:
	if not FileAccess.file_exists(raw_path):
		push_error("TerrainManager: missing heightmap raw file at %s" % raw_path)
		return
	var f := FileAccess.open(raw_path, FileAccess.READ)
	var byte_buf := f.get_buffer(f.get_length())
	_raw_heights = byte_buf.to_float32_array()
	heightmap_image = Image.create_from_data(coords.grid_width, coords.grid_height, false, Image.FORMAT_RF, byte_buf)


func sample_elevation_m(u: float, v: float) -> float:
	if _raw_heights.is_empty():
		return 0.0
	var uc := clampf(u, 0.0, 1.0)
	var vc := clampf(v, 0.0, 1.0)
	var fx := uc * float(coords.grid_width - 1)
	var fy := vc * float(coords.grid_height - 1)
	var x0 := int(floor(fx))
	var y0 := int(floor(fy))
	var x1 := mini(x0 + 1, coords.grid_width - 1)
	var y1 := mini(y0 + 1, coords.grid_height - 1)
	var tx := fx - float(x0)
	var ty := fy - float(y0)

	var h00 := _raw_heights[y0 * coords.grid_width + x0]
	var h10 := _raw_heights[y0 * coords.grid_width + x1]
	var h01 := _raw_heights[y1 * coords.grid_width + x0]
	var h11 := _raw_heights[y1 * coords.grid_width + x1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), ty)


func sample_world_y(u: float, v: float) -> float:
	var elev_m := sample_elevation_m(u, v)
	return coords.meters_to_world_y(elev_m) * current_exaggeration


func set_elevation_exaggeration(mult: float) -> void:
	current_exaggeration = clampf(mult, 0.5, 3.0)
	if terrain_material != null:
		terrain_material.set_shader_parameter("elevation_exaggeration", current_exaggeration)


func _build_ocean_mesh() -> void:
	var ocean_node := get_node_or_null(ocean_mesh_path) as MeshInstance3D
	if ocean_node == null:
		return
	var plane := PlaneMesh.new()
	plane.size = Vector2(coords.world_width, coords.world_height)
	plane.subdivide_width = 64
	plane.subdivide_depth = 64
	ocean_node.mesh = plane
	ocean_node.position = Vector3(0.0, 0.0, 0.0)
	ocean_node.material_override = ocean_material


func _build_terrain_chunks() -> void:
	var parent := get_node_or_null(chunk_parent_path)
	if parent == null:
		parent = self
	for c in chunk_nodes:
		c.queue_free()
	chunk_nodes.clear()
	chunk_lod_meshes.clear()

	# LOD vertex counts sharing exact corner & seam coordinates
	var lod0_v := mini(base_chunk_vertices, 129)
	var lod1_v := 65
	var lod2_v := 33

	for cy in range(chunk_grid_y):
		for cx in range(chunk_grid_x):
			var u0 := float(cx) / float(chunk_grid_x)
			var u1 := float(cx + 1) / float(chunk_grid_x)
			var v0 := float(cy) / float(chunk_grid_y)
			var v1 := float(cy + 1) / float(chunk_grid_y)

			var m0 := _build_chunk_mesh(u0, v0, u1, v1, lod0_v)
			var m1 := _build_chunk_mesh(u0, v0, u1, v1, lod1_v)
			var m2 := _build_chunk_mesh(u0, v0, u1, v1, lod2_v)

			var mi := MeshInstance3D.new()
			mi.name = "Chunk_%d_%d" % [cx, cy]
			mi.mesh = m1
			mi.material_override = terrain_material
			parent.add_child(mi)

			var center_xz := coords.uv_to_world_xz(0.5 * (u0 + u1), 0.5 * (v0 + v1))
			chunk_nodes.append(mi)
			chunk_lod_meshes.append({
				"center": Vector3(center_xz.x, 0.0, center_xz.y),
				"lod0": m0,
				"lod1": m1,
				"lod2": m2,
				"current_lod": 1
			})


func update_lod(camera_pos: Vector3, ortho_size: float) -> void:
	# Select LOD per chunk based on orthogonal zoom and distance to camera focus
	var target_lod := 2
	if ortho_size < 160.0:
		target_lod = 0
	elif ortho_size < 420.0:
		target_lod = 1

	for i in range(chunk_nodes.size()):
		var info: Dictionary = chunk_lod_meshes[i]
		var center_pos: Vector3 = info["center"]
		var dist: float = camera_pos.distance_to(center_pos)
		var lod: int = target_lod
		if target_lod == 0 and dist > ortho_size * 1.35:
			lod = 1
		if int(info["current_lod"]) != lod:
			info["current_lod"] = lod
			chunk_nodes[i].mesh = info["lod%d" % lod] as Mesh


func _build_chunk_mesh(u0: float, v0: float, u1: float, v1: float, verts_per_side: int) -> ArrayMesh:
	var n := verts_per_side
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	verts.resize(n * n)
	normals.resize(n * n)
	uvs.resize(n * n)
	indices.resize((n - 1) * (n - 1) * 6)

	var du := (u1 - u0) / float(n - 1)
	var dv := (v1 - v0) / float(n - 1)
	var eps_u := 1.0 / float(coords.grid_width)
	var eps_v := 1.0 / float(coords.grid_height)
	var cell_wx := coords.world_width * eps_u
	var cell_wz := coords.world_height * eps_v

	for iy in range(n):
		var v := v0 + float(iy) * dv
		for ix in range(n):
			var u := u0 + float(ix) * du
			var idx := iy * n + ix
			var xz := coords.uv_to_world_xz(u, v)
			var elev_m := sample_elevation_m(u, v)
			var wy := coords.meters_to_world_y(elev_m)
			verts[idx] = Vector3(xz.x, wy, xz.y)
			uvs[idx] = Vector2(u, v)

			var hL := coords.meters_to_world_y(sample_elevation_m(u - eps_u, v))
			var hR := coords.meters_to_world_y(sample_elevation_m(u + eps_u, v))
			var hU := coords.meters_to_world_y(sample_elevation_m(u, v - eps_v))
			var hD := coords.meters_to_world_y(sample_elevation_m(u, v + eps_v))
			var normal := Vector3(-(hR - hL) / (2.0 * cell_wx), 1.0, -(hD - hU) / (2.0 * cell_wz)).normalized()
			normals[idx] = normal

	var k := 0
	for iy in range(n - 1):
		for ix in range(n - 1):
			var i00 := iy * n + ix
			var i10 := i00 + 1
			var i01 := i00 + n
			var i11 := i01 + 1
			indices[k] = i00
			indices[k + 1] = i10
			indices[k + 2] = i11
			indices[k + 3] = i00
			indices[k + 4] = i11
			indices[k + 5] = i01
			k += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func sculpt_brush(uv: Vector2, mode: String, radius_uv: float, strength_m: float, flatten_target_m: float = 0.0) -> void:
	if _raw_heights.is_empty() or coords == null:
		return
	var gw := coords.grid_width
	var gh := coords.grid_height
	var cx := uv.x * float(gw - 1)
	var cy := uv.y * float(gh - 1)
	var r_px := maxf(2.0, radius_uv * float(gw - 1))
	var r_sq := r_px * r_px

	var x0 := clampi(int(floor(cx - r_px)), 1, gw - 2)
	var x1 := clampi(int(ceil(cx + r_px)), 1, gw - 2)
	var y0 := clampi(int(floor(cy - r_px)), 1, gh - 2)
	var y1 := clampi(int(ceil(cy + r_px)), 1, gh - 2)

	if mode == "smooth":
		var snap := PackedFloat32Array()
		var bw := x1 - x0 + 3
		var bh := y1 - y0 + 3
		snap.resize(bw * bh)
		for sy in range(bh):
			var gy := clampi(y0 - 1 + sy, 0, gh - 1)
			for sx in range(bw):
				var gx := clampi(x0 - 1 + sx, 0, gw - 1)
				snap[sy * bw + sx] = _raw_heights[gy * gw + gx]
		var alpha := clampf(absf(strength_m) / 120.0, 0.08, 0.75)
		for py in range(y0, y1 + 1):
			var dy := float(py) - cy
			var sy := py - (y0 - 1)
			for px in range(x0, x1 + 1):
				var dx := float(px) - cx
				var d_sq := dx * dx + dy * dy
				if d_sq > r_sq:
					continue
				var falloff := 1.0 - sqrt(d_sq) / r_px
				var sx := px - (x0 - 1)
				var avg := (
					snap[(sy - 1) * bw + sx] + snap[(sy + 1) * bw + sx] +
					snap[sy * bw + (sx - 1)] + snap[sy * bw + (sx + 1)] +
					snap[sy * bw + sx]
				) * 0.2
				var idx := py * gw + px
				_raw_heights[idx] = lerpf(_raw_heights[idx], avg, alpha * falloff)
	else:
		var flat_alpha := clampf(absf(strength_m) / 140.0, 0.08, 0.70)
		for py in range(y0, y1 + 1):
			var dy := float(py) - cy
			for px in range(x0, x1 + 1):
				var dx := float(px) - cx
				var d_sq := dx * dx + dy * dy
				if d_sq > r_sq:
					continue
				var d_norm := sqrt(d_sq) / r_px
				var falloff := 1.0 - d_norm * d_norm * (3.0 - 2.0 * d_norm)
				var idx := py * gw + px
				if mode == "raise":
					_raw_heights[idx] = clampf(_raw_heights[idx] + strength_m * falloff, -4500.0, 3600.0)
				elif mode == "lower":
					_raw_heights[idx] = clampf(_raw_heights[idx] - strength_m * falloff, -4500.0, 3600.0)
				elif mode == "flatten":
					_raw_heights[idx] = lerpf(_raw_heights[idx], flatten_target_m, flat_alpha * falloff)

	rebuild_chunks_in_uv_rect(
		clampf(uv.x - radius_uv, 0.0, 1.0),
		clampf(uv.y - radius_uv, 0.0, 1.0),
		clampf(uv.x + radius_uv, 0.0, 1.0),
		clampf(uv.y + radius_uv, 0.0, 1.0)
	)


func rebuild_chunks_in_uv_rect(u_min: float, v_min: float, u_max: float, v_max: float) -> void:
	if chunk_nodes.is_empty():
		return
	var lod0_v := mini(base_chunk_vertices, 129)
	var lod1_v := 65
	var lod2_v := 33
	var pad := 0.004
	for cy in range(chunk_grid_y):
		var v0 := float(cy) / float(chunk_grid_y)
		var v1 := float(cy + 1) / float(chunk_grid_y)
		if v1 + pad < v_min or v0 - pad > v_max:
			continue
		for cx in range(chunk_grid_x):
			var u0 := float(cx) / float(chunk_grid_x)
			var u1 := float(cx + 1) / float(chunk_grid_x)
			if u1 + pad < u_min or u0 - pad > u_max:
				continue
			var i := cy * chunk_grid_x + cx
			if i < 0 or i >= chunk_lod_meshes.size():
				continue
			var m0 := _build_chunk_mesh(u0, v0, u1, v1, lod0_v)
			var m1 := _build_chunk_mesh(u0, v0, u1, v1, lod1_v)
			var m2 := _build_chunk_mesh(u0, v0, u1, v1, lod2_v)
			var info: Dictionary = chunk_lod_meshes[i]
			info["lod0"] = m0
			info["lod1"] = m1
			info["lod2"] = m2
			var cur_lod := int(info.get("current_lod", 1))
			chunk_nodes[i].mesh = info["lod%d" % cur_lod] as Mesh


func save_heightmap_to_dir(dir_path: String) -> bool:
	if _raw_heights.is_empty():
		return false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	var f := FileAccess.open(ProjectSettings.globalize_path(dir_path.path_join("heightmap_f32.raw")), FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(_raw_heights.to_byte_array())
	return true


func load_heightmap_from_dir(dir_path: String) -> bool:
	var p := ProjectSettings.globalize_path(dir_path.path_join("heightmap_f32.raw"))
	if not FileAccess.file_exists(p):
		return false
	_load_heightmap_raw(p)
	_build_terrain_chunks()
	return true
