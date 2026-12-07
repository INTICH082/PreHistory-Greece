shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_relief_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_map_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D water_data_tex : filter_linear_mipmap;
uniform sampler2D terrain_detail_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D fog_clouds_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D territory_id_tex : filter_nearest;
uniform sampler2D subprovince_id_tex : filter_nearest;
uniform sampler2D subprovince_palette_tex : source_color, filter_nearest;
uniform sampler2D subprovince_siege_tex : source_color, filter_nearest;
uniform sampler2D subprovince_borders_tex : filter_linear_mipmap;
uniform sampler2D fog_mask_tex : filter_linear, repeat_disable;

uniform sampler2DArray biome_albedo_arr : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray biome_normal_arr : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray biome_roughness_arr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray biome_height_arr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D splat_0_tex : filter_linear, repeat_disable;
uniform sampler2D splat_1_tex : filter_linear, repeat_disable;
uniform bool has_biome_pack = false;
uniform float biome_uv_scale = 38.0;
uniform float biome_height_contrast = 0.28;
uniform float biome_relief_tint = 0.24;

uniform bool brush_active = false;
uniform vec2 brush_uv = vec2(0.5);
uniform float brush_radius_uv = 0.025;
uniform vec4 brush_color : source_color = vec4(0.98, 0.84, 0.36, 0.92);

uniform bool has_water_data = false;
uniform bool has_terrain_detail = false;
uniform bool has_fog_clouds = false;
uniform bool use_fog = false;

uniform vec4 fog_shadow_color : source_color = vec4(0.08, 0.10, 0.14, 1.0);
uniform vec4 fog_mid_color : source_color = vec4(0.16, 0.20, 0.26, 1.0);
uniform vec4 fog_crest_color : source_color = vec4(0.28, 0.33, 0.40, 1.0);
uniform float fog_opacity = 0.94;

uniform float political_opacity : hint_range(0.0, 1.0) = 0.44;
uniform float border_opacity : hint_range(0.0, 1.0) = 0.92;
uniform float sub_border_opacity : hint_range(0.0, 1.0) = 0.48;
uniform float coast_line_opacity : hint_range(0.0, 1.0) = 0.22;
uniform int selected_territory_id = 0;
uniform int hovered_territory_id = 0;
uniform int selected_subprovince_id = 0;
uniform int hovered_subprovince_id = 0;
uniform int ai_active_territory_id = 0;
uniform float elevation_exaggeration = 1.0;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float sample_cloud_mist(vec2 uv) {
	if (has_fog_clouds) {
		vec2 uv1 = uv * 2.4 + vec2(TIME * 0.0045, TIME * 0.0020);
		vec2 uv2 = uv * 4.7 + vec2(-TIME * 0.0032, TIME * 0.0026);
		float c1 = texture(fog_clouds_tex, uv1).r;
		float c2 = texture(fog_clouds_tex, uv2).g;
		float c3 = texture(fog_clouds_tex, uv * 8.5 + vec2(c1 * 0.12, c2 * 0.12)).b;
		return c1 * 0.50 + c2 * 0.32 + c3 * 0.18;
	}
	return 0.5;
}

vec3 sample_sub_palette(vec2 uv) {
	vec4 s = texture(subprovince_id_tex, uv);
	int sid = int(round(s.r * 255.0)) + int(round(s.g * 255.0)) * 256;
	if (s.a < 0.5 || sid <= 0) {
		return vec3(-1.0);
	}
	float pal_u = (float(sid) + 0.5) / 256.0;
	return texture(subprovince_palette_tex, vec2(pal_u, 0.5)).rgb;
}

vec3 sample_smooth_political_color(vec2 uv, vec3 fallback_col) {
	vec2 tex_sz = vec2(textureSize(subprovince_id_tex, 0));
	vec2 inv_sz = 1.0 / max(tex_sz, vec2(1.0));
	vec2 f = fract(uv * tex_sz - 0.5);
	vec2 base_uv = (floor(uv * tex_sz - 0.5) + 0.5) * inv_sz;

	vec3 c00 = sample_sub_palette(base_uv);
	vec3 c10 = sample_sub_palette(base_uv + vec2(inv_sz.x, 0.0));
	vec3 c01 = sample_sub_palette(base_uv + vec2(0.0, inv_sz.y));
	vec3 c11 = sample_sub_palette(base_uv + inv_sz);

	if (c00.x < 0.0) c00 = fallback_col;
	if (c10.x < 0.0) c10 = fallback_col;
	if (c01.x < 0.0) c01 = fallback_col;
	if (c11.x < 0.0) c11 = fallback_col;

	return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}

