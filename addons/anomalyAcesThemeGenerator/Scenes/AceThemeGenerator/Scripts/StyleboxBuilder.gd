@tool
extends RefCounted
## Build StyleBoxFlat / StyleBoxTexture from Figma metadata + SVG.
## Manages the metadata builder UI controls.

var _owner  # Reference to AceThemeGenerator

func _init(owner) -> void:
	_owner = owner

func on_metadata_build_check_toggled(pressed: bool) -> void:
	if _owner.metadata_file_label:
		_owner.metadata_file_label.visible = pressed
	if _owner.metadata_builder_box:
		_owner.metadata_builder_box.visible = pressed

func refresh_metadata_dropdown() -> void:
	if not _owner.metadata_dropdown:
		return

	var prev_selected = ""
	if _owner.metadata_dropdown.selected != -1 and _owner.metadata_dropdown.item_count > 0:
		prev_selected = _owner.metadata_dropdown.get_item_text(_owner.metadata_dropdown.selected)

	# If already populated, preserve selection and do not re-read from disk
	if _owner.metadata_dropdown.item_count > 0:
		if prev_selected != "":
			for i in range(_owner.metadata_dropdown.item_count):
				if _owner.metadata_dropdown.get_item_text(i) == prev_selected:
					_owner.metadata_dropdown.selected = i
					break
		return

	_owner.metadata_dropdown.clear()
	var svg_keys: Array = []
	if FileAccess.file_exists(_owner.metadata_file):
		var file = FileAccess.open(_owner.metadata_file, FileAccess.READ)
		if file:
			var json = JSON.new()
			var err = json.parse(file.get_as_text())
			file.close()
			if err == OK:
				var data = json.get_data()
				if data is Dictionary:
					for key in data.keys():
						if key.ends_with(".svg"):
							svg_keys.append(key)
	svg_keys.sort()
	for k in svg_keys:
		_owner.metadata_dropdown.add_item(k)

	if prev_selected != "":
		for i in range(_owner.metadata_dropdown.item_count):
			if _owner.metadata_dropdown.get_item_text(i) == prev_selected:
				_owner.metadata_dropdown.selected = i
				break

func ensure_metadata_controls() -> void:
	if _owner.metadata_build_check != null and is_instance_valid(_owner.metadata_build_check) and _owner.metadata_builder_box != null and is_instance_valid(_owner.metadata_builder_box):
		return

	var grid = _owner.override_name_edit.get_parent()
	if not grid:
		return
		
	# Check if they already exist in the grid to recover references
	_owner.metadata_build_check = grid.get_node_or_null("MetadataBuildCheckbox") as CheckBox
	_owner.metadata_builder_box = grid.get_node_or_null("MetadataBuilderBox") as HBoxContainer
	
	for child in grid.get_children():
		if child is Label:
			if child.text == "Build from Metadata:":
				_owner.metadata_build_label = child
			elif child.text == "Metadata SVG:":
				_owner.metadata_file_label = child
				
	if _owner.metadata_builder_box:
		_owner.metadata_dropdown = _owner.metadata_builder_box.get_node_or_null("MetadataDropdown") as OptionButton
		_owner.metadata_build_btn = _owner.metadata_builder_box.get_node_or_null("BuildBtn") as Button

	# If any element is missing, clean up what exists and recreate them fresh
	if not (_owner.metadata_build_check and _owner.metadata_build_label and _owner.metadata_file_label and _owner.metadata_builder_box and _owner.metadata_dropdown and _owner.metadata_build_btn):
		if _owner.metadata_build_check: _owner.metadata_build_check.queue_free()
		if _owner.metadata_build_label: _owner.metadata_build_label.queue_free()
		if _owner.metadata_file_label: _owner.metadata_file_label.queue_free()
		if _owner.metadata_builder_box: _owner.metadata_builder_box.queue_free()
		
		_owner.metadata_build_label = Label.new()
		_owner.metadata_build_label.text = "Build from Metadata:"
		grid.add_child(_owner.metadata_build_label)
		
		_owner.metadata_build_check = CheckBox.new()
		_owner.metadata_build_check.name = "MetadataBuildCheckbox"
		_owner.metadata_build_check.text = "Build from Metadata"
		_owner.metadata_build_check.button_pressed = false
		grid.add_child(_owner.metadata_build_check)
		
		_owner.metadata_file_label = Label.new()
		_owner.metadata_file_label.text = "Metadata SVG:"
		grid.add_child(_owner.metadata_file_label)
		
		_owner.metadata_builder_box = HBoxContainer.new()
		_owner.metadata_builder_box.name = "MetadataBuilderBox"
		_owner.metadata_builder_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		
		_owner.metadata_dropdown = OptionButton.new()
		_owner.metadata_dropdown.name = "MetadataDropdown"
		_owner.metadata_dropdown.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_owner.metadata_builder_box.add_child(_owner.metadata_dropdown)
		
		_owner.metadata_build_btn = Button.new()
		_owner.metadata_build_btn.name = "BuildBtn"
		_owner.metadata_build_btn.text = "Build..."
		_owner.metadata_builder_box.add_child(_owner.metadata_build_btn)
		
		grid.add_child(_owner.metadata_builder_box)
		
		# Move them to come right after PropertyTypeOption dynamically
		var prop_type_idx = grid.get_children().find(_owner.prop_type_option)
		if prop_type_idx != -1:
			grid.move_child(_owner.metadata_build_label, prop_type_idx + 1)
			grid.move_child(_owner.metadata_build_check, prop_type_idx + 2)
			grid.move_child(_owner.metadata_file_label, prop_type_idx + 3)
			grid.move_child(_owner.metadata_builder_box, prop_type_idx + 4)
			
		# Set initial visibility to false
		_owner.metadata_build_label.visible = false
		_owner.metadata_build_check.visible = false
		_owner.metadata_file_label.visible = false
		_owner.metadata_builder_box.visible = false
		
		# Wire toggled signal
		_owner.metadata_build_check.toggled.connect(on_metadata_build_check_toggled)
		# Wire build button
		_owner.metadata_build_btn.pressed.connect(on_build_stylebox_pressed.bind(_owner.metadata_dropdown))

