class_name HopliteModelLibrary
extends RefCounted

## Loads Hoplite_Modular_UV.glb and PBR textures once, merges modular submeshes
## into optimized multi-surface ArrayMeshes, and builds faction-colored PBR material sets.

const GLB_PATH := "res://assets/Spartan_Hoplite_Production_Ready/Model/Hoplite_Modular_UV.glb"
const TEX_ROOT := "res://assets/Spartan_Hoplite_Production_Ready/Textures"
const PALETTES_PATH := "res://assets/Spartan_Hoplite_Production_Ready/Faction_Presets/Faction_Palettes.json"

const SLOT_ORDER := [
	"skin",       # 0
	"armor",      # 1
	"gold",       # 2
	"dark_metal", # 3
	"leather",    # 4
	"tunic",      # 5
	"cloak",      # 6
	"shield",     # 7
	"emblem",     # 8
]

const COUNTRY_TO_PRESET := {
	"sparta": "Sparta",
	"attica": "Athens",
	"macedonia": "Macedonia",
	"boeotia": "Thebes",
	"corinthia": "Corinth",
}

const EXTRA_PALETTES := {
	"laconia": {
		"cloak": "#D4521E", "crest": "#E2642B", "armor": "#A47438",
		"tunic": "#DDD2B8", "shield": "#885B37", "emblem": "#E8C97E", "symbol": "Lacedaemon"
	},
	"epirus": {
		"cloak": "#1E7D44", "crest": "#2B9A58", "armor": "#9B6E36",
		"tunic": "#DDD6C0", "shield": "#6E5538", "emblem": "#D7B45B", "symbol": "Molossian Hound"
	},
	"crete": {
		"cloak": "#0F7A9E", "crest": "#1CA0C9", "armor": "#B0823E",
		"tunic": "#E6DEC4", "shield": "#7B6141", "emblem": "#E8C97E", "symbol": "Labyrinth"
	},
	"thessaly": {
		"cloak": "#6C9A24", "crest": "#82B432", "armor": "#A4783A",
		"tunic": "#E2D7BC", "shield": "#7A5E3B", "emblem": "#E6C768", "symbol": "Horse"
	},
	"argolis": {
		"cloak": "#B82848", "crest": "#D4385A", "armor": "#AC7C3C",
		"tunic": "#E0D4B8", "shield": "#7A583A", "emblem": "#E8C56E", "symbol": "Lion"
	},
	"messenia": {
		"cloak": "#148763", "crest": "#1EA87C", "armor": "#966B36",
		"tunic": "#DDD4BA", "shield": "#6D543A", "emblem": "#D4B662", "symbol": "Spearhead"
	},
	"ionia": {
		"cloak": "#B83476", "crest": "#D6448C", "armor": "#B48642",
		"tunic": "#EAE1C8", "shield": "#8A6842", "emblem": "#F0CF72", "symbol": "Sunburst"
	},
	"rhodes": {
		"cloak": "#0E8E82", "crest": "#17B2A3", "armor": "#AE8242",
		"tunic": "#E6DEC4", "shield": "#82643E", "emblem": "#F2C94C", "symbol": "Helios Rose"
	},
	"phocis": {
		"cloak": "#B88A18", "crest": "#D9A826", "armor": "#AA7C3D",
		"tunic": "#E8DFC5", "shield": "#7E623F", "emblem": "#F4D470", "symbol": "Tripod"
	},
	"chalcidice_thrace": {
		"cloak": "#B35B12", "crest": "#D6711C", "armor": "#9E7038",
		"tunic": "#DCD0B4", "shield": "#735436", "emblem": "#E6BD5A", "symbol": "Trident"
	},
}

var is_loaded: bool = false
var body_mesh: ArrayMesh
var crest_mesh: ArrayMesh
var spear_mesh: ArrayMesh

var _preset_palettes: Dictionary = {}
var _slot_textures: Dictionary = {} # tex_folder -> { albedo, albedo_gray, normal, roughness, metallic }
var _faction_materials_cache: Dictionary = {} # country_id -> Dictionary of slot -> StandardMaterial3D


