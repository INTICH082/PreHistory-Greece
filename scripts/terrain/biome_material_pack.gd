class_name BiomeMaterialPack
extends RefCounted

## Loads Ancient_Greece_Biome_Material_Pack PBR textures into Texture2DArrays,
## generates/paints/saves 6-channel terrain splatmaps, and provides brush swatches.

const PACK_TEX_ROOT := "res://assets/ancient_greece_biome_pack/Textures"
const PROPS_SPRITE_ROOT := "res://assets/ancient_greece_biome_pack/Props/Sprites"
const DEFAULT_SPLAT0_PATH := "res://assets/map/biome_splat_0.png"
const DEFAULT_SPLAT1_PATH := "res://assets/map/biome_splat_1.png"
const SPLAT_SIZE := 1024

const BIOME_MATERIALS := [
	{
		"index": 0,
		"id": "plains",
		"folder": "01_Plains",
		"name": "Равнина",
		"color": Color("#8BB563"),
	},
	{
		"index": 1,
		"id": "sandy_coast",
		"folder": "02_Sandy_Coast",
		"name": "Песчаный берег",
		"color": Color("#DEC488"),
	},
	{
		"index": 2,
		"id": "forested_highlands",
		"folder": "03_Forested_Highlands",
		"name": "Лесистое нагорье",
		"color": Color("#547D4B"),
	},
	{
		"index": 3,
		"id": "olive_groves",
		"folder": "04_Olive_Groves",
		"name": "Оливковые рощи",
		"color": Color("#99AE61"),
	},
	{
		"index": 4,
		"id": "mountains",
		"folder": "05_Mountains",
		"name": "Горы и скалы",
		"color": Color("#8B7E70"),
	},
	{
		"index": 5,
		"id": "hills",
		"folder": "06_Hills",
		"name": "Холмы",
		"color": Color("#B8A96B"),
	},
]

var albedo_array: Texture2DArray
var normal_array: Texture2DArray
var roughness_array: Texture2DArray
var height_array: Texture2DArray
var swatches: Array[ImageTexture] = []

var splat0_image: Image
var splat1_image: Image
var splat0_texture: ImageTexture
var splat1_texture: ImageTexture
var is_loaded: bool = false


func load_pack() -> bool:
	if is_loaded:
		return true

	var albedos: Array[Image] = []
	var normals: Array[Image] = []
	var roughs: Array[Image] = []
	var heights: Array[Image] = []
	swatches.clear()

	for m_var in BIOME_MATERIALS:
		var m: Dictionary = m_var
		var folder: String = str(m["folder"])
		var base := "%s/%s" % [PACK_TEX_ROOT, folder]

		var img_a := _load_img_fmt("%s/Albedo.png" % base, Image.FORMAT_RGB8, true)
		var img_n := _load_img_fmt("%s/Normal.png" % base, Image.FORMAT_RGB8, true)
		var img_r := _load_img_fmt("%s/Roughness.png" % base, Image.FORMAT_L8, true)
		var img_h := _load_img_fmt("%s/Height.png" % base, Image.FORMAT_L8, true)
		if img_a == null or img_n == null or img_r == null or img_h == null:
			push_warning("BiomeMaterialPack: failed to load texture set for %s" % folder)
			return false

		albedos.append(img_a)
		normals.append(img_n)
		roughs.append(img_r)
		heights.append(img_h)

		var thumb := img_a.duplicate() as Image
		thumb.resize(72, 72, Image.INTERPOLATE_BILINEAR)
		swatches.append(ImageTexture.create_from_image(thumb))

	albedo_array = Texture2DArray.new()
	if albedo_array.create_from_images(albedos) != OK:
		push_warning("BiomeMaterialPack: Texture2DArray albedo creation failed")
		return false

	normal_array = Texture2DArray.new()
	if normal_array.create_from_images(normals) != OK:
		push_warning("BiomeMaterialPack: Texture2DArray normal creation failed")
		return false

	roughness_array = Texture2DArray.new()
	if roughness_array.create_from_images(roughs) != OK:
		push_warning("BiomeMaterialPack: Texture2DArray roughness creation failed")
		return false

	height_array = Texture2DArray.new()
	if height_array.create_from_images(heights) != OK:
		push_warning("BiomeMaterialPack: Texture2DArray height creation failed")
		return false

	is_loaded = true
	return true


