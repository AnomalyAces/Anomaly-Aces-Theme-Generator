@tool
extends RefCounted
## SVG file operations — scanning directories, cleaning filters, DPI reimport.

var _owner  # Reference to AceThemeGenerator

var _pending_modified_files: Array[String] = []

func _init(owner) -> void:
	_owner = owner

func scan_for_svgs(dir_path: String, out_files: Array[String]) -> void:
	var dir = DirAccess.open(dir_path)
	if dir:
		dir.list_dir_begin()
		var file_name = dir.get_next()
		while file_name != "":
			if dir.current_is_dir():
				if not file_name.begins_with("."):
					scan_for_svgs(dir_path.path_join(file_name), out_files)
			else:
				if file_name.ends_with(".svg"):
					out_files.append(dir_path.path_join(file_name))
			file_name = dir.get_next()
		dir.list_dir_end()

func reimport_svgs_as_dpi_textures(dir_path: String) -> void:
	if not Engine.is_editor_hint():
		return
	if dir_path.strip_edges() == "":
		return
		
	var files_to_reimport: Array[String] = []
	scan_for_svgs(dir_path, files_to_reimport)
	
	if files_to_reimport.is_empty():
		return
		
	var modified_files: Array[String] = []
	for file_path in files_to_reimport:
		clean_svg_filters(file_path)
		var import_path = file_path + ".import"
		var needs_modify = true
		var config = ConfigFile.new()
		
		if FileAccess.file_exists(import_path):
			var err = config.load(import_path)
			if err == OK:
				var current_importer = config.get_value("remap", "importer", "")
				var current_type = config.get_value("remap", "type", "")
				if current_importer == "svg" and current_type == "DPITexture":
					needs_modify = false
					
		if needs_modify:
			config.set_value("remap", "importer", "svg")
			config.set_value("remap", "type", "DPITexture")
			config.set_value("deps", "source_file", file_path)
			
			if config.has_section_key("remap", "path"):
				config.erase_section_key("remap", "path")
			if config.has_section_key("deps", "dest_files"):
				config.erase_section_key("deps", "dest_files")
				
			if config.has_section("params"):
				config.erase_section("params")
			config.set_value("params", "base_scale", 1.0)
			config.set_value("params", "saturation", 1.0)
			config.set_value("params", "color_map", {})
			config.set_value("params", "compress", true)
			
			var save_err = config.save(import_path)
			if save_err == OK:
				modified_files.append(file_path)
			else:
				printerr("Failed to save import file: ", import_path, " Error: ", save_err)

	if not modified_files.is_empty():
		_pending_modified_files = modified_files
		print("Reimporting ", _pending_modified_files.size(), " SVGs as DPITextures...")
		var file_system = EditorInterface.get_resource_filesystem()
		if file_system:
			var root = EditorInterface.get_base_control()
			if root:
				root.get_tree().process_frame.connect(on_process_frame_reimport, CONNECT_ONE_SHOT)
			else:
				file_system.reimport_files(_pending_modified_files)

func on_process_frame_reimport() -> void:
	var file_system = EditorInterface.get_resource_filesystem()
	if file_system and not _pending_modified_files.is_empty():
		file_system.reimport_files(_pending_modified_files)
		print("Reimport completed.")
		_pending_modified_files.clear()