func on_build_stylebox_pressed(dropdown: OptionButton) -> void:
	if not dropdown or dropdown.selected == -1:
		_owner._dialog_utils.show_warning_dialog("Please select an SVG element from metadata first.")
		return
	
	var svg_key = dropdown.get_item_text(dropdown.selected)
	var prop_type = ""
	if _owner.prop_type_option and _owner.prop_type_option.selected != -1:
		prop_type = _owner.prop_type_option.get_item_text(_owner.prop_type_option.selected).to_lower().replace(" ", "_")

	var current_prop = ""
	if _owner.prop_name_option and _owner.prop_name_option.selected != -1:
		current_prop = _owner.prop_name_option.get_item_text(_owner.prop_name_option.selected)
		
	var output_dir = _owner.output_file.get_base_dir() if _owner.output_file != "" else "res://addons/anomalyAcesThemeGenerator/working"
	var default_dir = output_dir.path_join("ResourceFiles")
	
	if prop_type == "icon":
		var default_filename = current_prop.to_lower() + "_icon.tres"
		if current_prop == "":
			default_filename = svg_key.replace(".svg", "").to_lower() + "_icon.tres"
		var default_path = default_dir.path_join(default_filename)
		_owner._config.ensure_dir_exists(default_dir)
		
		if Engine.is_editor_hint():
			var dialog = EditorFileDialog.new()
			dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
			dialog.access = EditorFileDialog.ACCESS_RESOURCES
			dialog.title = "Save Icon Texture Resource"
			dialog.add_filter("*.tres", "Texture2D Resource")
			dialog.current_path = default_path
			dialog.file_selected.connect(_on_icon_save_path_selected.bind(svg_key, dialog))
			dialog.canceled.connect(dialog.queue_free)
			_owner.add_child(dialog)
			dialog.popup_centered_ratio(0.4)
		else:
			var dialog = FileDialog.new()
			dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
			dialog.access = FileDialog.ACCESS_RESOURCES
			dialog.title = "Save Icon Texture Resource"
			dialog.add_filter("*.tres", "Texture2D Resource")
			dialog.current_path = default_path
			dialog.file_selected.connect(_on_icon_save_path_selected.bind(svg_key, dialog))
			dialog.canceled.connect(dialog.queue_free)
			_owner.add_child(dialog)
			dialog.popup_centered_ratio(0.4)
		return

	var default_filename = current_prop.to_lower() + "_stylebox.tres"
	if current_prop == "":
		default_filename = svg_key.replace(".svg", "").to_lower() + "_stylebox.tres"
		
	var default_path = default_dir.path_join(default_filename)
	_owner._config.ensure_dir_exists(default_dir)
	
	if Engine.is_editor_hint():
		var dialog = EditorFileDialog.new()
		dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
		dialog.access = EditorFileDialog.ACCESS_RESOURCES
		dialog.title = "Save StyleBox Resource"
		dialog.add_filter("*.tres", "StyleBox Resource")
		dialog.current_path = default_path
		dialog.file_selected.connect(_on_stylebox_save_path_selected.bind(svg_key, dialog))
		dialog.canceled.connect(dialog.queue_free)
		_owner.add_child(dialog)
		dialog.popup_centered_ratio(0.4)
	else:
		var dialog = FileDialog.new()
		dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		dialog.access = FileDialog.ACCESS_RESOURCES
		dialog.title = "Save StyleBox Resource"
		dialog.add_filter("*.tres", "StyleBox Resource")
		dialog.current_path = default_path
		dialog.file_selected.connect(_on_stylebox_save_path_selected.bind(svg_key, dialog))
		dialog.canceled.connect(dialog.queue_free)
		_owner.add_child(dialog)
		dialog.popup_centered_ratio(0.4)

func create_procedural_icon_texture(entry: Dictionary, effects: Array, svg_key: String) -> ImageTexture:
	var design_w = float(entry.get("width", 32.0))
	var design_h = float(entry.get("height", 32.0))
	var size = Vector2(design_w, design_h)
	
	# Extract solid background fill color
	var bg_color = Color(1, 0, 0, 1) # Default red
	var fills = entry.get("fills", [])
	if fills.size() > 0 and fills[0] is Dictionary:
		var fill = fills[0]
		if fill.get("type") == "SOLID" and fill.has("color"):
			var c = fill["color"]
			bg_color = Color(c.get("r", 1.0), c.get("g", 0.0), c.get("b", 0.0), fill.get("opacity", 1.0))
			
	# Extract DROP_SHADOW effect
	var drop_shadow = null
	var drop_radius = 0.0
	var drop_offset = Vector2.ZERO
	var drop_color = Color(0, 0, 0, 0.5)
	
	# Extract INNER_SHADOW effect
	var inner_shadow = null
	var inner_radius = 0.0
	var inner_offset = Vector2.ZERO
	var inner_color = Color(0, 0, 0, 0.5)
	
	for effect in effects:
		if effect is Dictionary and effect.get("visible", false):
			var etype = effect.get("type", "")
			if etype == "DROP_SHADOW":
				drop_shadow = effect
				drop_radius = float(effect.get("radius", 12.0)) / 2.0
				var off = effect.get("offset", {})
				drop_offset = Vector2(float(off.get("x", 0.0)), float(off.get("y", 0.0)))
				if effect.has("color"):
					var sc = effect["color"]
					drop_color = Color(sc.get("r", 0.0), sc.get("g", 0.0), sc.get("b", 0.0), sc.get("a", 0.5))
			elif etype == "INNER_SHADOW":
				inner_shadow = effect
				inner_radius = float(effect.get("radius", 12.0)) / 2.0
				var off = effect.get("offset", {})
				inner_offset = Vector2(float(off.get("x", 0.0)), float(off.get("y", 0.0)))
				if effect.has("color"):
					var sc = effect["color"]
					inner_color = Color(sc.get("r", 0.0), sc.get("g", 0.0), sc.get("b", 0.0), sc.get("a", 0.5))

	var shadow_pad = drop_radius + max(abs(drop_offset.x), abs(drop_offset.y))
	if drop_shadow == null:
		shadow_pad = 0.0

	var total_w = int(ceil(size.x + shadow_pad * 2.0))
	var total_h = int(ceil(size.y + shadow_pad * 2.0))
	var cx = total_w / 2.0
	var cy = total_h / 2.0
	var knob_r = min(size.x, size.y) / 2.0
	
	var img = Image.create(total_w, total_h, false, Image.FORMAT_RGBA8)
	
	for y in range(total_h):
		for x in range(total_w):
			var dx = x - cx
			var dy = y - cy
			var dist = sqrt(dx * dx + dy * dy)
			
			if dist <= knob_r:
				# 1. Base solid knob color
				var pixel_col = bg_color
				
				# 2. Apply INNER_SHADOW inside knob body
				if inner_shadow != null:
					var edge_dist = knob_r - dist
					if inner_radius > 0:
						var shadow_amount = clamp(1.0 - (edge_dist / inner_radius), 0.0, 1.0)
						var dir_factor = clamp(Vector2(dx, dy).normalized().dot(inner_offset.normalized()), 0.0, 1.0) if inner_offset.length() > 0 else 1.0
						shadow_amount *= (0.3 + 0.7 * dir_factor)
						shadow_amount = pow(shadow_amount, 1.2) * inner_color.a
						pixel_col = pixel_col.blend(Color(inner_color.r, inner_color.g, inner_color.b, shadow_amount))
						
				img.set_pixel(x, y, pixel_col)
				
			elif drop_shadow != null:
				# 3. Apply DROP_SHADOW falloff outside knob body (soft subtle glow)
				var sdx = dx - drop_offset.x
				var sdy = dy - drop_offset.y
				var sdist = sqrt(sdx * sdx + sdy * sdy)
				
				if sdist <= knob_r + drop_radius:
					var falloff = pow(clamp(1.0 - ((sdist - knob_r) / drop_radius), 0.0, 1.0), 2.2)
					var col = drop_color
					col.a = col.a * 0.45 * falloff # Soft subtle shadow intensity
					img.set_pixel(x, y, col)
				
	return ImageTexture.create_from_image(img)

