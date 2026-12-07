class_name BuildingAssetsLibrary
extends RefCounted

## Builds reusable multi-material 3D Ancient Greek architectural building meshes
## for the Map Constructor and custom map rendering.

const BUILDING_DEFS := [
	{"id": "acropolis", "name": "Акрополь", "icon_id": "fortifications", "icon_lvl": 3, "default_scale": 1.15},
	{"id": "temple", "name": "Дорический храм", "icon_id": "temple", "icon_lvl": 2, "default_scale": 1.0},
	{"id": "polis_quarter", "name": "Полис / Квартал", "icon_id": "council_hall", "icon_lvl": 2, "default_scale": 1.0},
	{"id": "fortress", "name": "Крепость", "icon_id": "fortifications", "icon_lvl": 2, "default_scale": 1.05},
	{"id": "watchtower", "name": "Сторожевая башня", "icon_id": "fortifications", "icon_lvl": 1, "default_scale": 1.0},
	{"id": "harbor", "name": "Гавань и маяк", "icon_id": "harbor", "icon_lvl": 3, "default_scale": 1.1},
	{"id": "theater", "name": "Амфитеатр", "icon_id": "theater", "icon_lvl": 2, "default_scale": 1.0},
	{"id": "barracks", "name": "Казармы", "icon_id": "barracks", "icon_lvl": 2, "default_scale": 1.0},
	{"id": "farm_estate", "name": "Усадьба / Ферма", "icon_id": "farm", "icon_lvl": 2, "default_scale": 1.0},
	{"id": "mine_quarry", "name": "Рудник", "icon_id": "mine", "icon_lvl": 2, "default_scale": 1.0},
	{"id": "agora", "name": "Агора / Рынок", "icon_id": "market", "icon_lvl": 2, "default_scale": 1.0},
	{"id": "monument", "name": "Святилище / Руины", "icon_id": "sculptor_workshop", "icon_lvl": 2, "default_scale": 1.0},
]

const MAT_MARBLE := 0
const MAT_STONE := 1
const MAT_TERRACOTTA := 2
const MAT_WOOD := 3
const MAT_BRONZE := 4

var _meshes: Dictionary = {}
var _materials: Array[Material] = []
var _is_built: bool = false


func ensure_built() -> void:
	if _is_built:
		return
	_build_materials()
	for bd_var in BUILDING_DEFS:
		var bid := str((bd_var as Dictionary)["id"])
		_meshes[bid] = _build_building_mesh(bid)
	_is_built = true


func get_mesh(building_type: String) -> ArrayMesh:
	ensure_built()
	return _meshes.get(building_type, _meshes.get("temple")) as ArrayMesh


func get_def(building_type: String) -> Dictionary:
	for bd_var in BUILDING_DEFS:
		var bd: Dictionary = bd_var
		if str(bd["id"]) == building_type:
			return bd
	return BUILDING_DEFS[0]


func _build_materials() -> void:
	_materials.clear()

	var marble := StandardMaterial3D.new()
	marble.albedo_color = Color(0.93, 0.90, 0.82)
	marble.roughness = 0.48

	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.72, 0.67, 0.58)
	stone.roughness = 0.78

	var terra := StandardMaterial3D.new()
	terra.albedo_color = Color(0.74, 0.34, 0.22)
	terra.roughness = 0.65

	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.45, 0.30, 0.18)
	wood.roughness = 0.82

	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = Color(0.90, 0.72, 0.32)
	bronze.metallic = 0.72
	bronze.roughness = 0.32
	bronze.emission_enabled = true
	bronze.emission = Color(0.28, 0.18, 0.05)

	_materials = [marble, stone, terra, wood, bronze]


func _make_buckets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for _i in range(5):
		out.append({"v": PackedVector3Array(), "n": PackedVector3Array()})
	return out


func _append_box(b: Dictionary, center: Vector3, size: Vector3, rot_y: float = 0.0) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	var xf := Transform3D(Basis(Vector3.UP, rot_y), center)
	_append_prim(b, bm, xf)


func _append_cyl(b: Dictionary, center: Vector3, r_top: float, r_bot: float, h: float, segs: int = 10) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = segs
	_append_prim(b, cm, Transform3D(Basis.IDENTITY, center))