func ensure_loaded() -> bool:
	if is_loaded:
		return true

	_load_palettes()
	_load_pbr_textures()
	if not _build_merged_meshes():
		return false
	_build_spear_mesh()
	is_loaded = true
	return true


func _load_palettes() -> void:
	_preset_palettes.clear()
	var abs_p := ProjectSettings.globalize_path(PALETTES_PATH)
	if FileAccess.file_exists(abs_p):
		var f := FileAccess.open(abs_p, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if typeof(parsed) == TYPE_DICTIONARY:
				_preset_palettes = parsed as Dictionary


func get_faction_palette(country_id: String) -> Dictionary:
	if COUNTRY_TO_PRESET.has(country_id):
		var key: String = str(COUNTRY_TO_PRESET[country_id])
		if _preset_palettes.has(key):
			return _preset_palettes[key] as Dictionary
	if EXTRA_PALETTES.has(country_id):
		return EXTRA_PALETTES[country_id] as Dictionary
	return {
		"cloak": "#8F1717", "crest": "#9E1E1E", "armor": "#9A6A32",
		"tunic": "#D9CEB1", "shield": "#765B3A", "emblem": "#A8201B", "symbol": "Lambda"
	}


func _load_pbr_textures() -> void:
	_slot_textures.clear()
	var folders := ["Skin", "Bronze", "Gold", "Dark_Metal", "Leather", "Ivory_Cloth", "Red_Cloth", "Shield_Wood"]
	for folder in folders:
		var dir := "%s/%s" % [TEX_ROOT, folder]
		var alb_img := _load_raw_img("%s/Albedo.png" % dir)
		var nrm_img := _load_raw_img("%s/Normal.png" % dir)
		var rgh_img := _load_raw_img("%s/Roughness.png" % dir)
		var met_img := _load_raw_img("%s/Metallic.png" % dir)

		var entry: Dictionary = {}
		if alb_img != null:
			alb_img.generate_mipmaps()
			entry["albedo"] = ImageTexture.create_from_image(alb_img)

			# Luminance-preserving grayscale texture so faction colors tint cleanly without color-cancellation
			var gray := alb_img.duplicate() as Image
			var gw := gray.get_width()
			var gh := gray.get_height()
			for y in range(gh):
				for x in range(gw):
					var c := gray.get_pixel(x, y)
					var lum := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
					var val := clampf(lum * 1.45 + 0.32, 0.42, 1.0)
					gray.set_pixel(x, y, Color(val, val, val, 1.0))
			gray.generate_mipmaps()
			entry["albedo_gray"] = ImageTexture.create_from_image(gray)

		if nrm_img != null:
			nrm_img.generate_mipmaps()
			entry["normal"] = ImageTexture.create_from_image(nrm_img)
		if rgh_img != null:
			rgh_img.generate_mipmaps()
			entry["roughness"] = ImageTexture.create_from_image(rgh_img)
		if met_img != null:
			met_img.generate_mipmaps()
			entry["metallic"] = ImageTexture.create_from_image(met_img)

		_slot_textures[folder] = entry


func _load_raw_img(res_path: String) -> Image:
	var abs_p := ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(res_path) and not FileAccess.file_exists(abs_p):
		return null
	return Image.load_from_file(abs_p)


func _build_merged_meshes() -> bool:
	var abs_glb := ProjectSettings.globalize_path(GLB_PATH)
	if not FileAccess.file_exists(GLB_PATH) and not FileAccess.file_exists(abs_glb):
		push_warning("HopliteModelLibrary: missing GLB at %s" % GLB_PATH)
		return false

	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(abs_glb, state) != OK:
		push_warning("HopliteModelLibrary: failed to parse GLB %s" % abs_glb)
		return false

	var root := doc.generate_scene(state)
	if root == null:
		return false

	# GLB is exported Z-up (+Y forward). Rotate -90 deg around X and 180 deg around Y
	# so +Z becomes +Y (up) and +Y becomes +Z (facing camera/forward), feet grounded at y=0.
	var fix_basis := Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -PI * 0.5)
	var fix_xf := Transform3D(fix_basis, Vector3(0.0, -0.03, 0.0))

	var body_buckets: Dictionary = {}
	for sname in SLOT_ORDER:
		body_buckets[sname] = _make_empty_bucket()
	var crest_bucket := _make_empty_bucket()

	_collect_meshes_recursive(root, Transform3D.IDENTITY, fix_xf, body_buckets, crest_bucket)
	root.free()

	body_mesh = ArrayMesh.new()
	for sname in SLOT_ORDER:
		var b: Dictionary = body_buckets[sname]
		var verts: PackedVector3Array = b["verts"]
		if verts.is_empty():
			# Keep surface slot indices aligned with tiny degenerate triangle if empty
			verts.append(Vector3.ZERO); verts.append(Vector3.ZERO); verts.append(Vector3.ZERO)
			(b["norms"] as PackedVector3Array).append_array([Vector3.UP, Vector3.UP, Vector3.UP])
			(b["uvs"] as PackedVector2Array).append_array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = b["verts"]
		arrays[Mesh.ARRAY_NORMAL] = b["norms"]
		arrays[Mesh.ARRAY_TEX_UV] = b["uvs"]
		body_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	crest_mesh = ArrayMesh.new()
	if not (crest_bucket["verts"] as PackedVector3Array).is_empty():
		var c_arrays := []
		c_arrays.resize(Mesh.ARRAY_MAX)
		c_arrays[Mesh.ARRAY_VERTEX] = crest_bucket["verts"]
		c_arrays[Mesh.ARRAY_NORMAL] = crest_bucket["norms"]
		c_arrays[Mesh.ARRAY_TEX_UV] = crest_bucket["uvs"]
		crest_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, c_arrays)

	return body_mesh.get_surface_count() == SLOT_ORDER.size()


