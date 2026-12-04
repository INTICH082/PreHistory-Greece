class_name TechModalView
extends RefCounted

## Renders the 4-branch Technology Tree as root graphs with curved lines from prerequisite (old) to dependent (new) techs.


class TechRootCanvas extends Control:
	var connections: Array[Dictionary] = []

	func _draw() -> void:
		for conn in connections:
			var from_r: Rect2 = conn["from_rect"]
			var to_r: Rect2 = conn["to_rect"]
			var st: int = int(conn.get("state", 0))

			var p0 := Vector2(from_r.position.x + from_r.size.x * 0.5, from_r.position.y + from_r.size.y)
			var p3 := Vector2(to_r.position.x + to_r.size.x * 0.5, to_r.position.y)
			var dy: float = maxf(18.0, absf(p3.y - p0.y) * 0.55)
			var p1 := p0 + Vector2(0.0, dy)
			var p2 := p3 - Vector2(0.0, dy)

			var pts := PackedVector2Array()
			var segs: int = 18
			for i in range(segs + 1):
				var t: float = float(i) / float(segs)
				var u: float = 1.0 - t
				var pt: Vector2 = (
					(u * u * u) * p0
					+ (3.0 * u * u * t) * p1
					+ (3.0 * u * t * t) * p2
					+ (t * t * t) * p3
				)
				pts.append(pt)

			var core_col: Color = Color(0.45, 0.39, 0.28, 0.75)
			var glow_col: Color = Color(0.25, 0.21, 0.14, 0.22)
			if st == 2:
				core_col = Color(0.91, 0.79, 0.49, 0.96)
				glow_col = Color(0.91, 0.79, 0.49, 0.28)
			elif st == 1:
				core_col = Color(0.36, 0.73, 0.53, 0.96)
				glow_col = Color(0.36, 0.73, 0.53, 0.28)

			draw_polyline(pts, glow_col, 7.0, true)
			draw_polyline(pts, core_col, 2.8, true)

			# Root origin knot and arrow tip pointing from old -> new technology
			draw_circle(p0, 4.0, core_col)
			var tip := p3
			var dir := Vector2(0.0, 1.0)
			if pts.size() >= 2:
				var d: Vector2 = pts[pts.size() - 1] - pts[pts.size() - 2]
				if d.length_squared() > 0.001:
					dir = d.normalized()
			var perp := Vector2(-dir.y, dir.x)
			var arrow := PackedVector2Array([
				tip,
				tip - dir * 8.0 - perp * 5.0,
				tip - dir * 8.0 + perp * 5.0,
			])
			draw_colored_polygon(arrow, core_col)


static func render(body: VBoxContainer, selected_branch: String, on_branch_changed: Callable, emit_toast: Callable) -> void:
	var cid: String = GameState.player_country_id
	var country: Dictionary = GameState.countries.get(cid, {})
	var researched: Array = country.get("researched_techs", [])
	var cur_tech: String = str(country.get("current_tech_id", ""))
	var cur_prog: int = int(country.get("current_tech_progress", 0))

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	body.add_child(tabs)

	var branch_tabs := [
		{"id": "all", "label": "Все корни (4)"},
		{"id": "army", "label": "Армия"},
		{"id": "infrastructure", "label": "Инфраструктура"},
		{"id": "culture", "label": "Культура"},
		{"id": "politics", "label": "Политика"},
	]
	for bt in branch_tabs:
		var b_id: String = str(bt["id"])
		var tb := Button.new()
		tb.text = str(bt["label"])
		tb.toggle_mode = true
		tb.button_pressed = (b_id == selected_branch)
		tb.theme_type_variation = &"PrimaryButton" if b_id == selected_branch else &"Button"
		tb.pressed.connect(func() -> void:
			on_branch_changed.call(b_id)
		)
		tabs.add_child(tb)

	var legend := Label.new()
	legend.theme_type_variation = &"MutedLabel"
	legend.text = "Линии идут от старых технологий (сверху) к новым (снизу):  Золото = изучено  •  Зелёный = доступно  •  Бронза = закрыто"
	body.add_child(legend)

	if selected_branch == "all":
		_render_all_roots_canvas(body, cid, researched, cur_tech, cur_prog, emit_toast)
	else:
		_render_single_branch_canvas(body, selected_branch, cid, researched, cur_tech, cur_prog, emit_toast)