func _assign_built_resource_to_value_input(loaded_res: Resource, save_path: String) -> void:
	if loaded_res:
		_owner._parts_manager.on_resource_picker_changed(loaded_res)
		
	# Refresh value_container UI so the ResourcePicker control visually updates with the newly selected file!
	_owner._parts_manager.update_value_input_control()
	
	var rp = _owner.value_container.find_child("ResourcePicker", true, false)
	if rp:
		if rp.has_method("set_edited_resource"):
			rp.call("set_edited_resource", loaded_res)
		elif "edited_resource" in rp:
			rp.set("edited_resource", loaded_res)
		elif rp is Button:
			rp.text = save_path
			
	print("Assigned generated resource to Property Value: ", save_path)

func _on_icon_save_path_selected(save_path: String, svg_key: String, dialog: Node) -> void:
	dialog.queue_free()
	
	if _owner.metadata_build_check and not _owner.metadata_build_check.button_pressed:
		printerr("Build from Metadata checkbox is not checked. Aborting generation.")
		return
		
	var metadata = {}
	if FileAccess.file_exists(_owner.metadata_file):
		var file = FileAccess.open(_owner.metadata_file, FileAccess.READ)
		if file:
			var json = JSON.new()
			var err = json.parse(file.get_as_text())
			file.close()
			if err == OK:
				var data = json.get_data()
				if data is Dictionary:
					metadata = data
					
	var entry = metadata.get(svg_key, {})
	var effects = entry.get("effects", [])
	var svg_path = _owner.image_folder.path_join(svg_key)
	var name_lower = svg_key.to_lower()
	var is_slider_knob = "knob" in name_lower

	var img_tex: ImageTexture = null
	if not is_slider_knob and _owner._svg_utils.has_svg_filters(svg_path):
		# Bake filtered SVG (with all multi-filter shadows & glows restored) to PNG and embed as ImageTexture
		var comp_png = svg_path.get_base_dir().path_join(svg_path.get_file().get_basename() + "_Composited.png")
		var needs_bake = not FileAccess.file_exists(comp_png) or FileAccess.get_modified_time(svg_path) > FileAccess.get_modified_time(comp_png)
		if needs_bake:
			_owner._svg_utils.bake_filtered_svg_to_png(svg_path, comp_png)
		if FileAccess.file_exists(comp_png):
			var img = Image.load_from_file(ProjectSettings.globalize_path(comp_png))
			if img and not img.is_empty():
				img_tex = ImageTexture.create_from_image(img)

	if img_tex == null:
		img_tex = create_procedural_icon_texture(entry, effects, svg_key)
	if img_tex:
		_owner._config.ensure_dir_exists(save_path.get_base_dir())
		var err = ResourceSaver.save(img_tex, save_path)
		if err == OK:
			if Engine.is_editor_hint():
				EditorInterface.get_resource_filesystem().scan()
			var loaded_tex = ResourceLoader.load(save_path, "", ResourceLoader.CACHE_MODE_REPLACE)
			if loaded_tex:
				_assign_built_resource_to_value_input(loaded_tex, save_path)