func clean_svg_filters(file_path: String) -> void:
	if not FileAccess.file_exists(file_path):
		return
	var file = FileAccess.open(file_path, FileAccess.READ)
	if not file:
		return
	var content = file.get_as_text()
	file.close()
	
	var regex = RegEx.new()
	var err = regex.compile("filter=[\"']url\\(#[^\"']*\\)[\"']")
	if err != OK:
		return
		
	var new_content = regex.sub(content, "", true)
	
	# Automatically un-crop SVGs exported from Figma with cropped viewBoxes
	var filter_regex = RegEx.new()
	filter_regex.compile("<filter[^>]+width=\"([0-9.]+)\"[^>]+height=\"([0-9.]+)\"")
	var f_match = filter_regex.search(content)
	if f_match:
		var fw = int(round(float(f_match.get_string(1))))
		var fh = int(round(float(f_match.get_string(2))))
		var svg_tag_regex = RegEx.new()
		svg_tag_regex.compile("<svg\\s+width=\"([0-9.]+)\"\\s+height=\"([0-9.]+)\"\\s+viewBox=\"([0-9.]+)\\s+([0-9.]+)\\s+([0-9.]+)\\s+([0-9.]+)\"")
		var s_match = svg_tag_regex.search(content)
		if s_match:
			var sw = float(s_match.get_string(1))
			var sh = float(s_match.get_string(2))
			var vx = float(s_match.get_string(3))
			var vy = float(s_match.get_string(4))
			if fw > sw and fh > sh and (vx > 0.0 or vy > 0.0):
				var new_tag = '<svg width="%d" height="%d" viewBox="0 0 %d %d"' % [fw, fh, fw, fh]
				new_content = svg_tag_regex.sub(new_content, new_tag)

	if file_path.to_lower().contains("color_selection") or file_path.to_lower().contains("circle"):
		var circle_regex = RegEx.new()
		circle_regex.compile("<circle[^>]+r=\"([0-9.]+)\"[^>]+stroke-width=\"([0-9.]+)\"")
		var c_match = circle_regex.search(content)
		if c_match:
			var cr = float(c_match.get_string(1))
			var csw = float(c_match.get_string(2))
			var full_dim = int(round((cr + csw / 2.0) * 2.0))
			var svg_tag_regex2 = RegEx.new()
			svg_tag_regex2.compile("<svg\\s+width=\"([0-9.]+)\"\\s+height=\"([0-9.]+)\"\\s+viewBox=\"([0-9.]+)\\s+([0-9.]+)\\s+([0-9.]+)\\s+([0-9.]+)\"")
			var s_match2 = svg_tag_regex2.search(content)
			if s_match2:
				var sw2 = float(s_match2.get_string(1))
				var vx2 = float(s_match2.get_string(3))
				if full_dim > sw2 and vx2 > 0.0:
					var new_tag = '<svg width="%d" height="%d" viewBox="0 0 %d %d"' % [full_dim, full_dim, full_dim, full_dim]
					new_content = svg_tag_regex2.sub(new_content, new_tag)

	# Normalize <g opacity="X" style="mix-blend-mode:Y"><rect .../></g> so fill-opacity and blend mode are explicit on <rect>
	# and unsupported CSS mix-blend-mode is removed (preserves exact alpha and multiply intent in StyleBoxFlat parsing).
	var blend_group_regex = RegEx.new()
	blend_group_regex.compile("<g\\s+opacity=\"([0-9.]+)\"\\s+style=\"mix-blend-mode:([^\"\\s;]+)[^\"]*\"\\s*>\\s*(<rect[^>]+/>)\\s*</g>")
	var bg_match = blend_group_regex.search(new_content)
	if bg_match:
		var g_opacity = bg_match.get_string(1)
		var g_blend = bg_match.get_string(2).strip_edges().to_lower()
		var inner_rect = bg_match.get_string(3)
		var extra_attrs = ""
		if not inner_rect.contains("fill-opacity="):
			extra_attrs += ' fill-opacity="%s"' % g_opacity
		if g_blend != "" and not inner_rect.contains("data-blend-mode="):
			extra_attrs += ' data-blend-mode="%s"' % g_blend
		if extra_attrs != "":
			var updated_rect = inner_rect.replace("/>", extra_attrs + "/>")
			new_content = new_content.replace(bg_match.get_string(0), updated_rect)
					
	if new_content != content:
		var write_file = FileAccess.open(file_path, FileAccess.WRITE)
		if write_file:
			write_file.store_string(new_content)
			write_file.close()
			print("Cleaned unsupported filters / uncropped SVG: ", file_path)

func has_svg_filters(file_path: String) -> bool:
	if not FileAccess.file_exists(file_path):
		return false
	var file = FileAccess.open(file_path, FileAccess.READ)
	if not file:
		return false
	var content = file.get_as_text()
	file.close()
	return content.contains("<filter ")

func has_multiply_blend_mode(svg_content: String) -> bool:
	if svg_content == "":
		return false
	var lower = svg_content.to_lower()
	return lower.contains("mix-blend-mode:multiply") or lower.contains("mix-blend-mode: multiply") or lower.contains('data-blend-mode="multiply"')