func _make_empty_bucket() -> Dictionary:
	return {
		"verts": PackedVector3Array(),
		"norms": PackedVector3Array(),
		"uvs": PackedVector2Array(),
	}


func _collect_meshes_recursive(
	node: Node,
	parent_xf: Transform3D,
	fix_xf: Transform3D,
	body_buckets: Dictionary,
	crest_bucket: Dictionary
) -> void:
	var local_xf := Transform3D.IDENTITY
	if node is Node3D:
		local_xf = parent_xf * (node as Node3D).transform

	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var nname: String = mi.name
			var full_xf := fix_xf * local_xf
			var nrm_basis := full_xf.basis.inverse().transposed()
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.mesh.surface_get_material(s)
				var mname := mat.resource_name if mat != null else ""
				var target_bucket: Dictionary
				if nname.begins_with("Red_Crest_Feather"):
					target_bucket = crest_bucket
				else:
					var slot := _classify_slot(nname, mname)
					target_bucket = body_buckets[slot]
				_append_mesh_surface(mi.mesh, s, full_xf, nrm_basis, target_bucket)

	for ch in node.get_children():
		_collect_meshes_recursive(ch, local_xf, fix_xf, body_buckets, crest_bucket)


func _classify_slot(node_name: String, mat_name: String) -> String:
	if node_name.begins_with("Cape_") or node_name.begins_with("Tunic_Red_Edge"):
		return "cloak"
	if node_name.begins_with("Shield_Emblem"):
		return "emblem"
	if node_name.begins_with("Shield_Wood") or node_name == "Shield_Face":
		return "shield"
	match mat_name:
		"Skin": return "skin"
		"Bronze": return "armor"
		"Gold": return "gold"
		"Dark_Metal": return "dark_metal"
		"Leather": return "leather"
		"Ivory_Cloth": return "tunic"
		"Red_Cloth": return "cloak"
		"Shield_Wood": return "shield"
		_: return "armor"