static func _render_all_roots_canvas(
	body: VBoxContainer,
	cid: String,
	researched: Array,
	cur_tech: String,
	cur_prog: int,
	emit_toast: Callable
) -> void:
	var branch_ids := ["army", "infrastructure", "culture", "politics"]
	var branch_titles := {"army": "Армия", "infrastructure": "Инфраструктура", "culture": "Культура", "politics": "Политика"}

	var col_w: float = 186.0
	var card_w: float = 166.0
	var card_h: float = 90.0
	var row_step: float = 122.0
	var top_pad: float = 38.0
	var total_w: float = col_w * 4.0
	var total_h: float = top_pad + row_step * 10.0 + 20.0

	var h_scroll := ScrollContainer.new()
	h_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	h_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	h_scroll.custom_minimum_size = Vector2(0, total_h + 12.0)
	h_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(h_scroll)

	var canvas := TechRootCanvas.new()
	canvas.custom_minimum_size = Vector2(total_w, total_h)
	h_scroll.add_child(canvas)

	var rects_by_id: Dictionary = {}
	var conns: Array[Dictionary] = []

	for b_idx in range(branch_ids.size()):
		var b_id: String = branch_ids[b_idx]
		var col_x: float = float(b_idx) * col_w

		var hdr := Label.new()
		hdr.theme_type_variation = &"SectionHeader"
		hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hdr.text = str(branch_titles[b_id])
		hdr.position = Vector2(col_x, 4.0)
		hdr.size = Vector2(col_w, 26.0)
		canvas.add_child(hdr)

		var branch: Dictionary = GameData.tech_branches.get(b_id, {})
		var techs: Array = branch.get("technologies", [])
		for i in range(techs.size()):
			var t: Dictionary = techs[i]
			var tid: String = str(t.get("id", ""))
			# Subtle organic horizontal root weave per tier
			var sway: float = -8.0 if (i % 2 == 1) else (8.0 if i > 0 else 0.0)
			var pos := Vector2(col_x + (col_w - card_w) * 0.5 + sway, top_pad + float(i) * row_step)
			var rect := Rect2(pos, Vector2(card_w, card_h))
			rects_by_id[tid] = rect

			var card := _build_tech_card(t, cid, researched, cur_tech, cur_prog, emit_toast, true)
			card.position = pos
			card.size = Vector2(card_w, card_h)
			canvas.add_child(card)

		for t_var in techs:
			var t: Dictionary = t_var
			var tid: String = str(t.get("id", ""))
			var prereq_v: Variant = t.get("prerequisite", null)
			if prereq_v != null and not str(prereq_v).is_empty():
				var pid: String = str(prereq_v)
				if rects_by_id.has(pid) and rects_by_id.has(tid):
					var p_done: bool = researched.has(pid)
					var c_done: bool = researched.has(tid)
					var st: int = 2 if (p_done and c_done) else (1 if p_done else 0)
					conns.append({
						"from_rect": rects_by_id[pid],
						"to_rect": rects_by_id[tid],
						"state": st,
					})

	canvas.connections = conns
	canvas.queue_redraw()