func _load_img_fmt(res_path: String, target_fmt: Image.Format, with_mipmaps: bool) -> Image:
	var abs_path := ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(res_path) and not FileAccess.file_exists(abs_path):
		return null
	var img := Image.load_from_file(abs_path)
	if img == null:
		return null
	if img.get_format() != target_fmt:
		img.convert(target_fmt)
	if with_mipmaps and not img.has_mipmaps():
		img.generate_mipmaps()
	return img


func init_splats(terrain_manager: TerrainManager, map_config: Dictionary) -> void:
	if FileAccess.file_exists(DEFAULT_SPLAT0_PATH) and FileAccess.file_exists(DEFAULT_SPLAT1_PATH):
		var s0 := Image.load_from_file(ProjectSettings.globalize_path(DEFAULT_SPLAT0_PATH))
		var s1 := Image.load_from_file(ProjectSettings.globalize_path(DEFAULT_SPLAT1_PATH))
		if s0 != null and s1 != null and s0.get_width() == s1.get_width() and s0.get_height() == s1.get_height():
			if s0.get_format() != Image.FORMAT_RGBA8:
				s0.convert(Image.FORMAT_RGBA8)
			if s1.get_format() != Image.FORMAT_RGBA8:
				s1.convert(Image.FORMAT_RGBA8)
			splat0_image = s0
			splat1_image = s1
			splat0_texture = ImageTexture.create_from_image(splat0_image)
			splat1_texture = ImageTexture.create_from_image(splat1_image)
			return

	generate_splats_from_map(terrain_manager, map_config)