func _append_mesh_surface(
	mesh: Mesh,
	surf_idx: int,
	xf: Transform3D,
	nrm_basis: Basis,
	bucket: Dictionary
) -> void:
	var arrays := mesh.surface_get_arrays(surf_idx)
	if arrays.is_empty():
		return
	var src_v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var src_n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var src_uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var src_idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()

	var dst_v: PackedVector3Array = bucket["verts"]
	var dst_n: PackedVector3Array = bucket["norms"]
	var dst_uv: PackedVector2Array = bucket["uvs"]

	var has_n := src_n.size() == src_v.size()
	var has_uv := src_uv.size() == src_v.size()

	if not src_idx.is_empty():
		for i in src_idx:
			dst_v.append(xf * src_v[i])
			dst_n.append((nrm_basis * src_n[i]).normalized() if has_n else Vector3.UP)
			dst_uv.append(src_uv[i] if has_uv else Vector2.ZERO)
	else:
		for i in range(src_v.size()):
			dst_v.append(xf * src_v[i])
			dst_n.append((nrm_basis * src_n[i]).normalized() if has_n else Vector3.UP)
			dst_uv.append(src_uv[i] if has_uv else Vector2.ZERO)


func _build_spear_mesh() -> void:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	# Ashwood dory shaft + bronze spearhead + sauroter butt-spike (right hand around x=-0.35, z=0.05)
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.025
	shaft.bottom_radius = 0.028
	shaft.height = 2.45
	shaft.radial_segments = 8
	_append_prim_mesh(shaft, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.22, 0.0)), verts, norms)

	var tip := CylinderMesh.new()
	tip.top_radius = 0.002
	tip.bottom_radius = 0.048
	tip.height = 0.28
	tip.radial_segments = 6
	_append_prim_mesh(tip, Transform3D(Basis.IDENTITY, Vector3(0.0, 2.55, 0.0)), verts, norms)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	spear_mesh = ArrayMesh.new()
	spear_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


func _append_prim_mesh(pm: PrimitiveMesh, xf: Transform3D, dst_v: PackedVector3Array, dst_n: PackedVector3Array) -> void:
	var arrays := pm.get_mesh_arrays()
	var src_v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var src_n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var src_idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var nb := xf.basis.inverse().transposed()
	for idx in src_idx:
		dst_v.append(xf * src_v[idx])
		dst_n.append((nb * src_n[idx]).normalized())


func get_faction_materials(country_id: String) -> Dictionary:
	if _faction_materials_cache.has(country_id):
		return _faction_materials_cache[country_id] as Dictionary

	var pal := get_faction_palette(country_id)
	var cloak_col := Color.from_string(str(pal.get("cloak", "#8F1717")), Color.DARK_RED)
	var crest_col := Color.from_string(str(pal.get("crest", "#9E1E1E")), Color.RED)
	var armor_col := Color.from_string(str(pal.get("armor", "#9A6A32")), Color.GOLDENROD)
	var tunic_col := Color.from_string(str(pal.get("tunic", "#D9CEB1")), Color.IVORY)
	var shield_col := Color.from_string(str(pal.get("shield", "#765B3A")), Color.SADDLE_BROWN)
	var emblem_col := Color.from_string(str(pal.get("emblem", "#A8201B")), Color.GOLD)

	var mats: Dictionary = {
		"skin": _make_pbr_mat("Skin", Color.WHITE, false, 0.0, 0.65),
		"armor": _make_pbr_mat("Bronze", armor_col.lerp(Color.WHITE, 0.45), true, 0.85, 0.34),
		"gold": _make_pbr_mat("Gold", Color(1.0, 0.94, 0.78), false, 0.90, 0.26),
		"dark_metal": _make_pbr_mat("Dark_Metal", Color.WHITE, false, 0.85, 0.36),
		"leather": _make_pbr_mat("Leather", Color.WHITE, false, 0.0, 0.68),
		"tunic": _make_pbr_mat("Ivory_Cloth", tunic_col.lerp(Color.WHITE, 0.55), true, 0.0, 0.82),
		"cloak": _make_pbr_mat("Red_Cloth", cloak_col, true, 0.0, 0.80, cloak_col * 0.14),
		"shield": _make_pbr_mat("Shield_Wood", shield_col.lerp(Color.WHITE, 0.25), true, 0.12, 0.52),
		"emblem": _make_pbr_mat("Red_Cloth", emblem_col, true, 0.20, 0.42, emblem_col * 0.16),
		"crest": _make_pbr_mat("Red_Cloth", crest_col, true, 0.0, 0.76, crest_col * 0.18),
	}
	_faction_materials_cache[country_id] = mats
	return mats