func _on_stylebox_save_path_selected(save_path: String, svg_key: String, dialog: Node) -> void:
	dialog.queue_free()
	if _owner.has_method("set_status"):
		await _owner.set_status("Building StyleBox resource from SVG...", true)
	
	# Guard: Only build/replace if build checkbox is checked
	if _owner.metadata_build_check and not _owner.metadata_build_check.button_pressed:
		printerr("Build from Metadata checkbox is not checked. Aborting generation.")
		return
	
	# 1. Parse metadata.json
	var metadata = {}
	if FileAccess.file_exists(_owner.metadata_file):
		var file = FileAccess.open(_owner.metadata_file, FileAccess.READ)
		if file:
			var json = JSON.new()
			var err = json.parse(file.get_as_text())
			file.close()
			if err == OK:
				var data = json.get_data()
				if data is Dictionary:
					metadata = data
					
	# 2. Get entry for svg_key
	var entry = metadata.get(svg_key, {})
	var effects = entry.get("effects", [])
	
	# 3. Find active DROP_SHADOW effect
	var shadow_effect = null
	for effect in effects:
		if effect is Dictionary and effect.get("type") == "DROP_SHADOW" and effect.get("visible", false):
			shadow_effect = effect
			break
			
	var new_stylebox: StyleBox = null
	
	# Check if this is an icon, arrow, or toggle which must retain its texture shape
	# Match whole word tokens (split on _, -, space, dot, and camelCase) so e.g. "back"
	# matches "BackButton" / "back_arrow" without false-matching "Info_Background".
	var is_icon_or_custom_shape = false
	var name_lower = svg_key.to_lower()
	var name_tokens = _extract_filename_tokens(svg_key)
	for keyword in ["tab", "arrow", "knob", "toggle", "icon", "decrease", "increase", "slider", "subtract", "back", "left", "right", "solo", "challenge", "online", "avatar", "symbol", "card", "gender", "glyph"]:
		if name_tokens.has(keyword) or name_tokens.has(keyword + "s"):
			is_icon_or_custom_shape = true
			break
			
	# If not matched by keyword, inspect metadata childFills and SVG content for vector graphics/icons
	if not is_icon_or_custom_shape:
		var child_fills = entry.get("childFills", [])
		if child_fills.size() > 1:
			is_icon_or_custom_shape = true
		else:
			for cf in child_fills:
				if cf is Dictionary:
					var n_name = cf.get("nodeName", "").to_lower()
					if n_name in ["vector", "icon", "glyph", "symbol", "logo", "path", "graphic", "shape"]:
						is_icon_or_custom_shape = true
						break

	var is_simple_rect_panel = false
	var svg_p = _owner.image_folder.path_join(svg_key)
	if not is_icon_or_custom_shape and FileAccess.file_exists(svg_p):
		var f = FileAccess.open(svg_p, FileAccess.READ)
		if f:
			var s_txt = f.get_as_text()
			f.close()
			var p_count = s_txt.count("<path")
			var r_count = s_txt.count("<rect")
			if (p_count > 0 and r_count > 0) or p_count > 1 or s_txt.contains("<polygon") or s_txt.contains("<clipPath"):
				is_icon_or_custom_shape = true
			elif _is_simple_rounded_rect_or_pill_svg(s_txt):
				is_simple_rect_panel = true

	# Check if SVG has both a background container rectangle and vector icon graphics (Buttons only)
	var has_bg_rect_and_icon = false
	if not name_lower.contains("tab"):
		var svg_temp_p = _owner.image_folder.path_join(svg_key)
		if FileAccess.file_exists(svg_temp_p):
			var tf = FileAccess.open(svg_temp_p, FileAccess.READ)
			if tf:
				var s_body = tf.get_as_text()
				tf.close()
				var p_cnt = s_body.count("<path")
				var r_cnt = s_body.count("<rect")
				if r_cnt > 0 and (p_cnt > 0 or s_body.contains("<polygon")):
					has_bg_rect_and_icon = true

	var is_button_style = name_lower.contains("button") and not is_icon_or_custom_shape
	if has_bg_rect_and_icon and is_button_style:
		# Method A: Button with Background Container + Icon -> StyleBoxFlat + automatic icon extraction
		new_stylebox = _build_stylebox_flat(entry, shadow_effect, svg_key)
		_extract_and_assign_button_icon(entry, svg_key, true)
	elif is_icon_or_custom_shape:
		if shadow_effect != null and is_button_style:
			# Method A: Has Icon + Has Glow -> StyleBoxFlat with glow + automatic icon extraction
			new_stylebox = _build_stylebox_flat(entry, shadow_effect, svg_key)
			_extract_and_assign_button_icon(entry, svg_key, true)
		else:
			# Method B: Has Icon + No Glow or Custom Shape (Tabs, BackButton, Title Stars, etc.) -> StyleBoxTexture directly from SVG/baked PNG
			new_stylebox = _build_stylebox_texture(entry, svg_key)
	elif shadow_effect != null or is_button_style or is_simple_rect_panel:
		new_stylebox = _build_stylebox_flat(entry, shadow_effect, svg_key)
	else:
		new_stylebox = _build_stylebox_texture(entry, svg_key)
		
	# 4. Preserve manual overrides (9-slice texture margins, expand margins, StyleBoxFlat conversion)
	#    and existing [gd_resource uid="..."] header when overwriting an existing .tres
	var existing_uid = _extract_header_uid(save_path)
	new_stylebox = _preserve_existing_stylebox_overrides(save_path, new_stylebox)

	# 5. Save stylebox resource
	var err = ResourceSaver.save(new_stylebox, save_path)
	if err == OK:
		if existing_uid != "":
			_apply_header_uid(save_path, existing_uid)
		print("Successfully saved stylebox to: ", save_path)
		if Engine.is_editor_hint():
			EditorInterface.get_resource_filesystem().scan()
			
		# Automatically load and assign it to the resource picker
		if ResourceLoader.exists(save_path):
			var loaded_res = ResourceLoader.load(save_path, "", ResourceLoader.CACHE_MODE_REPLACE)
			if loaded_res:
				_assign_built_resource_to_value_input(loaded_res, save_path)
		if _owner.has_method("set_status"):
			_owner.set_status("StyleBox generated and assigned successfully!", false)
	else:
		printerr("Failed to save StyleBox resource: ", err)
		if _owner.has_method("set_status"):
			_owner.set_status("Failed to save StyleBox resource.", false)

func _extract_filename_tokens(filename: String) -> PackedStringArray:
	var base = filename.get_basename()
	var tokens: PackedStringArray = []
	var current = ""
	for i in range(base.length()):
		var ch = base[i]
		if ch == "_" or ch == "-" or ch == " " or ch == ".":
			if current != "":
				tokens.append(current.to_lower())
				current = ""
		else:
			if current != "" and ch == ch.to_upper() and ch != ch.to_lower():
				var prev = current[current.length() - 1]
				if prev == prev.to_lower() and prev != prev.to_upper():
					tokens.append(current.to_lower())
					current = ""
			current += ch
	if current != "":
		tokens.append(current.to_lower())
	return tokens

func _is_simple_rounded_rect_or_pill_svg(svg_text: String) -> bool:
	if svg_text == "":
		return false
	for complex_tag in ["<filter", "<polygon", "<clipPath", "<linearGradient", "<radialGradient", "<polyline", "<line", "<text", "<image"]:
		if svg_text.contains(complex_tag):
			return false
	if svg_text.contains("url(#"):
		return false

	var p_count = svg_text.count("<path")
	var r_count = svg_text.count("<rect")
	var c_count = svg_text.count("<circle") + svg_text.count("<ellipse")

	if r_count == 1 and p_count == 0 and c_count == 0:
		return true

	if p_count == 1 and r_count == 0 and c_count == 0:
		var d_regex = RegEx.new()
		d_regex.compile("<path[^>]+\\bd=\"([^\"]+)\"")
		var d_match = d_regex.search(svg_text)
		if d_match:
			var d_str = d_match.get_string(1).strip_edges()
			var m_count = d_str.count("M") + d_str.count("m")
			var z_count = d_str.count("Z") + d_str.count("z")
			if m_count == 1 and z_count == 1:
				return true

	return false

func _extract_header_uid(file_path: String) -> String:
	if file_path == "" or not FileAccess.file_exists(file_path):
		return ""
	var f = FileAccess.open(file_path, FileAccess.READ)
	if not f:
		return ""
	var first_line = f.get_line()
	f.close()
	var uid_regex = RegEx.new()
	uid_regex.compile('uid="(uid://[^"]+)"')
	var m = uid_regex.search(first_line)
	if m:
		return m.get_string(1)
	return ""