func generate_splats_from_map(terrain_manager: TerrainManager, map_config: Dictionary) -> void:
	var assets: Dictionary = map_config.get("assets", {})
	var biome_img := _load_raw_img(str(assets.get("biome_map", "res://assets/map/biome_map.png")))
	if biome_img == null:
		biome_img = _load_raw_img("res://assets/map/biome_map.png")
	var water_img := _load_raw_img(str(assets.get("water_data", "res://assets/map/water_data.png")))
	var norm_img := _load_raw_img(str(assets.get("normal_map", "res://assets/map/normal_map.png")))

	splat0_image = Image.create(SPLAT_SIZE, SPLAT_SIZE, false, Image.FORMAT_RGBA8)
	splat1_image = Image.create(SPLAT_SIZE, SPLAT_SIZE, false, Image.FORMAT_RGBA8)

	var b_cols: Array[Vector3] = [
		Vector3(169.0 / 255.0, 196.0 / 255.0, 122.0 / 255.0), # 0: coastal_plain
		Vector3(139.0 / 255.0, 181.0 / 255.0, 99.0 / 255.0),  # 1: fertile_valley
		Vector3(184.0 / 255.0, 173.0 / 255.0, 110.0 / 255.0), # 2: mediterranean_hills
		Vector3(98.0 / 255.0, 139.0 / 255.0, 86.0 / 255.0),   # 3: forested_highlands
		Vector3(141.0 / 255.0, 127.0 / 255.0, 110.0 / 255.0), # 4: mountain_ridge
		Vector3(156.0 / 255.0, 194.0 / 255.0, 140.0 / 255.0), # 5: island_archipelago
	]

	var bw := biome_img.get_width() if biome_img != null else 0
	var bh := biome_img.get_height() if biome_img != null else 0
	var ww := water_img.get_width() if water_img != null else 0
	var wh := water_img.get_height() if water_img != null else 0
	var nw := norm_img.get_width() if norm_img != null else 0
	var nh := norm_img.get_height() if norm_img != null else 0

	var bytes0 := PackedByteArray()
	var bytes1 := PackedByteArray()
	bytes0.resize(SPLAT_SIZE * SPLAT_SIZE * 4)
	bytes1.resize(SPLAT_SIZE * SPLAT_SIZE * 4)

	for py in range(SPLAT_SIZE):
		var v := (float(py) + 0.5) / float(SPLAT_SIZE)
		for px in range(SPLAT_SIZE):
			var u := (float(px) + 0.5) / float(SPLAT_SIZE)

			var elev := terrain_manager.sample_elevation_m(u, v) if terrain_manager != null else 100.0
			var coast_sdf := 0.75
			if water_img != null:
				var wx := clampi(int(u * float(ww)), 0, ww - 1)
				var wy := clampi(int(v * float(wh)), 0, wh - 1)
				coast_sdf = water_img.get_pixel(wx, wy).b

			var slope := 0.0
			if norm_img != null:
				var nx_i := clampi(int(u * float(nw)), 0, nw - 1)
				var ny_i := clampi(int(v * float(nh)), 0, nh - 1)
				var nc := norm_img.get_pixel(nx_i, ny_i)
				var gx := nc.r * 2.0 - 1.0
				var gy := nc.g * 2.0 - 1.0
				slope = clampf(sqrt(gx * gx + gy * gy) * 1.4, 0.0, 1.0)

			var bio_id := 2
			if biome_img != null:
				var bx := clampi(int(u * float(bw)), 0, bw - 1)
				var by := clampi(int(v * float(bh)), 0, bh - 1)
				var bc := biome_img.get_pixel(bx, by)
				var bv := Vector3(bc.r, bc.g, bc.b)
				var best_d := 99.0
				for bi in range(6):
					var d := bv.distance_squared_to(b_cols[bi])
					if d < best_d:
						best_d = d
						bio_id = bi

			# Organic dual-sine variation for natural olive/hill mottling
			var org := 0.5 + 0.28 * sin(u * 47.0 + cos(v * 39.0)) + 0.22 * cos(v * 61.0 - sin(u * 53.0))
			org = clampf(org, 0.0, 1.0)

			var w0 := 0.0 # Plains
			var w1 := 0.0 # Sandy Coast
			var w2 := 0.0 # Forested Highlands
			var w3 := 0.0 # Olive Groves
			var w4 := 0.0 # Mountains
			var w5 := 0.0 # Hills

			match bio_id:
				0: # coastal_plain
					w0 = 0.65
					w3 = 0.25 * org
					w5 = 0.15 * (1.0 - org)
				1: # fertile_valley
					w0 = 0.52 + 0.18 * (1.0 - org)
					w3 = 0.34 + 0.18 * org
					w5 = 0.08
				2: # mediterranean_hills
					w5 = 0.64
					w3 = 0.22 * org
					w0 = 0.14 * (1.0 - org)
				3: # forested_highlands
					w2 = 0.82
					w5 = 0.18
				4: # mountain_ridge
					w4 = 0.85
					w5 = 0.15
				5: # island_archipelago
					w5 = 0.45
					w3 = 0.35 * org
					w1 = 0.22 * (1.0 - org)

			# Coastal sandy beaches along shoreline
			if coast_sdf < 0.565:
				var beach_w := clampf((0.565 - coast_sdf) / 0.075, 0.0, 1.0) * (1.0 - clampf((slope - 0.15) * 3.0, 0.0, 1.0))
				w1 = maxf(w1, beach_w * 0.92)
				var keep := 1.0 - beach_w * 0.78
				w0 *= keep; w2 *= keep; w3 *= keep; w4 *= keep; w5 *= keep

			# Steep slopes & high peaks transition smoothly to rocky mountain material
			var rock_w := clampf((slope - 0.22) * 2.2, 0.0, 0.90)
			if elev > 850.0:
				rock_w = maxf(rock_w, clampf((elev - 850.0) / 700.0, 0.0, 0.95))
			if rock_w > 0.02:
				var keep_r := 1.0 - rock_w
				w0 *= keep_r; w1 *= keep_r; w2 *= keep_r; w3 *= keep_r; w5 *= keep_r
				w4 = maxf(w4, rock_w)

			var total := w0 + w1 + w2 + w3 + w4 + w5
			if total < 0.0001:
				w0 = 1.0
				total = 1.0
			var inv := 255.0 / total
			var off := (py * SPLAT_SIZE + px) * 4
			bytes0[off] = clampi(int(round(w0 * inv)), 0, 255)
			bytes0[off + 1] = clampi(int(round(w1 * inv)), 0, 255)
			bytes0[off + 2] = clampi(int(round(w2 * inv)), 0, 255)
			bytes0[off + 3] = clampi(int(round(w3 * inv)), 0, 255)
			bytes1[off] = clampi(int(round(w4 * inv)), 0, 255)
			bytes1[off + 1] = clampi(int(round(w5 * inv)), 0, 255)
			bytes1[off + 2] = 0
			bytes1[off + 3] = 255

	splat0_image.set_data(SPLAT_SIZE, SPLAT_SIZE, false, Image.FORMAT_RGBA8, bytes0)
	splat1_image.set_data(SPLAT_SIZE, SPLAT_SIZE, false, Image.FORMAT_RGBA8, bytes1)

	if splat0_texture == null:
		splat0_texture = ImageTexture.create_from_image(splat0_image)
	else:
		splat0_texture.update(splat0_image)

	if splat1_texture == null:
		splat1_texture = ImageTexture.create_from_image(splat1_image)
	else:
		splat1_texture.update(splat1_image)