func _append_gable_roof(b: Dictionary, center: Vector3, width_x: float, height_y: float, depth_z: float, rot_y: float = 0.0) -> void:
	var hx := width_x * 0.5
	var hz := depth_z * 0.5
	var p_fl := Vector3(-hx, 0.0, hz)
	var p_fr := Vector3(hx, 0.0, hz)
	var p_ft := Vector3(0.0, height_y, hz)
	var p_bl := Vector3(-hx, 0.0, -hz)
	var p_br := Vector3(hx, 0.0, -hz)
	var p_bt := Vector3(0.0, height_y, -hz)

	var xf := Transform3D(Basis(Vector3.UP, rot_y), center)
	var tris := [
		[p_fl, p_fr, p_ft],
		[p_br, p_bl, p_bt],
		[p_fl, p_ft, p_bt], [p_fl, p_bt, p_bl],
		[p_fr, p_bt, p_ft], [p_fr, p_br, p_bt],
		[p_fl, p_bl, p_br], [p_fl, p_br, p_fr],
	]
	var dst_v: PackedVector3Array = b["v"]
	var dst_n: PackedVector3Array = b["n"]
	for tri in tris:
		var a: Vector3 = xf * (tri[0] as Vector3)
		var c0: Vector3 = xf * (tri[1] as Vector3)
		var c1: Vector3 = xf * (tri[2] as Vector3)
		var n := (c0 - a).cross(c1 - a).normalized()
		if n.length_squared() < 0.001:
			n = Vector3.UP
		dst_v.append(a); dst_v.append(c0); dst_v.append(c1)
		dst_n.append(n); dst_n.append(n); dst_n.append(n)


func _append_prim(b: Dictionary, pm: PrimitiveMesh, xf: Transform3D) -> void:
	var arr := pm.get_mesh_arrays()
	var sv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var sn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var si: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var dv: PackedVector3Array = b["v"]
	var dn: PackedVector3Array = b["n"]
	var nb := xf.basis.inverse().transposed()
	for idx in si:
		dv.append(xf * sv[idx])
		dn.append((nb * sn[idx]).normalized())