func _apply_header_uid(file_path: String, header_uid: String) -> void:
	if header_uid == "" or file_path == "" or not FileAccess.file_exists(file_path):
		return
	var f = FileAccess.open(file_path, FileAccess.READ)
	if not f:
		return
	var content = f.get_as_text()
	f.close()

	var header_regex = RegEx.new()
	header_regex.compile('^(\\[gd_resource[^\\]]*?)\\]')
	var hm = header_regex.search(content)
	if not hm:
		return
	var header_inner = hm.get_string(1)
	var uid_regex = RegEx.new()
	uid_regex.compile(' uid="uid://[^"]*"')
	var cleaned_inner = uid_regex.sub(header_inner, "", true)
	var new_header = cleaned_inner + ' uid="' + header_uid + '"]'
	var new_content = new_header + content.substr(hm.get_end())
	if new_content != content:
		var wf = FileAccess.open(file_path, FileAccess.WRITE)
		if wf:
			wf.store_string(new_content)
			wf.close()

func _preserve_existing_stylebox_overrides(save_path: String, new_stylebox: StyleBox) -> StyleBox:
	if save_path == "" or not FileAccess.file_exists(save_path):
		return new_stylebox
	var existing_sb = ResourceLoader.load(save_path, "", ResourceLoader.CACHE_MODE_REPLACE)
	if not existing_sb is StyleBox:
		return new_stylebox

	# If the user manually converted this stylebox to StyleBoxFlat, do not downgrade it back to StyleBoxTexture
	if existing_sb is StyleBoxFlat and new_stylebox is StyleBoxTexture:
		return existing_sb

	# Preserve non-zero manual 9-slice texture_margin_* and expand_margin_* on StyleBoxTexture
	if existing_sb is StyleBoxTexture and new_stylebox is StyleBoxTexture:
		var old_tex = existing_sb as StyleBoxTexture
		var new_tex = new_stylebox as StyleBoxTexture
		if old_tex.texture_margin_left > 0.0:
			new_tex.texture_margin_left = old_tex.texture_margin_left
		if old_tex.texture_margin_top > 0.0:
			new_tex.texture_margin_top = old_tex.texture_margin_top
		if old_tex.texture_margin_right > 0.0:
			new_tex.texture_margin_right = old_tex.texture_margin_right
		if old_tex.texture_margin_bottom > 0.0:
			new_tex.texture_margin_bottom = old_tex.texture_margin_bottom
		if old_tex.expand_margin_left > 0.0:
			new_tex.expand_margin_left = old_tex.expand_margin_left
		if old_tex.expand_margin_top > 0.0:
			new_tex.expand_margin_top = old_tex.expand_margin_top
		if old_tex.expand_margin_right > 0.0:
			new_tex.expand_margin_right = old_tex.expand_margin_right
		if old_tex.expand_margin_bottom > 0.0:
			new_tex.expand_margin_bottom = old_tex.expand_margin_bottom
	elif existing_sb is StyleBoxFlat and new_stylebox is StyleBoxFlat:
		var old_flat = existing_sb as StyleBoxFlat
		var new_flat = new_stylebox as StyleBoxFlat
		if old_flat.expand_margin_left > 0.0:
			new_flat.expand_margin_left = old_flat.expand_margin_left
		if old_flat.expand_margin_top > 0.0:
			new_flat.expand_margin_top = old_flat.expand_margin_top
		if old_flat.expand_margin_right > 0.0:
			new_flat.expand_margin_right = old_flat.expand_margin_right
		if old_flat.expand_margin_bottom > 0.0:
			new_flat.expand_margin_bottom = old_flat.expand_margin_bottom

	return new_stylebox