func apply_to_terrain_material(mat: ShaderMaterial) -> void:
	if mat == null or not is_loaded:
		return
	mat.set_shader_parameter("biome_albedo_arr", albedo_array)
	mat.set_shader_parameter("biome_normal_arr", normal_array)
	mat.set_shader_parameter("biome_roughness_arr", roughness_array)
	mat.set_shader_parameter("biome_height_arr", height_array)
	mat.set_shader_parameter("splat_0_tex", splat0_texture)
	mat.set_shader_parameter("splat_1_tex", splat1_texture)
	mat.set_shader_parameter("has_biome_pack", true)


func paint_brush(uv: Vector2, biome_slot: int, radius_uv: float, strength: float, softness: float = 0.65) -> void:
	if splat0_image == null or splat1_image == null:
		return
	if biome_slot < 0 or biome_slot > 5:
		return

	var w := splat0_image.get_width()
	var h := splat0_image.get_height()
	var cx := uv.x * float(w)
	var cy := uv.y * float(h)
	var r_px := maxf(1.0, radius_uv * float(w))
	var r_sq := r_px * r_px
	var power := lerpf(4.0, 1.0, clampf(softness, 0.0, 1.0))

	var x0 := clampi(int(floor(cx - r_px)), 0, w - 1)
	var x1 := clampi(int(ceil(cx + r_px)), 0, w - 1)
	var y0 := clampi(int(floor(cy - r_px)), 0, h - 1)
	var y1 := clampi(int(ceil(cy + r_px)), 0, h - 1)

	for py in range(y0, y1 + 1):
		var dy := (float(py) + 0.5) - cy
		for px in range(x0, x1 + 1):
			var dx := (float(px) + 0.5) - cx
			var d_sq := dx * dx + dy * dy
			if d_sq > r_sq:
				continue
			var d_norm := sqrt(d_sq) / r_px
			var falloff := clampf(1.0 - pow(d_norm, power), 0.0, 1.0)
			var amt := clampf(strength * falloff, 0.0, 1.0)
			if amt <= 0.001:
				continue

			var c0 := splat0_image.get_pixel(px, py)
			var c1 := splat1_image.get_pixel(px, py)
			var weights := [c0.r, c0.g, c0.b, c0.a, c1.r, c1.g]
			var keep := 1.0 - amt
			for i in range(6):
				weights[i] *= keep
			weights[biome_slot] += amt

			var sum_w := 0.0
			for i in range(6):
				sum_w += weights[i]
			if sum_w > 0.0001:
				for i in range(6):
					weights[i] /= sum_w

			splat0_image.set_pixel(px, py, Color(weights[0], weights[1], weights[2], weights[3]))
			splat1_image.set_pixel(px, py, Color(weights[4], weights[5], 0.0, 1.0))

	splat0_texture.update(splat0_image)
	splat1_texture.update(splat1_image)