static func _render_single_branch_canvas(
	body: VBoxContainer,
	branch_id: String,
	cid: String,
	researched: Array,
	cur_tech: String,
	cur_prog: int,
	emit_toast: Callable
) -> void:
	var branch: Dictionary = GameData.tech_branches.get(branch_id, {})
	var techs: Array = branch.get("technologies", [])

	var card_w: float = 248.0
	var card_h: float = 108.0
	var row_step: float = 144.0
	var canvas_w: float = clampf(body.size.x - 16.0, 560.0, 820.0) if body.size.x > 100.0 else 740.0
	var total_h: float = 24.0 + row_step * float(maxi(1, techs.size()))

	var canvas := TechRootCanvas.new()
	canvas.custom_minimum_size = Vector2(canvas_w, total_h)
	body.add_child(canvas)

	# Root-like weaving x-positions across 3 lanes so root curves flow naturally from old -> new
	var lane_pattern := [0.5, 0.18, 0.82, 0.45, 0.16, 0.84, 0.50, 0.20, 0.80, 0.50]
	var rects_by_id: Dictionary = {}
	var conns: Array[Dictionary] = []

	for i in range(techs.size()):
		var t: Dictionary = techs[i]
		var tid: String = str(t.get("id", ""))
		var lane_x: float = float(lane_pattern[i % lane_pattern.size()])
		var cx: float = clampf(lane_x * canvas_w, card_w * 0.5 + 8.0, canvas_w - card_w * 0.5 - 8.0)
		var pos := Vector2(cx - card_w * 0.5, 10.0 + float(i) * row_step)
		var rect := Rect2(pos, Vector2(card_w, card_h))
		rects_by_id[tid] = rect

		var card := _build_tech_card(t, cid, researched, cur_tech, cur_prog, emit_toast, false)
		card.position = pos
		card.size = Vector2(card_w, card_h)
		canvas.add_child(card)

	for t_var in techs:
		var t: Dictionary = t_var
		var tid: String = str(t.get("id", ""))
		var prereq_v: Variant = t.get("prerequisite", null)
		if prereq_v != null and not str(prereq_v).is_empty():
			var pid: String = str(prereq_v)
			if rects_by_id.has(pid) and rects_by_id.has(tid):
				var p_done: bool = researched.has(pid)
				var c_done: bool = researched.has(tid)
				var st: int = 2 if (p_done and c_done) else (1 if p_done else 0)
				conns.append({
					"from_rect": rects_by_id[pid],
					"to_rect": rects_by_id[tid],
					"state": st,
				})

	canvas.connections = conns
	canvas.queue_redraw()


static func _build_tech_card(
	t: Dictionary,
	cid: String,
	researched: Array,
	cur_tech: String,
	cur_prog: int,
	emit_toast: Callable,
	compact: bool
) -> PanelContainer:
	var tid: String = str(t.get("id", ""))
	var is_done: bool = researched.has(tid)
	var is_cur: bool = (tid == cur_tech)
	var cost: int = GameData.get_tech_cost(t)
	var order_num: int = GameData.get_tech_order(t)
	var check: Dictionary = GameState.can_research_tech(cid, tid)
	var fx_text: String = _format_tech_effects(t.get("effects", {}))

	var card := PanelContainer.new()
	card.theme_type_variation = &"SubtlePanel" if (is_done or is_cur) else &"CardPanel"
	card.tooltip_text = "%d. %s (%d Зн.)\n%s" % [order_num, str(t.get("name", tid)), cost, fx_text]

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	card.add_child(vb)

	var status_tag: String = " [color=%s][Изучено][/color]" % UiText.COL_GOOD if is_done else (" [color=%s](%d/%d)[/color]" % [UiText.COL_GOLD, cur_prog, cost] if is_cur else " [color=%s](%d Зн.)[/color]" % [UiText.COL_MUTED, cost])
	var tl := RichTextLabel.new()
	tl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tl.bbcode_enabled = true
	tl.fit_content = false
	tl.scroll_active = false
	if compact:
		tl.add_theme_font_size_override("normal_font_size", 11)
		tl.add_theme_font_size_override("bold_font_size", 11)
		tl.text = "[b]%d. %s[/b]%s" % [order_num, str(t.get("name", tid)), status_tag]
	else:
		tl.add_theme_font_size_override("normal_font_size", 12)
		tl.add_theme_font_size_override("bold_font_size", 12)
		tl.text = "[b]%d. %s[/b]%s\n[color=%s]%s[/color]" % [
			order_num, str(t.get("name", tid)), status_tag, UiText.COL_MUTED, fx_text
		]
	vb.add_child(tl)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 24)
	btn.add_theme_font_size_override("font_size", 11)
	if is_done:
		btn.text = "Изучено"
		btn.disabled = true
	elif is_cur:
		btn.text = "В работе..."
		btn.disabled = true
	else:
		btn.text = "Изучать"
		btn.disabled = not bool(check.get("ok", false))
		btn.tooltip_text = str(check.get("reason", "")) if btn.disabled else "Начать исследование"
		btn.pressed.connect(func() -> void:
			var res: Dictionary = GameState.set_research_tech(cid, tid)
			emit_toast.call("Выбрано исследование" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
		)
	vb.add_child(btn)
	return card


static func _format_tech_effects(effects: Dictionary) -> String:
	return UiText.format_tech_effects(effects)