func _build_stylebox_flat(entry: Dictionary, shadow_effect: Variant, svg_key: String) -> StyleBoxFlat:
	# Build programmatically styled StyleBoxFlat
	var flat_sb = StyleBoxFlat.new()
	
	# Load SVG content to extract stroke, stroke-width, rx, and circle geometry
	var w = float(entry.get("width", 200.0))
	var h = float(entry.get("height", 60.0))
	var radius = -1
	var svg_path = _owner.image_folder.path_join(svg_key)
	var svg_content = ""
	if FileAccess.file_exists(svg_path):
		var file = FileAccess.open(svg_path, FileAccess.READ)
		if file:
			svg_content = file.get_as_text()
			file.close()
			
			var regex = RegEx.new()
			regex.compile("<rect[^>]+rx=\"([0-9.]+)\"")
			var result = regex.search(svg_content)
			if result:
				radius = int(float(result.get_string(1)))
			else:
				var circle_regex = RegEx.new()
				circle_regex.compile("<circle[^>]+r=\"([0-9.]+)\"")
				var circle_result = circle_regex.search(svg_content)
				if circle_result:
					radius = int(float(circle_result.get_string(1)))
				
	if radius < 0:
		radius = int(min(w, h) / 2.0)
		
	flat_sb.corner_radius_top_left = radius
	flat_sb.corner_radius_top_right = radius
	flat_sb.corner_radius_bottom_right = radius
	flat_sb.corner_radius_bottom_left = radius
	
	# Enable corner details so the capsule looks perfect/smooth
	flat_sb.corner_detail = 12
	
	# Extract shadow color from Figma effect
	var shadow_col_dict: Dictionary = {}
	if shadow_effect is Dictionary:
		shadow_col_dict = shadow_effect.get("color", {})
	var r = float(shadow_col_dict.get("r", 0.0))
	var g = float(shadow_col_dict.get("g", 0.0))
	var b = float(shadow_col_dict.get("b", 0.0))
	var a = float(shadow_col_dict.get("a", 1.0))
	var neon_color = Color(r, g, b, a)
	
	# Parse stroke color & border width directly from the SVG if available
	# Ensures white lines (or custom strokes) are preserved and never covered by the glow
	var stroke_color = neon_color
	var has_explicit_stroke = false
	var border_width = 2 if shadow_effect != null else 0
	if svg_content != "":
		var stroke_regex = RegEx.new()
		stroke_regex.compile("stroke=\"([^\"]+)\"")
		var stroke_match = stroke_regex.search(svg_content)
		if stroke_match:
			var s_val = stroke_match.get_string(1).strip_edges()
			if s_val != "" and s_val.to_lower() != "none":
				stroke_color = Color.from_string(s_val, neon_color)
				has_explicit_stroke = true
				border_width = 2
				
		var sw_regex = RegEx.new()
		sw_regex.compile("stroke-width=\"([0-9.]+)")
		var sw_match = sw_regex.search(svg_content)
		if sw_match and has_explicit_stroke:
			border_width = int(round(float(sw_match.get_string(1))))
			
	# Border width & color
	flat_sb.border_width_left = border_width
	flat_sb.border_width_top = border_width
	flat_sb.border_width_right = border_width
	flat_sb.border_width_bottom = border_width
	flat_sb.border_color = stroke_color
	
	# Background color from Figma fills or childFills (with SVG layer/group opacity preserved):
	var fills = entry.get("fills", [])
	if fills.is_empty():
		fills = entry.get("childFills", [])
		
	var solid_fill = _find_solid_fill(fills)
	if solid_fill != null:
		var fill_col_dict = solid_fill.get("color", {})
		var fr = float(fill_col_dict.get("r", 0.0))
		var fg = float(fill_col_dict.get("g", 0.0))
		var fb = float(fill_col_dict.get("b", 0.0))
		var fopacity = float(solid_fill.get("opacity", 1.0))
		var fa = float(fill_col_dict.get("a", fopacity))
		fa = _owner._svg_utils.extract_svg_opacity(svg_content, fa)
		flat_sb.bg_color = Color(fr, fg, fb, fa)
	elif svg_content != "" and (svg_content.contains("<rect") or svg_content.contains("<path")) and svg_content.contains("fill=\""):
		# Fallback: extract explicit fill color and layer/fill opacity directly from SVG <rect> or <path>
		var shape_fill_regex = RegEx.new()
		shape_fill_regex.compile("<(?:rect|path)[^>]+\\bfill=\"(?!none\")([^\"]+)\"")
		var sf_match = shape_fill_regex.search(svg_content)
		if sf_match:
			var parsed_col = Color.from_string(sf_match.get_string(1).strip_edges(), Color(0.08, 0.08, 0.1, 1.0))
			parsed_col.a = _owner._svg_utils.extract_svg_opacity(svg_content, parsed_col.a)
			flat_sb.bg_color = parsed_col
		elif has_explicit_stroke or svg_key.to_lower().contains("button"):
			flat_sb.bg_color = Color(0, 0, 0, 0)
		else:
			flat_sb.bg_color = Color(0.08, 0.08, 0.1, 0.6)
	elif svg_key.to_lower().contains("button") or has_explicit_stroke:
		flat_sb.bg_color = Color(0, 0, 0, 0)
	else:
		var name_lower = svg_key.to_lower()
		if fills.is_empty() and (name_lower.contains("color") or name_lower.contains("selection") or "<circle" in svg_content):
			flat_sb.bg_color = Color(0, 0, 0, 0)
			flat_sb.draw_center = false
		else:
			flat_sb.bg_color = Color(0.08, 0.08, 0.1, 0.6) # Fallback bg_color

	# Approximate Figma mix-blend-mode:multiply over dark UI backgrounds when rendering with normal alpha blending
	if _owner._svg_utils.has_multiply_blend_mode(svg_content) and flat_sb.bg_color.a > 0.0:
		var multiply_dark_factor = 0.16
		flat_sb.bg_color = Color(
			flat_sb.bg_color.r * multiply_dark_factor,
			flat_sb.bg_color.g * multiply_dark_factor,
			flat_sb.bg_color.b * multiply_dark_factor,
			flat_sb.bg_color.a
		)
	
	# Shadow parameters from Figma:
	var offset_dict: Dictionary = {}
	if shadow_effect is Dictionary:
		offset_dict = shadow_effect.get("offset", {})
	var ox = float(offset_dict.get("x", 0.0))
	var oy = float(offset_dict.get("y", 0.0))
	flat_sb.shadow_offset = Vector2(ox, oy)
	
	var shadow_radius = 0.0
	var shadow_spread = 0.0
	if shadow_effect is Dictionary:
		shadow_radius = float(shadow_effect.get("radius", 40.0))
		shadow_spread = float(shadow_effect.get("spread", 0.0))
	
	# Vibrant, bright neon shadow calculation
	flat_sb.shadow_size = int(round((shadow_radius + shadow_spread) * 0.42))
	if shadow_effect == null:
		flat_sb.shadow_size = 0
	if shadow_effect != null and flat_sb.shadow_size < 12:
		flat_sb.shadow_size = int(shadow_radius * 0.25)
	if shadow_effect != null:
		var shadow_alpha = clamp(a * 0.9, 0.7, 1.0)
		flat_sb.shadow_color = Color(r, g, b, shadow_alpha)
	
	# Set content margins to Godot default buttons margins (L=6, R=6, T=4, B=4)
	flat_sb.content_margin_left = 6.0
	flat_sb.content_margin_right = 6.0
	flat_sb.content_margin_top = 4.0
	flat_sb.content_margin_bottom = 4.0
	
	return flat_sb