func extract_svg_opacity(svg_content: String, metadata_fill_opacity: float = 1.0) -> float:
	if svg_content == "":
		return clamp(metadata_fill_opacity, 0.0, 1.0)

	# Ignore any previously injected background rect
	var strip_inject = RegEx.new()
	strip_inject.compile("<rect\\s+id=\"figma_bg_inject\"[^>]+>")
	var clean_svg = strip_inject.sub(svg_content, "", true)

	var layer_opacity: float = 1.0

	# Check group-level opacity (<g ... opacity="0.68" ...>) which Figma does not include in SolidPaint.opacity
	var g_op_regex = RegEx.new()
	g_op_regex.compile("<g\\b[^>]*\\bopacity=\"([0-9.]+)\"")
	var g_match = g_op_regex.search(clean_svg)
	if g_match:
		layer_opacity *= clamp(float(g_match.get_string(1)), 0.0, 1.0)

	# Check rect-level node opacity (<rect ... opacity="0.68" ...>)
	var r_op_regex = RegEx.new()
	r_op_regex.compile("<rect\\b[^>]*\\b(?<!fill-)(?<!stroke-)opacity=\"([0-9.]+)\"")
	var r_match = r_op_regex.search(clean_svg)
	if r_match:
		layer_opacity *= clamp(float(r_match.get_string(1)), 0.0, 1.0)

	# If metadata fill opacity is still 1.0, also honor explicit fill-opacity on <rect>
	var effective_fill_opacity = metadata_fill_opacity
	if effective_fill_opacity >= 0.999:
		var rf_op_regex = RegEx.new()
		rf_op_regex.compile("<rect\\b[^>]*\\bfill-opacity=\"([0-9.]+)\"")
		var rf_match = rf_op_regex.search(clean_svg)
		if rf_match:
			effective_fill_opacity = clamp(float(rf_match.get_string(1)), 0.0, 1.0)

	return clamp(effective_fill_opacity * layer_opacity, 0.0, 1.0)

func restore_svg_filters_in_memory(svg_content: String) -> String:
	# Collect all <filter id="filter..."> definitions in document order
	var id_regex = RegEx.new()
	id_regex.compile("<filter[^>]+id=\"(filter[^\"]+)\"")
	var id_matches = id_regex.search_all(svg_content)
	if id_matches.is_empty():
		return svg_content

	var filter_ids: Array[String] = []
	for m in id_matches:
		var fid = m.get_string(1)
		if not filter_ids.has(fid):
			filter_ids.append(fid)

	# Track which filter IDs are already bound in the SVG
	var already_bound: Dictionary = {}
	var bound_regex = RegEx.new()
	bound_regex.compile("filter=[\"']url\\(#([^\"']+)\\)[\"']")
	for bm in bound_regex.search_all(svg_content):
		already_bound[bm.get_string(1)] = true

	var unused_filters: Array[String] = []
	for fid in filter_ids:
		if not already_bound.has(fid):
			unused_filters.append(fid)

	# Re-attach each unused filter in order to <g> tags missing a filter attribute
	var restored = svg_content
	if not unused_filters.is_empty():
		var g_regex = RegEx.new()
		g_regex.compile("<g\\b([^>]*)>")
		var g_matches = g_regex.search_all(restored)
		var rebuilt = ""
		var last_end = 0
		var next_filter_idx = 0
		for gm in g_matches:
			var attrs = gm.get_string(1)
			rebuilt += restored.substr(last_end, gm.get_start() - last_end)
			if not attrs.contains("filter=") and next_filter_idx < unused_filters.size():
				var fid = unused_filters[next_filter_idx]
				next_filter_idx += 1
				var trimmed_attrs = attrs.strip_edges()
				if trimmed_attrs != "":
					rebuilt += '<g filter="url(#%s)" %s>' % [fid, trimmed_attrs]
				else:
					rebuilt += '<g filter="url(#%s)">' % fid
			else:
				rebuilt += gm.get_string(0)
			last_end = gm.get_end()
		rebuilt += restored.substr(last_end)
		restored = rebuilt

	# Expand viewBox to the union of original viewBox and all <filter x y width height> bounds
	# so multi-filter glows and shadows (e.g. Title_1/2/3-Star) are never cropped.
	var svg_tag_regex = RegEx.new()
	svg_tag_regex.compile("<svg\\s+width=\"([0-9.eE+-]+)\"\\s+height=\"([0-9.eE+-]+)\"\\s+viewBox=\"([0-9.eE+-]+)\\s+([0-9.eE+-]+)\\s+([0-9.eE+-]+)\\s+([0-9.eE+-]+)\"")
	var svg_match = svg_tag_regex.search(restored)
	if svg_match:
		var min_x = float(svg_match.get_string(3))
		var min_y = float(svg_match.get_string(4))
		var max_x = min_x + float(svg_match.get_string(5))
		var max_y = min_y + float(svg_match.get_string(6))

		var fbox_regex = RegEx.new()
		fbox_regex.compile("<filter[^>]+x=\"([0-9.eE+-]+)\"[^>]+y=\"([0-9.eE+-]+)\"[^>]+width=\"([0-9.eE+-]+)\"[^>]+height=\"([0-9.eE+-]+)\"")
		for fm in fbox_regex.search_all(restored):
			var fx = float(fm.get_string(1))
			var fy = float(fm.get_string(2))
			var fw = float(fm.get_string(3))
			var fh = float(fm.get_string(4))
			min_x = min(min_x, fx)
			min_y = min(min_y, fy)
			max_x = max(max_x, fx + fw)
			max_y = max(max_y, fy + fh)

		var out_w = int(ceil(max_x - min_x))
		var out_h = int(ceil(max_y - min_y))
		var new_svg_tag = '<svg width="%d" height="%d" viewBox="%s %s %d %d"' % [out_w, out_h, str(floor(min_x)), str(floor(min_y)), out_w, out_h]
		restored = svg_tag_regex.sub(restored, new_svg_tag)

	return restored