func smooth_splats_in_brush(uv: Vector2, radius_uv: float, strength: float) -> void:
	if splat0_image == null or splat1_image == null:
		return
	var w := splat0_image.get_width()
	var h := splat0_image.get_height()
	var cx := uv.x * float(w)
	var cy := uv.y * float(h)
	var r_px := maxf(1.5, radius_uv * float(w))
	var r_sq := r_px * r_px

	var x0 := clampi(int(floor(cx - r_px)), 1, w - 2)
	var x1 := clampi(int(ceil(cx + r_px)), 1, w - 2)
	var y0 := clampi(int(floor(cy - r_px)), 1, h - 2)
	var y1 := clampi(int(ceil(cy + r_px)), 1, h - 2)

	var copy0 := splat0_image.duplicate() as Image
	var copy1 := splat1_image.duplicate() as Image

	for py in range(y0, y1 + 1):
		var dy := (float(py) + 0.5) - cy
		for px in range(x0, x1 + 1):
			var dx := (float(px) + 0.5) - cx
			var d_sq := dx * dx + dy * dy
			if d_sq > r_sq:
				continue
			var avg0 := Color(0, 0, 0, 0)
			var avg1 := Color(0, 0, 0, 0)
			for oy in range(-1, 2):
				for ox in range(-1, 2):
					avg0 += copy0.get_pixel(px + ox, py + oy)
					avg1 += copy1.get_pixel(px + ox, py + oy)
			avg0 /= 9.0
			avg1 /= 9.0
			var c0 := copy0.get_pixel(px, py).lerp(avg0, strength * 0.65)
			var c1 := copy1.get_pixel(px, py).lerp(avg1, strength * 0.65)
			c1.a = 1.0
			splat0_image.set_pixel(px, py, c0)
			splat1_image.set_pixel(px, py, c1)

	splat0_texture.update(splat0_image)
	splat1_texture.update(splat1_image)


func get_dominant_biome_slot_at_uv(uv: Vector2) -> int:
	if splat0_image == null or splat1_image == null:
		return 0
	var px := clampi(int(clampf(uv.x, 0.0, 0.9999) * float(splat0_image.get_width())), 0, splat0_image.get_width() - 1)
	var py := clampi(int(clampf(uv.y, 0.0, 0.9999) * float(splat0_image.get_height())), 0, splat0_image.get_height() - 1)
	var c0 := splat0_image.get_pixel(px, py)
	var c1 := splat1_image.get_pixel(px, py)
	var weights := [c0.r, c0.g, c0.b, c0.a, c1.r, c1.g]
	var best_idx := 0
	var best_val := -1.0
	for i in range(6):
		if weights[i] > best_val:
			best_val = weights[i]
			best_idx = i
	return best_idx


func save_splats_to_dir(dir_path: String) -> bool:
	if splat0_image == null or splat1_image == null:
		return false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	var e0 := splat0_image.save_png(ProjectSettings.globalize_path(dir_path.path_join("biome_splat_0.png")))
	var e1 := splat1_image.save_png(ProjectSettings.globalize_path(dir_path.path_join("biome_splat_1.png")))
	return e0 == OK and e1 == OK


func load_splats_from_dir(dir_path: String) -> bool:
	var p0 := ProjectSettings.globalize_path(dir_path.path_join("biome_splat_0.png"))
	var p1 := ProjectSettings.globalize_path(dir_path.path_join("biome_splat_1.png"))
	if not FileAccess.file_exists(p0) or not FileAccess.file_exists(p1):
		return false
	var s0 := Image.load_from_file(p0)
	var s1 := Image.load_from_file(p1)
	if s0 == null or s1 == null:
		return false
	if s0.get_format() != Image.FORMAT_RGBA8:
		s0.convert(Image.FORMAT_RGBA8)
	if s1.get_format() != Image.FORMAT_RGBA8:
		s1.convert(Image.FORMAT_RGBA8)
	splat0_image = s0
	splat1_image = s1
	if splat0_texture == null:
		splat0_texture = ImageTexture.create_from_image(splat0_image)
	else:
		splat0_texture.update(splat0_image)
	if splat1_texture == null:
		splat1_texture = ImageTexture.create_from_image(splat1_image)
	else:
		splat1_texture.update(splat1_image)
	return true


func _load_raw_img(path: String) -> Image:
	if path.is_empty():
		return null
	var abs_p := ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(path) and not FileAccess.file_exists(abs_p):
		return null
	return Image.load_from_file(abs_p)