func _build_stylebox_texture(entry: Dictionary, svg_key: String) -> StyleBoxTexture:
	# Build StyleBoxTexture using the SVG path
	var tex_sb = StyleBoxTexture.new()
	var svg_path = _owner.image_folder.path_join(svg_key)
	var svg_modified = false
	
	# Load textures sizes to calculate expansion padding margins
	var tex_w = 200.0
	var tex_h = 60.0
	var temp_tex = null
	if ResourceLoader.exists(svg_path):
		temp_tex = ResourceLoader.load(svg_path, "", ResourceLoader.CACHE_MODE_REPLACE)
		if temp_tex:
			var size = temp_tex.get_size()
			tex_w = size.x
			tex_h = size.y
			
	var design_w = float(entry.get("width", tex_w))
	var design_h = float(entry.get("height", tex_h))
	var pad_x = max(0.0, (tex_w - design_w) / 2.0)
	var pad_y = max(0.0, (tex_h - design_h) / 2.0)
	
	# Extract drop shadow offset to compensate for asymmetric SVG padding
	var ox = 0.0
	var oy = 0.0
	var shadow_effect = null
	var effects = entry.get("effects", [])
	for effect in effects:
		if effect is Dictionary and effect.get("type") == "DROP_SHADOW" and effect.get("visible", false):
			shadow_effect = effect
			var offset_dict = effect.get("offset", {})
			ox = float(offset_dict.get("x", 0.0))
			oy = float(offset_dict.get("y", 0.0))
			break
			
	# Inject designed solid background color fills programmatically directly into the SVG
	var fills = entry.get("fills", [])
	if fills.is_empty():
		fills = entry.get("childFills", [])
		
	var solid_fill = _find_solid_fill(fills)
		
	# Clean any old figma_bg_inject rect first, and inject the new one if solid_fill is not null
	if FileAccess.file_exists(svg_path):
		var file = FileAccess.open(svg_path, FileAccess.READ)
		if file:
			var svg_text = file.get_as_text()
			file.close()
			
			# Remove any existing injected background rect
			var regex = RegEx.new()
			regex.compile("<rect\\s+id=\"figma_bg_inject\"[^>]+>")
			var cleaned_svg = regex.sub(svg_text, "", true)
			
			var changed = (cleaned_svg != svg_text)
			svg_text = cleaned_svg
			
			var existing_fill_regex = RegEx.new()
			existing_fill_regex.compile("<(?:rect|path|circle|polygon)\\b[^>]*\\bfill=\"(?!none\")[^\"]+\"")
			var has_existing_fill = existing_fill_regex.search(svg_text) != null
			if solid_fill != null and not has_existing_fill and not svg_key.to_lower().contains("tab"):
				var fill_col_dict = solid_fill.get("color", {})
				var fr = float(fill_col_dict.get("r", 0.0))
				var fg = float(fill_col_dict.get("g", 0.0))
				var fb = float(fill_col_dict.get("b", 0.0))
				var fill_opacity = _owner._svg_utils.extract_svg_opacity(svg_text, float(solid_fill.get("opacity", 1.0)))
				var col = Color(fr, fg, fb)
				var fill_color_hex = "#" + col.to_html(false)
				# Try to parse corner radius (rx) from the SVG's remaining elements first, fallback to half height
				var rx = design_h / 2.0
				var r_regex = RegEx.new()
				r_regex.compile("<rect[^>]+rx=\"([0-9.]+)\"")
				var r_result = r_regex.search(svg_text)
				if r_result:
					rx = float(r_result.get_string(1))
					
				var bg_x = pad_x - ox
				var bg_y = pad_y - oy
				var rect_svg = '<rect id="figma_bg_inject" x="%f" y="%f" width="%f" height="%f" rx="%f" ry="%f" fill="%s" fill-opacity="%f"/>' % [bg_x, bg_y, design_w, design_h, rx, rx, fill_color_hex, fill_opacity]
				
				var svg_tag_end = svg_text.find(">", svg_text.find("<svg"))
				if svg_tag_end != -1:
					svg_text = svg_text.insert(svg_tag_end + 1, "\n" + rect_svg)
					changed = true
					print("Injected Figma solid background fill into SVG: ", svg_path)
					
			if changed:
				var write_file = FileAccess.open(svg_path, FileAccess.WRITE)
				if write_file:
					write_file.store_string(svg_text)
					write_file.close()
					svg_modified = true
	
	# Clean SVG filters (this also might modify the file)
	var old_content = ""
	if FileAccess.file_exists(svg_path):
		var file = FileAccess.open(svg_path, FileAccess.READ)
		if file:
			old_content = file.get_as_text()
			file.close()
			
	_owner._svg_utils.clean_svg_filters(svg_path)
	
	# Check if clean_svg_filters actually modified it
	if not svg_modified and FileAccess.file_exists(svg_path):
		var file = FileAccess.open(svg_path, FileAccess.READ)
		if file:
			var new_content = file.get_as_text()
			file.close()
			if new_content != old_content:
				svg_modified = true
				
	# If the SVG file was modified, force Godot to re-import it so the texture updates in memory
	if svg_modified and Engine.is_editor_hint():
		var file_system = EditorInterface.get_resource_filesystem()
		if file_system:
			file_system.reimport_files([svg_path])
	
	var tex = null
	var chosen_path = svg_path
	var possible_pngs = [
		svg_path.get_basename() + ".png",
		svg_path.get_base_dir().path_join(svg_path.get_file().get_basename().replace(" ", "_") + "_Composited.png"),
		svg_path.get_base_dir().path_join(svg_path.get_file().get_basename() + "_Composited.png")
	]
	for p in possible_pngs:
		if FileAccess.file_exists(p):
			chosen_path = p
			break
	
	# If this shape has a DROP_SHADOW glow or any SVG <filter> effects (drop shadow, inner shadow, color-dodge glow),
	# bake with Inkscape/resvg and embed the ImageTexture directly into the .tres file (no external PNG dependency)
	var svg_has_filters = _owner._svg_utils.has_svg_filters(svg_path)
	if shadow_effect != null or svg_has_filters:
		var comp_png = svg_path.get_base_dir().path_join(svg_path.get_file().get_basename() + "_Composited.png")
		var needs_bake = chosen_path == svg_path or not FileAccess.file_exists(chosen_path) or svg_modified
		if needs_bake:
			if _owner._svg_utils.bake_filtered_svg_to_png(svg_path, comp_png):
				chosen_path = comp_png
		
		# Load raster image and create in-memory ImageTexture so Godot embeds it as a sub-resource directly in the .tres
		if FileAccess.file_exists(chosen_path) and not chosen_path.ends_with(".svg"):
			var img = Image.load_from_file(ProjectSettings.globalize_path(chosen_path))
			if img and not img.is_empty():
				tex_sb.texture = ImageTexture.create_from_image(img)
				tex_w = float(img.get_width())
				tex_h = float(img.get_height())
				pad_x = max(0.0, (tex_w - design_w) / 2.0)
				pad_y = max(0.0, (tex_h - design_h) / 2.0)
	
	# Fallback if texture not yet assigned (e.g. non-glowing shapes or SVG vector textures)
	if tex_sb.texture == null:
		if ResourceLoader.exists(chosen_path):
			tex = ResourceLoader.load(chosen_path, "", ResourceLoader.CACHE_MODE_REPLACE)
			if tex:
				tex_sb.texture = tex
		elif FileAccess.file_exists(chosen_path):
			var img = Image.load_from_file(ProjectSettings.globalize_path(chosen_path))
			if img and not img.is_empty():
				tex_sb.texture = ImageTexture.create_from_image(img)
	
	# Apply expand margins to draw the shadow padding glow outside the button boundaries
	var expand_l = max(0.0, pad_x - ox)
	var expand_r = max(0.0, pad_x + ox)
	var expand_t = max(0.0, pad_y - oy)
	var expand_b = max(0.0, pad_y + oy)
	
	if expand_l > 0.0:
		tex_sb.expand_margin_left = expand_l
	if expand_r > 0.0:
		tex_sb.expand_margin_right = expand_r
	if expand_t > 0.0:
		tex_sb.expand_margin_top = expand_t
	if expand_b > 0.0:
		tex_sb.expand_margin_bottom = expand_b
		
	# Set content margins to Godot default buttons margins (L=6, R=6, T=4, B=4)
	tex_sb.content_margin_left = 6.0
	tex_sb.content_margin_right = 6.0
	tex_sb.content_margin_top = 4.0
	tex_sb.content_margin_bottom = 4.0
	
	return tex_sb