func _make_pbr_mat(
	folder: String,
	tint: Color,
	use_gray_albedo: bool,
	metallic_val: float,
	rough_val: float,
	emission_col: Color = Color.BLACK
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var tset: Dictionary = _slot_textures.get(folder, {})
	if use_gray_albedo and tset.has("albedo_gray"):
		mat.albedo_texture = tset["albedo_gray"] as Texture2D
	elif tset.has("albedo"):
		mat.albedo_texture = tset["albedo"] as Texture2D
	mat.albedo_color = tint

	if tset.has("normal"):
		mat.normal_enabled = true
		mat.normal_texture = tset["normal"] as Texture2D
		mat.normal_scale = 0.85
	if tset.has("roughness"):
		mat.roughness_texture = tset["roughness"] as Texture2D
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.roughness = rough_val
	if tset.has("metallic"):
		mat.metallic_texture = tset["metallic"] as Texture2D
		mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.metallic = metallic_val
	if emission_col != Color.BLACK:
		mat.emission_enabled = true
		mat.emission = emission_col
	return mat


func create_hoplite_unit_node(country_id: String, has_general: bool, unit_scale: float = 2.05) -> Node3D:
	var container := Node3D.new()
	container.name = "HoplitePhalanx"
	if not ensure_loaded() or body_mesh == null:
		return container

	var mats := get_faction_materials(country_id)

	# Center hero hoplite + 2 flanking hoplites for a rich phalanx silhouette
	var offsets := [
		{"pos": Vector3(0.0, 0.0, 0.25), "scale": unit_scale, "crest": true},
		{"pos": Vector3(-1.35, 0.0, -0.55), "scale": unit_scale * 0.84, "crest": false},
		{"pos": Vector3(1.35, 0.0, -0.55), "scale": unit_scale * 0.84, "crest": false},
	]

	for i in range(offsets.size()):
		var cfg: Dictionary = offsets[i]
		var soldier := Node3D.new()
		soldier.name = "Soldier_%d" % i
		soldier.position = cfg["pos"] as Vector3
		var sc: float = float(cfg["scale"])
		soldier.scale = Vector3(sc, sc, sc)
		container.add_child(soldier)

		var body_mi := MeshInstance3D.new()
		body_mi.name = "Body"
		body_mi.mesh = body_mesh
		for s_idx in range(SLOT_ORDER.size()):
			var slot_key: String = SLOT_ORDER[s_idx]
			if mats.has(slot_key):
				body_mi.set_surface_override_material(s_idx, mats[slot_key] as Material)
		soldier.add_child(body_mi)

		if crest_mesh != null and crest_mesh.get_surface_count() > 0:
			var crest_mi := MeshInstance3D.new()
			crest_mi.name = "Crest"
			crest_mi.mesh = crest_mesh
			crest_mi.set_surface_override_material(0, mats["crest"] as Material)
			crest_mi.visible = bool(cfg["crest"]) and has_general
			soldier.add_child(crest_mi)

		if spear_mesh != null:
			var spear_mi := MeshInstance3D.new()
			spear_mi.name = "Spear"
			spear_mi.mesh = spear_mesh
			spear_mi.position = Vector3(-0.36, 0.02, 0.08)
			spear_mi.rotation = Vector3(0.10, 0.0, -0.05)
			spear_mi.set_surface_override_material(0, mats["armor"] as Material)
			soldier.add_child(spear_mi)

	return container