func _find_inkscape_executable() -> String:
	var candidates: Array[String] = [
		"C:/Program Files/Inkscape/bin/inkscape.com",
		"C:/Program Files/Inkscape/bin/inkscape.exe",
		"C:/Program Files (x86)/Inkscape/bin/inkscape.com",
		"C:/Program Files (x86)/Inkscape/bin/inkscape.exe"
	]
	for c in candidates:
		if FileAccess.file_exists(c):
			return c
	# Fallback to PATH lookup (Linux/macOS or custom PATH on Windows)
	var test_out = []
	if OS.execute("inkscape", ["--version"], test_out) == 0:
		return "inkscape"
	return ""

func bake_filtered_svg_to_png(svg_path: String, out_png_path: String) -> bool:
	if not FileAccess.file_exists(svg_path):
		return false
	var f = FileAccess.open(svg_path, FileAccess.READ)
	if not f:
		return false
	var raw_svg = f.get_as_text()
	f.close()

	var restored_svg = restore_svg_filters_in_memory(raw_svg)

	var global_out = ProjectSettings.globalize_path(out_png_path)
	var tmp_svg_global = global_out.get_base_dir().path_join("_tmp_bake_" + svg_path.get_file())
	var tf = FileAccess.open(tmp_svg_global, FileAccess.WRITE)
	if not tf:
		printerr("Failed to create temp SVG for baking: ", tmp_svg_global)
		return false
	tf.store_string(restored_svg)
	tf.close()

	var baked_ok = false
	var output = []

	# 1. Try Inkscape CLI (full SVG 1.1/2 filter support: drop shadow, inner shadow, color-dodge glow)
	var inkscape_bin = _find_inkscape_executable()
	if inkscape_bin != "":
		var exit_code = OS.execute(inkscape_bin, [
			tmp_svg_global,
			"--export-type=png",
			"--export-area-drawing",
			"--export-filename=" + global_out
		], output, true)
		if exit_code == 0 and FileAccess.file_exists(out_png_path):
			baked_ok = true
		else:
			printerr("Inkscape bake failed (exit=", exit_code, ") for ", svg_path, ": ", output)

	# 2. Fallback to Python resvg_py if Inkscape is unavailable or failed
	if not baked_ok:
		output.clear()
		var py_script = "import resvg_py, sys\ns = open(sys.argv[1], encoding='utf-8').read()\nopen(sys.argv[2], 'wb').write(resvg_py.svg_to_bytes(svg_string=s))\n"
		var py_exit = OS.execute("python", ["-c", py_script, tmp_svg_global, global_out], output, true)
		if py_exit == 0 and FileAccess.file_exists(out_png_path):
			baked_ok = true
		elif inkscape_bin == "":
			printerr("SVG filter baking failed: neither Inkscape nor Python resvg_py is available. Output: ", output)

	# Always remove the temporary restored SVG
	if FileAccess.file_exists(tmp_svg_global):
		DirAccess.remove_absolute(tmp_svg_global)

	if baked_ok:
		print("Baked filtered SVG to PNG: ", out_png_path)
	return baked_ok