func _build_building_mesh(btype: String) -> ArrayMesh:
	var buckets := _make_buckets()
	match btype:
		"acropolis":
			_append_box(buckets[MAT_STONE], Vector3(0, 0.35, 0), Vector3(5.6, 0.7, 4.6))
			_append_box(buckets[MAT_MARBLE], Vector3(0, 0.85, 0), Vector3(4.8, 0.3, 3.8))
			_append_box(buckets[MAT_MARBLE], Vector3(0, 1.85, 0), Vector3(2.9, 1.7, 2.2))
			for ix in [-1.9, -0.95, 0.0, 0.95, 1.9]:
				for iz in [-1.5, 1.5]:
					_append_cyl(buckets[MAT_MARBLE], Vector3(ix, 1.85, iz), 0.16, 0.20, 1.7, 8)
			for iz in [-0.5, 0.5]:
				for ix in [-1.9, 1.9]:
					_append_cyl(buckets[MAT_MARBLE], Vector3(ix, 1.85, iz), 0.16, 0.20, 1.7, 8)
			_append_box(buckets[MAT_MARBLE], Vector3(0, 2.82, 0), Vector3(4.3, 0.25, 3.4))
			_append_gable_roof(buckets[MAT_TERRACOTTA], Vector3(0, 2.94, 0), 4.4, 0.95, 3.5, PI * 0.5)
			_append_cyl(buckets[MAT_BRONZE], Vector3(2.1, 3.9, 0), 0.06, 0.14, 0.55, 6)

		"temple":
			_append_box(buckets[MAT_MARBLE], Vector3(0, 0.25, 0), Vector3(3.8, 0.5, 4.6))
			_append_box(buckets[MAT_MARBLE], Vector3(0, 1.2, 0), Vector3(2.2, 1.4, 2.8))
			for ix in [-1.35, -0.45, 0.45, 1.35]:
				_append_cyl(buckets[MAT_MARBLE], Vector3(ix, 1.2, 1.85), 0.14, 0.18, 1.4, 8)
				_append_cyl(buckets[MAT_MARBLE], Vector3(ix, 1.2, -1.85), 0.14, 0.18, 1.4, 8)
			_append_box(buckets[MAT_MARBLE], Vector3(0, 2.02, 0), Vector3(3.3, 0.22, 4.1))
			_append_gable_roof(buckets[MAT_TERRACOTTA], Vector3(0, 2.13, 0), 3.4, 0.85, 4.2)
			_append_cyl(buckets[MAT_BRONZE], Vector3(0, 3.05, 1.95), 0.05, 0.10, 0.35, 6)

		"polis_quarter":
			_append_box(buckets[MAT_STONE], Vector3(0, 0.2, 0), Vector3(4.4, 0.4, 4.2))
			var houses := [
				[Vector3(-1.1, 0.4, -1.0), Vector3(1.6, 1.1, 1.4), 0.0],
				[Vector3(1.1, 0.4, -0.9), Vector3(1.4, 1.4, 1.5), 0.15],
				[Vector3(-1.0, 0.4, 1.0), Vector3(1.5, 1.0, 1.4), -0.1],
				[Vector3(1.15, 0.4, 1.1), Vector3(1.3, 1.2, 1.3), 0.0],
			]
			for h in houses:
				var pos: Vector3 = h[0]
				var sz: Vector3 = h[1]
				var ry: float = h[2]
				_append_box(buckets[MAT_MARBLE], pos + Vector3(0, sz.y * 0.5, 0), sz, ry)
				_append_gable_roof(buckets[MAT_TERRACOTTA], pos + Vector3(0, sz.y, 0), sz.x + 0.18, 0.55, sz.z + 0.18, ry)

		"fortress":
			_append_box(buckets[MAT_STONE], Vector3(0, 0.2, 0), Vector3(4.8, 0.4, 4.8))
			_append_box(buckets[MAT_STONE], Vector3(0, 1.0, -1.9), Vector3(3.8, 1.4, 0.55))
			_append_box(buckets[MAT_STONE], Vector3(0, 1.0, 1.9), Vector3(3.8, 1.4, 0.55))
			_append_box(buckets[MAT_STONE], Vector3(-1.9, 1.0, 0), Vector3(0.55, 1.4, 3.8))
			_append_box(buckets[MAT_STONE], Vector3(1.9, 1.0, 0), Vector3(0.55, 1.4, 3.8))
			for cx in [-1.95, 1.95]:
				for cz in [-1.95, 1.95]:
					_append_box(buckets[MAT_STONE], Vector3(cx, 1.35, cz), Vector3(1.05, 2.2, 1.05))
					_append_gable_roof(buckets[MAT_TERRACOTTA], Vector3(cx, 2.45, cz), 1.15, 0.5, 1.15)
			_append_box(buckets[MAT_WOOD], Vector3(0, 0.85, 2.15), Vector3(0.95, 1.1, 0.25))

		"watchtower":
			_append_box(buckets[MAT_STONE], Vector3(0, 0.35, 0), Vector3(2.2, 0.7, 2.2))
			_append_box(buckets[MAT_STONE], Vector3(0, 1.8, 0), Vector3(1.45, 2.4, 1.45))
			_append_box(buckets[MAT_WOOD], Vector3(0, 3.1, 0), Vector3(1.85, 0.4, 1.85))
			_append_cyl(buckets[MAT_BRONZE], Vector3(0, 3.55, 0), 0.38, 0.22, 0.5, 8)

		"harbor":
			_append_box(buckets[MAT_STONE], Vector3(0, 0.25, -0.5), Vector3(4.6, 0.5, 2.4))
			_append_box(buckets[MAT_WOOD], Vector3(0, 0.28, 1.9), Vector3(1.4, 0.32, 3.4))
			_append_box(buckets[MAT_MARBLE], Vector3(-1.1, 1.0, -0.6), Vector3(1.8, 1.0, 1.4))
			_append_gable_roof(buckets[MAT_TERRACOTTA], Vector3(-1.1, 1.5, -0.6), 1.95, 0.55, 1.55)
			# Lighthouse
			_append_cyl(buckets[MAT_MARBLE], Vector3(1.5, 1.6, -0.4), 0.45, 0.68, 2.4, 10)
			_append_cyl(buckets[MAT_BRONZE], Vector3(1.5, 3.05, -0.4), 0.38, 0.38, 0.55, 8)

		"theater":
			_append_box(buckets[MAT_STONE], Vector3(0, 0.15, 0), Vector3(4.6, 0.3, 4.2))
			_append_cyl(buckets[MAT_MARBLE], Vector3(0, 0.32, 0.6), 1.1, 1.1, 0.15, 14)
			for tier in range(4):
				var r := 1.4 + float(tier) * 0.48
				var h := 0.35 + float(tier) * 0.38
				var segs := 9
				for s in range(segs):
					var ang := lerpf(-PI * 0.85, -PI * 0.15, float(s) / float(segs - 1))
					var px := cos(ang) * r
					var pz := sin(ang) * r + 0.7
					_append_box(buckets[MAT_MARBLE], Vector3(px, h * 0.5 + 0.2, pz), Vector3(0.62, h, 0.55), -ang)

		"barracks":
			_append_box(buckets[MAT_STONE], Vector3(0, 0.2, 0), Vector3(4.6, 0.4, 4.0))
			_append_box(buckets[MAT_STONE], Vector3(0, 0.9, -1.2), Vector3(4.0, 1.1, 1.2))
			_append_gable_roof(buckets[MAT_TERRACOTTA], Vector3(0, 1.45, -1.2), 4.1, 0.55, 1.35, PI * 0.5)
			_append_box(buckets[MAT_STONE], Vector3(-1.45, 0.85, 0.6), Vector3(1.1, 1.0, 2.2))
			_append_gable_roof(buckets[MAT_TERRACOTTA], Vector3(-1.45, 1.35, 0.6), 1.2, 0.45, 2.3)
			_append_cyl(buckets[MAT_BRONZE], Vector3(1.2, 0.85, 0.7), 0.42, 0.42, 0.15, 10)

		"farm_estate":
			_append_box(buckets[MAT_STONE], Vector3(0, 0.15, 0), Vector3(4.4, 0.3, 3.8))
			_append_box(buckets[MAT_MARBLE], Vector3(-0.9, 0.8, -0.5), Vector3(1.9, 1.0, 1.5))
			_append_gable_roof(buckets[MAT_TERRACOTTA], Vector3(-0.9, 1.3, -0.5), 2.05, 0.55, 1.65)
			_append_cyl(buckets[MAT_STONE], Vector3(1.25, 0.95, -0.6), 0.65, 0.72, 1.4, 10)
			_append_cyl(buckets[MAT_TERRACOTTA], Vector3(1.25, 1.82, -0.6), 0.05, 0.75, 0.45, 10)
			_append_box(buckets[MAT_WOOD], Vector3(0.3, 0.45, 1.1), Vector3(2.8, 0.25, 0.25))

		"mine_quarry":
			_append_box(buckets[MAT_STONE], Vector3(0, 0.5, -0.7), Vector3(3.8, 1.0, 2.2))
			_append_box(buckets[MAT_STONE], Vector3(0, 1.2, -1.1), Vector3(2.8, 0.8, 1.4))
			_append_box(buckets[MAT_WOOD], Vector3(0, 0.75, 0.65), Vector3(1.3, 1.1, 0.25))
			_append_box(buckets[MAT_WOOD], Vector3(-0.6, 0.9, 1.1), Vector3(0.22, 1.4, 0.22))
			_append_box(buckets[MAT_WOOD], Vector3(0.6, 0.9, 1.1), Vector3(0.22, 1.4, 0.22))
			_append_box(buckets[MAT_BRONZE], Vector3(1.3, 0.35, 1.0), Vector3(0.8, 0.55, 0.7))

		"agora":
			_append_box(buckets[MAT_MARBLE], Vector3(0, 0.18, 0), Vector3(4.8, 0.36, 4.4))
			_append_box(buckets[MAT_MARBLE], Vector3(0, 0.85, -1.45), Vector3(4.0, 1.0, 1.0))
			for ix in [-1.6, -0.8, 0.0, 0.8, 1.6]:
				_append_cyl(buckets[MAT_MARBLE], Vector3(ix, 0.85, -0.75), 0.12, 0.14, 1.0, 8)
			_append_gable_roof(buckets[MAT_TERRACOTTA], Vector3(0, 1.38, -1.1), 4.1, 0.5, 1.65, PI * 0.5)
			_append_box(buckets[MAT_TERRACOTTA], Vector3(-1.1, 0.68, 0.9), Vector3(1.1, 0.55, 0.9))
			_append_box(buckets[MAT_WOOD], Vector3(1.1, 0.68, 0.9), Vector3(1.1, 0.55, 0.9))

		"monument", _:
			_append_box(buckets[MAT_STONE], Vector3(0, 0.25, 0), Vector3(2.8, 0.5, 2.8))
			_append_box(buckets[MAT_MARBLE], Vector3(0, 0.65, 0), Vector3(1.8, 0.35, 1.8))
			_append_cyl(buckets[MAT_MARBLE], Vector3(-0.6, 1.35, 0.4), 0.16, 0.18, 1.2, 8)
			_append_cyl(buckets[MAT_MARBLE], Vector3(0.65, 1.15, -0.35), 0.16, 0.18, 0.8, 8)
			_append_cyl(buckets[MAT_BRONZE], Vector3(0.0, 1.55, 0.0), 0.18, 0.28, 1.5, 8)

	var mesh := ArrayMesh.new()
	for m_idx in range(5):
		var b: Dictionary = buckets[m_idx]
		var verts: PackedVector3Array = b["v"]
		if verts.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = b["n"]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _materials[m_idx])
	return mesh