func _find_solid_fill(fills: Array) -> Variant:
	for fill in fills:
		if fill is Dictionary and fill.get("type") == "SOLID":
			var node_name = fill.get("nodeName", "").to_lower()
			if "text" in node_name or "label" in node_name or "vector" in node_name or "icon" in node_name or "path" in node_name:
				continue
			return fill
	return null

func _extract_icon_from_svg(svg_path: String, output_path: String) -> bool:
	if not FileAccess.file_exists(svg_path):
		return false
	var file = FileAccess.open(svg_path, FileAccess.READ)
	if not file:
		return false
	var svg_text = file.get_as_text()
	file.close()
	
	# Find background rect coordinates if present to match viewBox
	var rect_regex = RegEx.new()
	rect_regex.compile("<rect[^>]+x=\"([0-9.]+)\"[^>]+y=\"([0-9.]+)\"[^>]+width=\"([0-9.]+)\"[^>]+height=\"([0-9.]+)\"")
	var r_match = rect_regex.search(svg_text)
	
	# 1. Remove <filter ...>...</filter>
	var filter_regex = RegEx.new()
	filter_regex.compile("<filter[\\s\\S]*?<\\/filter>")
	var cleaned = filter_regex.sub(svg_text, "", true)
	
	# 2. Remove standalone background rect
	var bg_rect_regex = RegEx.new()
	bg_rect_regex.compile("<rect[^>]+fill=[\"']#(?:[0-9a-fA-F]{3,8})[\"'][^>]*\\/?>")
	cleaned = bg_rect_regex.sub(cleaned, "", true)
	
	# 3. Remove empty groups
	var empty_g_regex = RegEx.new()
	empty_g_regex.compile("<g\\s*>\\s*<\\/g>")
	cleaned = empty_g_regex.sub(cleaned, "", true)
	
	# 4. Remove empty defs
	var empty_defs_regex = RegEx.new()
	empty_defs_regex.compile("<defs>\\s*<\\/defs>")
	cleaned = empty_defs_regex.sub(cleaned, "", true)
	
	# 5. Align SVG canvas size and viewBox to button body if rect was found
	if r_match:
		var rx = r_match.get_string(1)
		var ry = r_match.get_string(2)
		var rw = r_match.get_string(3)
		var rh = r_match.get_string(4)
		var svg_tag_regex = RegEx.new()
		svg_tag_regex.compile("<svg\\s+width=\"[0-9.]+\"\\s+height=\"[0-9.]+\"\\s+viewBox=\"[^\"]+\"")
		var new_tag = '<svg width="%d" height="%d" viewBox="%s %s %s %s"' % [int(float(rw)), int(float(rh)), rx, ry, rw, rh]
		cleaned = svg_tag_regex.sub(cleaned, new_tag)
	
	if not (cleaned.contains("<path") or cleaned.contains("<polygon") or cleaned.contains("<circle")):
		return false
		
	var out_file = FileAccess.open(output_path, FileAccess.WRITE)
	if not out_file:
		return false
	out_file.store_string(cleaned.strip_edges())
	out_file.close()
	return true

func _extract_and_assign_button_icon(entry: Dictionary, svg_key: String, defer_refresh: bool = false) -> void:
	if svg_key.to_lower().contains("tab"):
		return
		
	var target_base = _owner.control_type_edit.text.strip_edges()
	if _owner.theme_variations.has(target_base):
		target_base = _owner.theme_variations[target_base]
	if target_base != "" and target_base != "Button" and not _owner.theme_variations.get(_owner.custom_type_name_edit.text.strip_edges(), "") == "Button":
		return
		
	var svg_path = _owner.image_folder.path_join(svg_key)
	if not FileAccess.file_exists(svg_path):
		return
		
	var base_stem = svg_key.get_basename()
	for s in ["_-_hover", "_-_regular", "_-_pressed", "_-_disabled", "- hover", "- regular", "- pressed", "- disabled", "_hover", "_regular", "_pressed", "_disabled"]:
		if base_stem.to_lower().ends_with(s):
			base_stem = base_stem.substr(0, base_stem.length() - s.length())
			break
			
	var icon_name = base_stem + "_icon.svg"
	var icon_path = _owner.image_folder.path_join(icon_name)
	
	var extracted = _extract_icon_from_svg(svg_path, icon_path)
	if not extracted:
		return
		
	if Engine.is_editor_hint():
		var fs = EditorInterface.get_resource_filesystem()
		if fs:
			if FileAccess.file_exists(icon_path + ".import"):
				fs.reimport_files([icon_path])
			else:
				fs.update_file(icon_path)
				fs.scan()
			
	var control_type = ""
	if _owner.custom_type_check.button_pressed and _owner.custom_type_name_edit.text.strip_edges() != "":
		control_type = _owner.custom_type_name_edit.text.strip_edges()
	elif _owner.control_type_edit.text.strip_edges() != "":
		control_type = _owner.control_type_edit.text.strip_edges()
		
	if control_type == "" or control_type.to_lower() == "button":
		var words = base_stem.replace("-", "_").split("_", false)
		var pascal_name = ""
		for w in words:
			pascal_name += w.capitalize()
		control_type = pascal_name.replace(" ", "")
		if not control_type.to_lower().ends_with("button"):
			control_type += "Button"
			
	if not _owner.theme_parts.has(control_type):
		_owner.theme_parts[control_type] = {}
	if not _owner.theme_parts[control_type].has("icons"):
		_owner.theme_parts[control_type]["icons"] = {}
		
	_owner.theme_parts[control_type]["icons"]["icon"] = {
		"id": control_type.to_snake_case() + "_icon",
		"value": icon_path
	}
	
	if control_type != "Button" and not _owner.theme_variations.has(control_type):
		_owner.theme_variations[control_type] = "Button"


	if not defer_refresh:
		_owner._config.save_config()
		_owner._parts_manager.refresh_parts_tree()
		_owner._preview.apply_preview()
	print("Extracted icon and assigned to ", control_type, ".icons.icon: ", icon_path)