void vertex() {
	VERTEX.y *= elevation_exaggeration;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 edge_d = min(UV, vec2(1.0) - UV);
	if (min(edge_d.x, edge_d.y) < 0.002) {
		discard;
	}

	float coast_sdf = 0.0;
	if (has_water_data) {
		coast_sdf = texture(water_data_tex, UV).b;
		// Discard open-sea underwater terrain mesh so OceanMesh handles smooth outer edge fade onto the desk
		if (coast_sdf < 0.45) {
			discard;
		}
	}

	vec3 relief_col = texture(albedo_relief_tex, UV).rgb;
	vec3 n_map = texture(normal_map_tex, UV).rgb;
	vec3 sdf = texture(subprovince_borders_tex, UV).rgb;

	vec4 sub_sample = texture(subprovince_id_tex, UV);
	int sub_id = int(round(sub_sample.r * 255.0)) + int(round(sub_sample.g * 255.0)) * 256;
	vec4 macro_sample = texture(territory_id_tex, UV);
	int macro_id = int(round(macro_sample.r * 255.0)) + int(round(macro_sample.g * 255.0)) * 256;
	bool is_land = sub_sample.a > 0.5 && sub_id > 0;
	float smooth_land = is_land ? 1.0 : 0.0;
	if (has_water_data) {
		float fw_c = max(fwidth(coast_sdf), 0.005);
		smooth_land = smoothstep(0.492 - fw_c, 0.504 + fw_c, coast_sdf);
	}

	// Micro-detail grain & normal perturbation to eliminate zoomed-in pixelation
	float micro_grain = 0.0;
	if (has_terrain_detail) {
		vec4 d1 = texture(terrain_detail_tex, UV * 34.0);
		vec4 d2 = texture(terrain_detail_tex, UV * 92.0);
		micro_grain = ((d1.a * 0.58 + d2.a * 0.42) - 0.5);
		vec2 dn = ((d1.rg * 2.0 - 1.0) * 0.55 + (d2.rg * 2.0 - 1.0) * 0.45) * 0.24;
		vec3 base_n = n_map * 2.0 - 1.0;
		n_map = normalize(vec3(base_n.xy + dn, base_n.z)) * 0.5 + 0.5;
	} else {
		micro_grain = noise2d(UV * 420.0) - 0.5;
	}

	vec3 final_col = relief_col;
	float final_roughness = 0.86;
	if (smooth_land > 0.01) {
		float macro_var = noise2d(UV * 42.0) - 0.5;
		float h_norm = clamp((v_world_pos.y / max(elevation_exaggeration, 0.25)) / 10.5, 0.0, 1.0);
		float slope = clamp(length(n_map.xy * 2.0 - vec2(1.0)) * 1.4, 0.0, 1.0);

		vec3 natural_relief = relief_col;
		if (has_biome_pack) {
			vec4 sp0 = texture(splat_0_tex, UV);
			vec4 sp1 = texture(splat_1_tex, UV);
			float w[6];
			w[0] = sp0.r;
			w[1] = sp0.g;
			w[2] = sp0.b;
			w[3] = sp0.a;
			w[4] = sp1.r;
			w[5] = sp1.g;

			vec2 tiled_uv = UV * biome_uv_scale;
			float h_vals[6];
			float max_hw = -1.0;
			for (int i = 0; i < 6; i++) {
				if (w[i] > 0.005) {
					float hi = texture(biome_height_arr, vec3(tiled_uv, float(i))).r;
					h_vals[i] = w[i] + hi * biome_height_contrast;
					max_hw = max(max_hw, h_vals[i]);
				} else {
					h_vals[i] = -1.0;
				}
			}

			float bw_sum = 0.0;
			vec3 pbr_alb = vec3(0.0);
			vec3 pbr_nrm = vec3(0.0);
			float pbr_rgh = 0.0;
			float thresh = max_hw - 0.18;
			for (int i = 0; i < 6; i++) {
				if (w[i] > 0.005) {
					float bw = max(h_vals[i] - thresh, 0.0);
					if (bw > 0.0001) {
						bw_sum += bw;
						vec3 layer_uv = vec3(tiled_uv, float(i));
						pbr_alb += bw * texture(biome_albedo_arr, layer_uv).rgb;
						pbr_nrm += bw * texture(biome_normal_arr, layer_uv).rgb;
						pbr_rgh += bw * texture(biome_roughness_arr, layer_uv).r;
					}
				}
			}

			if (bw_sum > 0.0001) {
				pbr_alb /= bw_sum;
				pbr_nrm /= bw_sum;
				pbr_rgh /= bw_sum;
			} else {
				pbr_alb = relief_col;
				pbr_nrm = vec3(0.5, 0.5, 1.0);
				pbr_rgh = 0.84;
			}

			// Combine macro terrain relief normal with biome tangent-space normal
			vec3 base_n = n_map * 2.0 - 1.0;
			vec3 det_n = pbr_nrm * 2.0 - 1.0;
			n_map = normalize(vec3(base_n.xy + det_n.xy * 0.62, max(base_n.z, 0.15))) * 0.5 + 0.5;

			// Gentle macro hillshade + anti-tiling organic shading
			float relief_lum = dot(relief_col, vec3(0.299, 0.587, 0.114));
			vec3 shaded_pbr = mix(pbr_alb, pbr_alb * (0.72 + 0.52 * relief_lum), biome_relief_tint);
			shaded_pbr *= (1.0 + macro_var * 0.07 - slope * 0.10 + h_norm * 0.05);
			natural_relief = clamp(shaded_pbr, vec3(0.0), vec3(1.0));
			final_roughness = clamp(pbr_rgh, 0.32, 0.96);
		} else {
			vec3 olive_valley = vec3(0.43, 0.53, 0.31);
			vec3 ochre_hills = vec3(0.60, 0.52, 0.35);
			vec3 limestone_rock = vec3(0.54, 0.50, 0.45);
			vec3 peak_marble = vec3(0.76, 0.73, 0.67);
			vec3 coastal_sand = vec3(0.73, 0.66, 0.49);

			vec3 topo = mix(olive_valley, ochre_hills, smoothstep(0.10, 0.48, h_norm + macro_var * 0.18));
			topo = mix(topo, limestone_rock, smoothstep(0.28, 0.72, slope + h_norm * 0.35));
			topo = mix(topo, peak_marble, smoothstep(0.68, 0.94, h_norm));
			float coast_shore = has_water_data ? (1.0 - smoothstep(0.49, 0.66, coast_sdf)) : (1.0 - smoothstep(0.0, 0.45, sdf.g));
			topo = mix(topo, coastal_sand, coast_shore * 0.48);

			natural_relief = mix(relief_col * 0.94, topo, 0.54);
			natural_relief *= (1.0 + micro_grain * 0.18 + macro_var * 0.08 - slope * 0.14);
			natural_relief = clamp(natural_relief, vec3(0.0), vec3(1.0));
		}

		float pal_u = (float(sub_id) + 0.5) / 256.0;
		vec3 pol_col_raw = is_land ? texture(subprovince_palette_tex, vec2(pal_u, 0.5)).rgb : natural_relief;
		vec3 pol_col = sample_smooth_political_color(UV, pol_col_raw);
		vec3 base_land = natural_relief;
		vec3 painted_land = mix(base_land, pol_col * (0.88 + micro_grain * 0.09 - slope * 0.10 + h_norm * 0.07), political_opacity);
		final_col = mix(natural_relief, painted_land, smooth_land);

		if (is_land) {
			vec4 siege = texture(subprovince_siege_tex, vec2(pal_u, 0.5));
			if (siege.a > 0.05) {
				float stripe_coord = (v_world_pos.x + v_world_pos.z) * 0.24 - TIME * 0.22;
				float saw = abs(fract(stripe_coord) - 0.5) * 2.0;
				float fw_s = max(fwidth(stripe_coord), 0.04);
				float stripe_mask = smoothstep(0.48 - fw_s, 0.48 + fw_s, saw);
				vec3 siege_col = mix(siege.rgb, vec3(0.92, 0.22, 0.16), 0.35);
				final_col = mix(final_col, siege_col, stripe_mask * (0.48 + 0.22 * siege.a));
			}

			if (macro_id == hovered_territory_id && hovered_territory_id > 0) {
				final_col = mix(final_col, vec3(1.0, 0.96, 0.78), 0.14);
			}
			if (sub_id == hovered_subprovince_id && hovered_subprovince_id > 0) {
				final_col = mix(final_col, vec3(1.0, 0.96, 0.78), 0.22);
			}
			if (macro_id == selected_territory_id && selected_territory_id > 0) {
				final_col = mix(final_col, vec3(1.0, 0.92, 0.55), 0.16);
			}
			if (sub_id == selected_subprovince_id && selected_subprovince_id > 0) {
				float pulse = 0.24 + 0.10 * sin(TIME * 3.5);
				final_col = mix(final_col, vec3(1.0, 0.92, 0.50), pulse);
			}
			if (macro_id == ai_active_territory_id && ai_active_territory_id > 0) {
				float ai_pulse = 0.24 + 0.16 * sin(TIME * 8.0);
				final_col = mix(final_col, vec3(1.0, 0.85, 0.40), ai_pulse);
			}
		}
	}

	// Crisp screen-space SDF anti-aliased province borders & soft coastal shoreline
	float fw_macro = max(fwidth(sdf.r), 0.015);
	float fw_mini = max(fwidth(sdf.b), 0.015);
	float macro_line = (1.0 - smoothstep(0.14 - fw_macro, 0.14 + fw_macro, sdf.r)) * smooth_land;
	float mini_line = (1.0 - smoothstep(0.08 - fw_mini, 0.08 + fw_mini, sdf.b)) * smooth_land;

	final_col = mix(final_col, vec3(0.24, 0.20, 0.16), mini_line * sub_border_opacity);
	final_col = mix(final_col, vec3(0.08, 0.06, 0.05), macro_line * border_opacity);

	// Warm soft shoreline ink contour instead of harsh dark-blue ring
	if (has_water_data) {
		float fw_c = max(fwidth(coast_sdf), 0.005);
		float shore_contour = 1.0 - smoothstep(0.0, 0.012 + fw_c, abs(coast_sdf - 0.500));
		final_col = mix(final_col, vec3(0.32, 0.29, 0.23), shore_contour * coast_line_opacity);
	}

	float fog_amount = 0.0;
	if (use_fog) {
		float state = texture(fog_mask_tex, UV).r;
		float mist = sample_cloud_mist(UV);
		float edge_noise = (mist - 0.5) * 0.16;
		float unexplored = 1.0 - smoothstep(0.14 - edge_noise, 0.62 + edge_noise, state);
		fog_amount = clamp(unexplored * fog_opacity, 0.0, 1.0);

		float puff = smoothstep(0.18, 0.84, mist);
		vec3 cloud_col = mix(fog_shadow_color.rgb, fog_mid_color.rgb, smoothstep(0.15, 0.62, puff));
		cloud_col = mix(cloud_col, fog_crest_color.rgb, smoothstep(0.55, 0.94, puff));
		final_col = mix(final_col, cloud_col, fog_amount);
	}

	if (brush_active) {
		float b_dist = distance(UV, brush_uv);
		float b_fw = max(fwidth(b_dist), 0.0005);
		float ring_w = max(brush_radius_uv * 0.06, 0.0009);
		float ring = 1.0 - smoothstep(ring_w - b_fw, ring_w + b_fw, abs(b_dist - brush_radius_uv));
		float fill = (1.0 - smoothstep(brush_radius_uv - b_fw, brush_radius_uv + b_fw, b_dist)) * 0.14;
		final_col = mix(final_col, brush_color.rgb, clamp(ring * brush_color.a + fill, 0.0, 1.0));
	}

	ALBEDO = final_col;
	NORMAL_MAP = n_map;
	NORMAL_MAP_DEPTH = mix(0.62, 0.06, fog_amount);
	ROUGHNESS = mix(final_roughness, 0.95, fog_amount);
	SPECULAR = mix(0.18, 0.02, fog_amount);
}
