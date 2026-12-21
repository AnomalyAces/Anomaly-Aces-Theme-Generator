@tool
extends RefCounted
## Compile final .tres Theme, package files, rewrite paths, export standalone preview scene.

var _owner  # Reference to AceThemeGenerator

func _init(owner) -> void:
	_owner = owner

# Generate native Godot Theme resource
func on_compile_pressed() -> void:
	if _owner.has_method("set_status"):
		await _owner.set_status("Compiling Godot Theme package...", true)
	var out_path = _owner.output_file.strip_edges()
	if out_path == "":
		printerr("No output path specified!")
		if _owner.has_method("set_status"):
			_owner.set_status("No output path specified.", false)
		return

	_owner._config.ensure_dir_exists(out_path.get_base_dir())

	_align_slider_margins_on_disk()
	_align_button_state_margins_on_disk()
	_align_tab_state_margins_on_disk()

	var existing_theme_uid = _extract_header_uid(out_path)
	var theme = _owner._builder.build_theme()
	var err = ResourceSaver.save(theme, out_path)
	if err == OK:
		if existing_theme_uid != "":
			_apply_header_uid(out_path, existing_theme_uid)
		print("Theme Resource generated successfully at: ", out_path)
		export_theme_package(out_path.get_base_dir())
		if Engine.is_editor_hint():
			EditorInterface.get_resource_filesystem().scan()
		var status_msg = "Theme compiled and exported successfully!"
		if _owner.auto_copy_external and _owner.external_export_dir.strip_edges() != "":
			var ext_res = copy_theme_to_external_dir(_owner.external_export_dir, false)
			if ext_res.get("ok", false):
				status_msg = "Theme compiled & copied (%d files) to external project!" % int(ext_res.get("copied", 0))
			else:
				status_msg = "Theme compiled, but external copy failed: " + str(ext_res.get("error", "Unknown error"))
		if _owner.has_method("set_status"):
			_owner.set_status(status_msg, false)
	else:
		printerr("Failed to save Theme Resource at: ", out_path, " Error: ", err)
		if _owner.has_method("set_status"):
			_owner.set_status("Failed to save Theme Resource.", false)

func export_theme_package(target_dir: String) -> void:
	print("Packaging theme to target directory: ", target_dir)
	var target_res_dir = target_dir.path_join("ResourceFiles")
	var target_img_dir = target_dir.path_join("Images")
	var target_font_dir = target_dir.path_join("Fonts")
	
	_owner._config.ensure_dir_exists(target_dir)
	_owner._config.ensure_dir_exists(target_res_dir)
	_owner._config.ensure_dir_exists(target_img_dir)
	_owner._config.ensure_dir_exists(target_font_dir)

	# Snapshot existing [gd_resource uid="..."] headers before copying/patching so UIDs are preserved on re-export
	var existing_header_uids: Dictionary = {}
	var pre_existing_files: Array[String] = []
	_collect_files_recursive(target_dir, ["tres", "theme"], pre_existing_files)
	for existing_f in pre_existing_files:
		var uid_val = _extract_header_uid(existing_f)
		if uid_val != "":
			existing_header_uids[existing_f] = uid_val
	
	var files_to_copy: Dictionary = {}
	var path_replacements: Dictionary = {}
	
	# Copy local configuration file as part of the package to make it round-trippable
	files_to_copy[_owner.CONFIG_FILE_PATH] = target_dir.path_join("config.json")
	path_replacements[_owner.CONFIG_FILE_PATH] = target_dir.path_join("config.json")
	
	# Add directory paths to path replacements so the exported config.json updates settings correctly
	path_replacements[_owner.image_folder] = target_img_dir
	path_replacements[_owner.fonts_folder] = target_font_dir
	
	# Copy metadata file if configured (prefer the theme's configured metadata_file over stale working fallback)
	if _owner.metadata_file != "":
		var meta_filename = _owner.metadata_file.get_file()
		var source_meta_path = ""
		if FileAccess.file_exists(_owner.metadata_file):
			source_meta_path = _owner.metadata_file
		elif FileAccess.file_exists("res://addons/anomalyAcesThemeGenerator/working/Metadata".path_join(meta_filename)):
			source_meta_path = "res://addons/anomalyAcesThemeGenerator/working/Metadata".path_join(meta_filename)
			
		if source_meta_path != "":
			var target_meta_dir = target_dir.path_join("Metadata")
			_owner._config.ensure_dir_exists(target_meta_dir)
			var new_meta_path = target_meta_dir.path_join(meta_filename)
			files_to_copy[source_meta_path] = new_meta_path
			path_replacements[_owner.metadata_file] = new_meta_path
	
	for ctrl_type in _owner.theme_parts.keys():
		var section = _owner.theme_parts[ctrl_type]
		
		# 1. Scan styleboxes
		if section.has("styleboxes"):
			for sb_name in section["styleboxes"].keys():
				var sb_val = _owner.get_part_value(section["styleboxes"][sb_name])
				if sb_val is String and sb_val.begins_with("res://"):
					var old_sb_path = sb_val
					var sb_filename = old_sb_path.get_file()
					
					var source_sb_path = ""
					if FileAccess.file_exists(old_sb_path):
						source_sb_path = old_sb_path
					elif FileAccess.file_exists("res://addons/anomalyAcesThemeGenerator/working/ResourceFiles".path_join(sb_filename)):
						source_sb_path = "res://addons/anomalyAcesThemeGenerator/working/ResourceFiles".path_join(sb_filename)
						
					if source_sb_path != "":
						var new_sb_path = target_res_dir.path_join(sb_filename)
						files_to_copy[source_sb_path] = new_sb_path
						path_replacements[old_sb_path] = new_sb_path
					
					# Open StyleBox file to scan for referenced textures (images)
					var check_sb_path = source_sb_path if source_sb_path != "" else old_sb_path
					if FileAccess.file_exists(check_sb_path):
						var file = FileAccess.open(check_sb_path, FileAccess.READ)
						if file:
							var content = file.get_as_text()
							file.close()
							
							var regex = RegEx.new()
							regex.compile('path="(res://[^"]+)"')
							var results = regex.search_all(content)
							for result in results:
								var old_img_path = result.get_string(1)
								var img_filename = old_img_path.get_file()
								
								# Resolve the best source path for this image
								var source_img_path = ""
								if FileAccess.file_exists(_owner.image_folder.path_join(img_filename)):
									source_img_path = _owner.image_folder.path_join(img_filename)
								elif FileAccess.file_exists("res://addons/anomalyAcesThemeGenerator/working/Images".path_join(img_filename)):
									source_img_path = "res://addons/anomalyAcesThemeGenerator/working/Images".path_join(img_filename)
								elif FileAccess.file_exists(old_img_path):
									source_img_path = old_img_path
									
								if source_img_path != "":
									var new_img_path = target_img_dir.path_join(img_filename)
									files_to_copy[source_img_path] = new_img_path
									path_replacements[old_img_path] = new_img_path
									
		# 2. Scan fonts (preserve subdirectories such as Fonts/Inter/static/Inter_18pt-Medium.ttf)
		if section.has("fonts"):
			var fonts_root_clean = _owner.fonts_folder.replace("\\", "/").rstrip("/")
			var working_fonts_root = "res://addons/anomalyAcesThemeGenerator/working/Fonts"
			for font_name in section["fonts"].keys():
				var font_val = _owner.get_part_value(section["fonts"][font_name])
				if font_val is String and font_val.begins_with("res://"):
					var old_font_path = font_val
					var old_font_clean = old_font_path.replace("\\", "/")
					var font_filename = old_font_path.get_file()
					var rel_font_path = font_filename
					if fonts_root_clean != "" and old_font_clean.begins_with(fonts_root_clean + "/"):
						rel_font_path = old_font_clean.substr(fonts_root_clean.length() + 1)
					elif old_font_clean.begins_with(working_fonts_root + "/"):
						rel_font_path = old_font_clean.substr(working_fonts_root.length() + 1)
					
					var source_font_path = ""
					if FileAccess.file_exists(old_font_path):
						source_font_path = old_font_path
					elif FileAccess.file_exists(_owner.fonts_folder.path_join(rel_font_path)):
						source_font_path = _owner.fonts_folder.path_join(rel_font_path)
					elif FileAccess.file_exists(_owner.fonts_folder.path_join(font_filename)):
						source_font_path = _owner.fonts_folder.path_join(font_filename)
						rel_font_path = font_filename
					elif FileAccess.file_exists(working_fonts_root.path_join(rel_font_path)):
						source_font_path = working_fonts_root.path_join(rel_font_path)
					elif FileAccess.file_exists(working_fonts_root.path_join(font_filename)):
						source_font_path = working_fonts_root.path_join(font_filename)
						rel_font_path = font_filename
						
					if source_font_path != "":
						var new_font_path = target_font_dir.path_join(rel_font_path)
						files_to_copy[source_font_path] = new_font_path
						path_replacements[old_font_path] = new_font_path
					
		# 3. Scan icons
		if section.has("icons"):
			for icon_name in section["icons"].keys():
				var icon_val = _owner.get_part_value(section["icons"][icon_name])
				if icon_val is String and icon_val.begins_with("res://"):
					var old_icon_path = icon_val
					var icon_filename = old_icon_path.get_file()
					
					var source_icon_path = ""
					if FileAccess.file_exists(_owner.image_folder.path_join(icon_filename)):
						source_icon_path = _owner.image_folder.path_join(icon_filename)
					elif FileAccess.file_exists("res://addons/anomalyAcesThemeGenerator/working/Images".path_join(icon_filename)):
						source_icon_path = "res://addons/anomalyAcesThemeGenerator/working/Images".path_join(icon_filename)
					elif FileAccess.file_exists(old_icon_path):
						source_icon_path = old_icon_path
						
					if source_icon_path != "":
						var new_icon_path = target_img_dir.path_join(icon_filename)
						files_to_copy[source_icon_path] = new_icon_path
						path_replacements[old_icon_path] = new_icon_path
						# Also package any baked _Composited.png companion if present
						if source_icon_path.ends_with(".svg"):
							var comp_src = source_icon_path.get_base_dir().path_join(source_icon_path.get_file().get_basename() + "_Composited.png")
							if FileAccess.file_exists(comp_src):
								files_to_copy[comp_src] = target_img_dir.path_join(comp_src.get_file())

	# Also scan fonts_folder directly to copy all font assets (woff2, ttf, otf) to target package
	if DirAccess.dir_exists_absolute(_owner.fonts_folder):
		var font_dir_access = DirAccess.open(_owner.fonts_folder)
		if font_dir_access:
			font_dir_access.list_dir_begin()
			var fn = font_dir_access.get_next()
			while fn != "":
				if not font_dir_access.current_is_dir() and not fn.ends_with(".import"):
					var src_p = _owner.fonts_folder.path_join(fn)
					var dst_p = target_font_dir.path_join(fn)
					files_to_copy[src_p] = dst_p
					path_replacements[src_p] = dst_p
				fn = font_dir_access.get_next()

	# Copy files to target package
	var copy_errors: Array[String] = []
	for old_path in files_to_copy.keys():
		var new_path = files_to_copy[old_path]
		if old_path == new_path:
			continue
			
		if FileAccess.file_exists(old_path):
			_owner._config.ensure_dir_exists(new_path.get_base_dir())
			var preserved_tex_margins: Dictionary = {}
			if new_path.ends_with(".tres") and FileAccess.file_exists(new_path):
				var existing_dst = ResourceLoader.load(new_path, "", ResourceLoader.CACHE_MODE_REPLACE)
				var incoming_src = ResourceLoader.load(old_path, "", ResourceLoader.CACHE_MODE_REPLACE)
				if existing_dst is StyleBoxFlat and incoming_src is StyleBoxTexture:
					# Preserve manual StyleBoxFlat conversion at destination
					continue
				if existing_dst is StyleBoxTexture and incoming_src is StyleBoxTexture:
					var old_tex = existing_dst as StyleBoxTexture
					preserved_tex_margins = {
						"tml": old_tex.texture_margin_left,
						"tmt": old_tex.texture_margin_top,
						"tmr": old_tex.texture_margin_right,
						"tmb": old_tex.texture_margin_bottom,
						"eml": old_tex.expand_margin_left,
						"emt": old_tex.expand_margin_top,
						"emr": old_tex.expand_margin_right,
						"emb": old_tex.expand_margin_bottom
					}
			var err = DirAccess.copy_absolute(old_path, new_path)
			if err != OK:
				copy_errors.append("Failed to copy %s to %s (Error: %d)" % [old_path, new_path, err])
			else:
				if not preserved_tex_margins.is_empty():
					var copied_sb = ResourceLoader.load(new_path, "", ResourceLoader.CACHE_MODE_REPLACE)
					if copied_sb is StyleBoxTexture:
						var changed_margins = false
						if preserved_tex_margins["tml"] > 0.0 and not is_equal_approx(copied_sb.texture_margin_left, preserved_tex_margins["tml"]):
							copied_sb.texture_margin_left = preserved_tex_margins["tml"]; changed_margins = true
						if preserved_tex_margins["tmt"] > 0.0 and not is_equal_approx(copied_sb.texture_margin_top, preserved_tex_margins["tmt"]):
							copied_sb.texture_margin_top = preserved_tex_margins["tmt"]; changed_margins = true
						if preserved_tex_margins["tmr"] > 0.0 and not is_equal_approx(copied_sb.texture_margin_right, preserved_tex_margins["tmr"]):
							copied_sb.texture_margin_right = preserved_tex_margins["tmr"]; changed_margins = true
						if preserved_tex_margins["tmb"] > 0.0 and not is_equal_approx(copied_sb.texture_margin_bottom, preserved_tex_margins["tmb"]):
							copied_sb.texture_margin_bottom = preserved_tex_margins["tmb"]; changed_margins = true
						if preserved_tex_margins["eml"] > 0.0 and not is_equal_approx(copied_sb.expand_margin_left, preserved_tex_margins["eml"]):
							copied_sb.expand_margin_left = preserved_tex_margins["eml"]; changed_margins = true
						if preserved_tex_margins["emt"] > 0.0 and not is_equal_approx(copied_sb.expand_margin_top, preserved_tex_margins["emt"]):
							copied_sb.expand_margin_top = preserved_tex_margins["emt"]; changed_margins = true
						if preserved_tex_margins["emr"] > 0.0 and not is_equal_approx(copied_sb.expand_margin_right, preserved_tex_margins["emr"]):
							copied_sb.expand_margin_right = preserved_tex_margins["emr"]; changed_margins = true
						if preserved_tex_margins["emb"] > 0.0 and not is_equal_approx(copied_sb.expand_margin_bottom, preserved_tex_margins["emb"]):
							copied_sb.expand_margin_bottom = preserved_tex_margins["emb"]; changed_margins = true
						if changed_margins:
							ResourceSaver.save(copied_sb, new_path)
				if FileAccess.file_exists(new_path + ".import"):
					# Remove any stale .import left over from a previous export into this folder.
					DirAccess.remove_absolute(new_path + ".import")
			# NOTE: .import files are intentionally NOT copied. Copying them duplicates the
			# source asset's UID, which makes Godot resolve working-folder references to the
			# packaged copy (or vice versa). Godot regenerates fresh .import files/UIDs on scan.
		else:
			copy_errors.append("Source file not found: %s" % old_path)
			
	if not copy_errors.is_empty():
		for err_msg in copy_errors:
			printerr(err_msg)
			
	# Update path replacements for the compiled theme itself
	var old_theme_path = _owner.output_file
	var new_theme_path = target_dir.path_join(_owner.output_file.get_file())
	path_replacements[old_theme_path] = new_theme_path

	# Generate the standalone preview scene first so it can also be patched with relative paths
	_export_preview_scene(target_dir, new_theme_path)

	# Build a unified dictionary of all asset source and packaged paths to their relative destinations
	var asset_destinations: Dictionary = {}
	for old_path in files_to_copy.keys():
		var dst_path = files_to_copy[old_path]
		asset_destinations[old_path] = dst_path
		asset_destinations[dst_path] = dst_path

	for old_p in path_replacements.keys():
		var dst_p = path_replacements[old_p]
		asset_destinations[old_p] = dst_p
		asset_destinations[dst_p] = dst_p

	asset_destinations[old_theme_path] = new_theme_path
	asset_destinations[new_theme_path] = new_theme_path
	asset_destinations[_owner.image_folder] = target_img_dir
	asset_destinations[target_img_dir] = target_img_dir
	asset_destinations[_owner.fonts_folder] = target_font_dir
	asset_destinations[target_font_dir] = target_font_dir
	asset_destinations[target_res_dir] = target_res_dir
	asset_destinations["res://addons/anomalyAcesThemeGenerator/working/ResourceFiles"] = target_res_dir
	asset_destinations["res://addons/anomalyAcesThemeGenerator/working/Images"] = target_img_dir
	asset_destinations["res://addons/anomalyAcesThemeGenerator/working/Fonts"] = target_font_dir

	# Sort paths by descending string length so specific longer subpaths replace before parent directories
	var sorted_paths: Array = asset_destinations.keys()
	sorted_paths.sort_custom(func(a: String, b: String): return a.length() > b.length())

	# Recursively collect all packaged files to patch (tres, theme, tscn)
	# NOTE: config.json is intentionally NOT patched so the Theme Generator maintains valid project res:// paths
	var files_to_patch: Array[String] = []
	files_to_patch.append(new_theme_path)
	_collect_files_recursive(target_dir, ["tres", "theme", "tscn"], files_to_patch)
	for new_file_path in files_to_copy.values():
		if not files_to_patch.has(new_file_path):
			var ext = new_file_path.get_extension().to_lower()
			if ext in ["tres", "theme", "tscn"]:
				files_to_patch.append(new_file_path)

	for target_file in files_to_patch:
		var ext = target_file.get_extension().to_lower()
		if not ext in ["tres", "theme", "tscn"]:
			continue

		if not FileAccess.file_exists(target_file):
			continue

		var file = FileAccess.open(target_file, FileAccess.READ)
		if not file:
			continue
		var content = file.get_as_text()
		file.close()

		var file_dir = target_file.get_base_dir()
		var modified = false

		# 1. Exact path replacements
		for old_p in sorted_paths:
			if content.contains(old_p):
				var dest_p = asset_destinations[old_p]
				var rel_p = _get_relative_path(file_dir, dest_p)
				content = content.replace(old_p, rel_p)
				modified = true

		# 2. Safety pass: Replace any remaining paths pointing to target_dir with relative paths
		var target_dir_clean = target_dir.replace("\\", "/").rstrip("/")
		if content.contains(target_dir_clean):
			var dir_regex = RegEx.new()
			dir_regex.compile(target_dir_clean.replace(".", "\\.") + '(/[^"\'\\s\\n\\r]+)')
			var matches = dir_regex.search_all(content)
			for m in matches:
				var full_matched = target_dir_clean + m.get_string(1)
				var rel_p = _get_relative_path(file_dir, full_matched)
				content = content.replace(full_matched, rel_p)
				modified = true

		# 3. Safety pass: Replace any working folder references that may remain
		var working_res = "res://addons/anomalyAcesThemeGenerator/working/ResourceFiles"
		if content.contains(working_res):
			var w_regex = RegEx.new()
			w_regex.compile('res://addons/anomalyAcesThemeGenerator/working/ResourceFiles(/[^"\'\\s\\n\\r]+)')
			var matches = w_regex.search_all(content)
			for m in matches:
				var full_matched = working_res + m.get_string(1)
				var dest_path = target_res_dir + m.get_string(1)
				var rel_p = _get_relative_path(file_dir, dest_path)
				content = content.replace(full_matched, rel_p)
				modified = true

		var working_img = "res://addons/anomalyAcesThemeGenerator/working/Images"
		if content.contains(working_img):
			var w_regex = RegEx.new()
			w_regex.compile('res://addons/anomalyAcesThemeGenerator/working/Images(/[^"\'\\s\\n\\r]+)')
			var matches = w_regex.search_all(content)
			for m in matches:
				var full_matched = working_img + m.get_string(1)
				var dest_path = target_img_dir + m.get_string(1)
				var rel_p = _get_relative_path(file_dir, dest_path)
				content = content.replace(full_matched, rel_p)
				modified = true

		var working_font = "res://addons/anomalyAcesThemeGenerator/working/Fonts"
		if content.contains(working_font):
			var w_regex = RegEx.new()
			w_regex.compile('res://addons/anomalyAcesThemeGenerator/working/Fonts(/[^"\'\\s\\n\\r]+)')
			var matches = w_regex.search_all(content)
			for m in matches:
				var full_matched = working_font + m.get_string(1)
				var dest_path = target_font_dir + m.get_string(1)
				var rel_p = _get_relative_path(file_dir, dest_path)
				content = content.replace(full_matched, rel_p)
				modified = true

		# 4. Strip UIDs only on [ext_resource ...] lines to prevent cross-project reference conflicts,
		#    while preserving [gd_resource ... uid="uid://..."] header UIDs for stable downstream references.
		if ext in ["tres", "theme", "tscn"]:
			var stripped = _strip_ext_resource_uids(content)
			if stripped != content:
				content = stripped
				modified = true
			if existing_header_uids.has(target_file):
				var restored = _apply_header_uid_to_text(content, existing_header_uids[target_file])
				if restored != content:
					content = restored
					modified = true

		if modified:
			var write_file = FileAccess.open(target_file, FileAccess.WRITE)
			if write_file:
				write_file.store_string(content)
				write_file.close()
				print("Rewrote paths inside packaged file to relative: ", target_file)

func _collect_files_recursive(dir_path: String, valid_exts: Array, result: Array[String]) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	var da = DirAccess.open(dir_path)
	if not da:
		return
	da.list_dir_begin()
	var item = da.get_next()
	while item != "":
		if item != "." and item != "..":
			var sub_path = dir_path.path_join(item)
			if da.current_is_dir():
				_collect_files_recursive(sub_path, valid_exts, result)
			else:
				var ext = item.get_extension().to_lower()
				if valid_exts.has(ext) and not result.has(sub_path):
					result.append(sub_path)
		item = da.get_next()

func _get_relative_path(from_dir: String, to_file: String) -> String:
	var from_clean = from_dir.replace("\\", "/").trim_prefix("res://").trim_prefix("/")
	var to_clean = to_file.replace("\\", "/").trim_prefix("res://").trim_prefix("/")
	
	var from_parts = from_clean.split("/", false)
	var to_parts = to_clean.split("/", false)
	
	var common_idx = 0
	while common_idx < from_parts.size() and common_idx < to_parts.size() and from_parts[common_idx] == to_parts[common_idx]:
		common_idx += 1
		
	if common_idx == 0 and from_parts.size() > 0 and to_parts.size() > 0:
		return to_file
		
	var up_count = from_parts.size() - common_idx
	var rel_parts: Array[String] = []
	for i in range(up_count):
		rel_parts.append("..")
	for i in range(common_idx, to_parts.size()):
		rel_parts.append(to_parts[i])
		
	return "/".join(rel_parts)

func _export_preview_scene(target_dir: String, packaged_theme_path: String) -> void:
	print("Generating standalone preview scene at: ", target_dir)
	var loaded_theme = ResourceLoader.load(packaged_theme_path, "", ResourceLoader.CACHE_MODE_REPLACE)
	if not loaded_theme:
		printerr("Failed to load packaged theme for preview scene generation: ", packaged_theme_path)
		return
		
	# 1. Create root nodes
	var root = PanelContainer.new()
	root.name = "ThemePreview"
	root.theme = loaded_theme
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	var scroll = ScrollContainer.new()
	scroll.name = "PreviewScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	
	var margin = MarginContainer.new()
	margin.name = "PreviewMargin"
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_top", 40)
	margin.add_theme_constant_override("margin_right", 40)
	margin.add_theme_constant_override("margin_bottom", 40)
	scroll.add_child(margin)
	
	var grid = GridContainer.new()
	grid.name = "PreviewGrid"
	grid.columns = 1
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(grid)
	
	# Load metadata to retrieve component design width/height (exactly as in apply_preview)
	var metadata = _owner._preview._load_metadata()
				
	if _owner.theme_parts.is_empty():
		var placeholder = Label.new()
		placeholder.name = "Placeholder"
		placeholder.text = "No theme parts configured yet. Add them in the Parts Builder to preview."
		placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		placeholder.size_flags_vertical = Control.SIZE_EXPAND_FILL
		placeholder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		placeholder.add_theme_font_size_override("font_size", _owner.preview_font_size)
		grid.add_child(placeholder)
	else:
		for ctrl_type in _owner.theme_parts.keys():
			if ctrl_type == "PanelContainer":
				continue
				
			var section_box = VBoxContainer.new()
			section_box.name = ctrl_type + "_Section"
			section_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			section_box.add_theme_constant_override("separation", 10)
			
			var header_box = VBoxContainer.new()
			header_box.name = "HeaderBox"
			header_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			
			var header_lbl = Label.new()
			header_lbl.name = "HeaderLabel"
			var type_display = ctrl_type
			if _owner.theme_variations.has(ctrl_type) and _owner.theme_variations[ctrl_type] != "":
				type_display += " (Variation of " + _owner.theme_variations[ctrl_type] + ")"
			header_lbl.text = type_display
			header_lbl.add_theme_font_size_override("font_size", _owner.preview_font_size + 4)
			header_lbl.add_theme_color_override("font_color", Color(0.26, 0.95, 1.0, 1.0)) # Neon Cyan
			
			var separator = HSeparator.new()
			separator.name = "Separator"
			separator.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			
			header_box.add_child(header_lbl)
			header_box.add_child(separator)
			section_box.add_child(header_box)
			
			var sub_grid = GridContainer.new()
			sub_grid.name = "SubGrid"
			sub_grid.columns = _owner.preview_columns
			sub_grid.add_theme_constant_override("h_separation", 15)
			sub_grid.add_theme_constant_override("v_separation", 15)
			
			if _owner.preview_item_width > 0:
				sub_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			else:
				sub_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				
			section_box.add_child(sub_grid)
			grid.add_child(section_box)
			
			var spacer = Control.new()
			spacer.name = ctrl_type + "_Spacer"
			spacer.custom_minimum_size = Vector2(0, 15)
			grid.add_child(spacer)
			
			var states = _owner._preview.get_configured_states(ctrl_type)
			
			# Find a common design size from any state of this control type to use as fallback
			var common_size = _owner._preview._find_common_design_size(ctrl_type, states, metadata)
					
			for state in states:
				var inst: Control = null
				var display_name = ctrl_type
				
				if _owner.theme_variations.has(ctrl_type) and _owner.theme_variations[ctrl_type] != "":
					var base_type = _owner.theme_variations[ctrl_type]
					inst = _owner._preview.instantiate_class_by_name(base_type)
					if inst:
						inst.theme_type_variation = ctrl_type
						display_name = ctrl_type + " (" + base_type + ")"
				else:
					inst = _owner._preview.instantiate_class_by_name(ctrl_type)
					
				if inst:
					var active_stylebox: StyleBox = null
					if state == "disabled" and "disabled" in inst:
						inst.disabled = true
						display_name += " (Disabled)"
					elif state == "pressed" and "button_pressed" in inst:
						if "toggle_mode" in inst:
							inst.toggle_mode = true
						inst.button_pressed = true
						display_name += " (Pressed)"
					elif state == "hover":
						display_name += " (Hover)"
					elif state == "read_only":
						if "editable" in inst:
							inst.editable = false
						elif "read_only" in inst:
							inst.read_only = true
						display_name += " (Read Only)"
					elif state == "focus":
						display_name += " (Focus)"
						
					var text_key = ctrl_type + "_" + state
					var item_text = display_name
					if _owner.preview_texts.has(text_key):
						item_text = _owner.preview_texts[text_key]
						
					var design_width = 0.0
					var design_height = 0.0
					var record = null
					var val_path = ""
					if _owner.theme_parts.has(ctrl_type) and _owner.theme_parts[ctrl_type].has("styleboxes"):
						var sboxes = _owner.theme_parts[ctrl_type]["styleboxes"]
						for key in sboxes.keys():
							if _owner.get_base_prop_name(key) == state:
								record = sboxes[key]
								break
						
						if record != null:
							val_path = str(_owner.get_part_value(record))
							if val_path != "" and ResourceLoader.exists(val_path):
								var sb = _owner._preview.load_stylebox_uncached(val_path)
								if sb is StyleBox:
									active_stylebox = sb
							
					_owner._preview.setup_preview_node(inst, item_text, loaded_theme)

					if record != null:
						var dims = _owner._preview.resolve_design_dimensions(active_stylebox, record, val_path, metadata)
						design_width = dims.x
						design_height = dims.y
					elif active_stylebox != null:
						if active_stylebox is StyleBoxTexture and active_stylebox.texture:
							var tex_sz = active_stylebox.texture.get_size()
							design_width = tex_sz.x
							design_height = tex_sz.y
					
					if inst is Button and common_size.x >= 20.0 and common_size.y >= 20.0:
						design_width = common_size.x
						design_height = common_size.y
					elif design_width < 20.0 and common_size.x >= 20.0:
						design_width = common_size.x
						design_height = common_size.y
						
					_owner._preview.apply_node_preview_sizing(inst, active_stylebox, design_width, design_height, _owner.preview_item_width)
					
					inst.name = ctrl_type + "_" + state
					sub_grid.add_child(inst)

	_set_owner_recursive(root, root)
	
	var packed_scene = PackedScene.new()
	var pack_err = packed_scene.pack(root)
	if pack_err == OK:
		var target_scene_path = target_dir.path_join("theme_preview.tscn")
		var save_err = ResourceSaver.save(packed_scene, target_scene_path)
		if save_err == OK:
			print("Preview scene generated successfully at: ", target_scene_path)
		else:
			printerr("Failed to save preview scene at: ", target_scene_path, " Error: ", save_err)
	else:
		printerr("Failed to pack preview scene: ", pack_err)
		
	root.queue_free()

func _set_owner_recursive(node: Node, owner_node: Node) -> void:
	for child in node.get_children():
		child.owner = owner_node
		_set_owner_recursive(child, owner_node)

func _align_slider_margins_on_disk() -> void:
	for ctrl_type in _owner.theme_parts.keys():
		var section = _owner.theme_parts[ctrl_type]
		if not section.has("styleboxes"):
			continue
			
		var sboxes = section["styleboxes"]
		# Find the slider (track) stylebox path
		var slider_path = ""
		for sb_name in sboxes.keys():
			if _owner.get_base_prop_name(sb_name) == "slider":
				slider_path = str(_owner.get_part_value(sboxes[sb_name]))
				break
				
		if slider_path == "" or not FileAccess.file_exists(slider_path):
			continue
			
		# Load the slider stylebox to get its expand margins
		var slider_sb = ResourceLoader.load(slider_path, "", ResourceLoader.CACHE_MODE_REPLACE)
		if not slider_sb is StyleBoxTexture and not slider_sb is StyleBoxFlat:
			continue
			
		# Now look for grabber_area and grabber_area_highlight
		for sb_name in sboxes.keys():
			var base_name = _owner.get_base_prop_name(sb_name)
			if base_name == "grabber_area" or base_name == "grabber_area_highlight":
				var fill_path = str(_owner.get_part_value(sboxes[sb_name]))
				if fill_path != "" and FileAccess.file_exists(fill_path):
					var fill_sb = ResourceLoader.load(fill_path, "", ResourceLoader.CACHE_MODE_REPLACE)
					if fill_sb is StyleBoxTexture or fill_sb is StyleBoxFlat:
						var changed = not is_equal_approx(fill_sb.expand_margin_left, slider_sb.expand_margin_left) \
							or not is_equal_approx(fill_sb.expand_margin_right, slider_sb.expand_margin_right) \
							or not is_equal_approx(fill_sb.expand_margin_top, slider_sb.expand_margin_top) \
							or not is_equal_approx(fill_sb.expand_margin_bottom, slider_sb.expand_margin_bottom)
						if changed:
							var fill_uid = _extract_header_uid(fill_path)
							fill_sb.expand_margin_left = slider_sb.expand_margin_left
							fill_sb.expand_margin_right = slider_sb.expand_margin_right
							fill_sb.expand_margin_top = slider_sb.expand_margin_top
							fill_sb.expand_margin_bottom = slider_sb.expand_margin_bottom
							ResourceSaver.save(fill_sb, fill_path)
							if fill_uid != "":
								_apply_header_uid(fill_path, fill_uid)
							print("Aligned HSlider margins on disk for: ", fill_path)

func _align_button_state_margins_on_disk() -> void:
	for ctrl_type in _owner.theme_parts.keys():
		var section = _owner.theme_parts[ctrl_type]
		if not section.has("styleboxes"):
			continue

		var paths: Dictionary = {}
		for sb_name in section["styleboxes"].keys():
			var base_name = _owner.get_base_prop_name(sb_name)
			if base_name in ["normal", "hover", "pressed", "disabled", "focus"]:
				paths[base_name] = str(_owner.get_part_value(section["styleboxes"][sb_name]))

		if not paths.has("normal") or not FileAccess.file_exists(paths["normal"]):
			continue

		var normal_sb = ResourceLoader.load(paths["normal"], "", ResourceLoader.CACHE_MODE_REPLACE)
		if not normal_sb is StyleBox:
			continue

		var visited_paths: Dictionary = { paths["normal"]: true }
		for state in ["hover", "pressed", "disabled", "focus"]:
			if not paths.has(state) or not FileAccess.file_exists(paths[state]):
				continue
			var state_path = paths[state]
			if visited_paths.has(state_path):
				continue
			visited_paths[state_path] = true

			var state_sb = ResourceLoader.load(state_path, "", ResourceLoader.CACHE_MODE_REPLACE)
			if not state_sb is StyleBox:
				continue

			var changed = not is_equal_approx(state_sb.content_margin_left, normal_sb.content_margin_left) \
				or not is_equal_approx(state_sb.content_margin_top, normal_sb.content_margin_top) \
				or not is_equal_approx(state_sb.content_margin_right, normal_sb.content_margin_right) \
				or not is_equal_approx(state_sb.content_margin_bottom, normal_sb.content_margin_bottom)
			if not changed:
				continue

			var state_uid = _extract_header_uid(state_path)
			state_sb.content_margin_left = normal_sb.content_margin_left
			state_sb.content_margin_top = normal_sb.content_margin_top
			state_sb.content_margin_right = normal_sb.content_margin_right
			state_sb.content_margin_bottom = normal_sb.content_margin_bottom
			var save_err = ResourceSaver.save(state_sb, state_path)
			if save_err == OK:
				if state_uid != "":
					_apply_header_uid(state_path, state_uid)
				print("Aligned button state margins on disk for: ", state_path)

func _align_tab_state_margins_on_disk() -> void:
	for ctrl_type in _owner.theme_parts.keys():
		var section = _owner.theme_parts[ctrl_type]
		if not section.has("styleboxes"):
			continue

		var paths: Dictionary = {}
		for sb_name in section["styleboxes"].keys():
			var base_name = _owner.get_base_prop_name(sb_name)
			if base_name in ["tab_unselected", "tab_selected", "tab_hovered", "tab_disabled"]:
				paths[base_name] = str(_owner.get_part_value(section["styleboxes"][sb_name]))

		var base_ref_state = ""
		if paths.has("tab_unselected") and FileAccess.file_exists(paths["tab_unselected"]):
			base_ref_state = "tab_unselected"
		elif paths.has("tab_selected") and FileAccess.file_exists(paths["tab_selected"]):
			base_ref_state = "tab_selected"

		if base_ref_state == "":
			continue

		var ref_sb = ResourceLoader.load(paths[base_ref_state], "", ResourceLoader.CACHE_MODE_REPLACE)
		if not ref_sb is StyleBox:
			continue

		var visited_paths: Dictionary = { paths[base_ref_state]: true }
		for state in ["tab_unselected", "tab_selected", "tab_hovered", "tab_disabled"]:
			if state == base_ref_state or not paths.has(state) or not FileAccess.file_exists(paths[state]):
				continue
			var state_path = paths[state]
			if visited_paths.has(state_path):
				continue
			visited_paths[state_path] = true

			var state_sb = ResourceLoader.load(state_path, "", ResourceLoader.CACHE_MODE_REPLACE)
			if not state_sb is StyleBox:
				continue

			var changed = not is_equal_approx(state_sb.content_margin_left, ref_sb.content_margin_left) \
				or not is_equal_approx(state_sb.content_margin_top, ref_sb.content_margin_top) \
				or not is_equal_approx(state_sb.content_margin_right, ref_sb.content_margin_right) \
				or not is_equal_approx(state_sb.content_margin_bottom, ref_sb.content_margin_bottom)
			if not changed:
				continue

			var state_uid = _extract_header_uid(state_path)
			state_sb.content_margin_left = ref_sb.content_margin_left
			state_sb.content_margin_top = ref_sb.content_margin_top
			state_sb.content_margin_right = ref_sb.content_margin_right
			state_sb.content_margin_bottom = ref_sb.content_margin_bottom
			var save_err = ResourceSaver.save(state_sb, state_path)
			if save_err == OK:
				if state_uid != "":
					_apply_header_uid(state_path, state_uid)
				print("Aligned tab state margins on disk for: ", state_path)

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

func _apply_header_uid_to_text(content: String, header_uid: String) -> String:
	if header_uid == "":
		return content
	var header_regex = RegEx.new()
	header_regex.compile('^(\\[gd_resource[^\\]]*?)\\]')
	var hm = header_regex.search(content)
	if not hm:
		return content
	var header_inner = hm.get_string(1)
	var uid_regex = RegEx.new()
	uid_regex.compile(' uid="uid://[^"]*"')
	var cleaned_inner = uid_regex.sub(header_inner, "", true)
	var new_header = cleaned_inner + ' uid="' + header_uid + '"]'
	return new_header + content.substr(hm.get_end())

func _apply_header_uid(file_path: String, header_uid: String) -> void:
	if header_uid == "" or file_path == "" or not FileAccess.file_exists(file_path):
		return
	var f = FileAccess.open(file_path, FileAccess.READ)
	if not f:
		return
	var content = f.get_as_text()
	f.close()
	var updated = _apply_header_uid_to_text(content, header_uid)
	if updated != content:
		var wf = FileAccess.open(file_path, FileAccess.WRITE)
		if wf:
			wf.store_string(updated)
			wf.close()

func _strip_ext_resource_uids(content: String) -> String:
	var lines = content.split("\n")
	var uid_regex = RegEx.new()
	uid_regex.compile(' uid="uid://[^"]*"')
	for i in range(lines.size()):
		if lines[i].begins_with("[ext_resource "):
			lines[i] = uid_regex.sub(lines[i], "", true)
	return "\n".join(lines)

func on_copy_external_pressed() -> void:
	var dest_dir = _owner.external_export_dir.strip_edges()
	if dest_dir == "":
		_owner._dialog_utils.show_warning_dialog("Please select an External Project Folder in Export Settings first.")
		if _owner.has_method("set_status"):
			_owner.set_status("No external project folder configured.", false)
		return

	if _owner.has_method("set_status"):
		await _owner.set_status("Copying theme files to external project...", true)

	# Ensure the compiled theme exists before copying
	var out_path = _owner.output_file.strip_edges()
	if out_path != "" and not FileAccess.file_exists(out_path):
		await on_compile_pressed()
		if _owner.auto_copy_external:
			return

	copy_theme_to_external_dir(dest_dir, true)

func copy_theme_to_external_dir(target_external_dir: String = "", update_status: bool = true) -> Dictionary:
	var dest_dir = target_external_dir.strip_edges()
	if dest_dir == "":
		dest_dir = _owner.external_export_dir.strip_edges()
	if dest_dir == "":
		return {"ok": false, "copied": 0, "error": "External export folder is empty."}

	var out_path = _owner.output_file.strip_edges()
	if out_path == "":
		var msg = "No output theme file configured."
		if update_status and _owner.has_method("set_status"):
			_owner.set_status(msg, false)
		return {"ok": false, "copied": 0, "error": msg}

	var src_dir_res = out_path.get_base_dir()
	var src_abs = ProjectSettings.globalize_path(src_dir_res).replace("\\", "/").rstrip("/")
	var dst_abs = ProjectSettings.globalize_path(dest_dir) if (dest_dir.begins_with("res://") or dest_dir.begins_with("user://")) else dest_dir
	dst_abs = dst_abs.replace("\\", "/").rstrip("/")

	if not DirAccess.dir_exists_absolute(src_abs):
		var msg = "Source theme folder does not exist: " + src_abs
		printerr(msg)
		if update_status and _owner.has_method("set_status"):
			_owner.set_status(msg, false)
		return {"ok": false, "copied": 0, "error": msg}

	if src_abs.to_lower() == dst_abs.to_lower():
		var msg = "External folder matches the source theme folder; skipping copy."
		if update_status and _owner.has_method("set_status"):
			_owner.set_status(msg, false)
		return {"ok": true, "copied": 0, "error": ""}

	if not DirAccess.dir_exists_absolute(dst_abs):
		var mk_err = DirAccess.make_dir_recursive_absolute(dst_abs)
		if mk_err != OK:
			var msg = "Failed to create external folder: " + dst_abs
			printerr(msg)
			if update_status and _owner.has_method("set_status"):
				_owner.set_status(msg, false)
			return {"ok": false, "copied": 0, "error": msg}

	var stats = {"ok": true, "copied": 0, "errors": []}
	_copy_dir_to_external_recursive(src_abs, dst_abs, stats)

	var err_list: Array = stats["errors"]
	if not err_list.is_empty():
		stats["ok"] = false
		stats["error"] = "; ".join(err_list)
		for e in err_list:
			printerr(e)
		if update_status and _owner.has_method("set_status"):
			_owner.set_status("External copy finished with %d error(s) (%d copied)." % [err_list.size(), int(stats["copied"])], false)
	else:
		print("Copied %d theme files to external project: %s" % [int(stats["copied"]), dst_abs])
		if update_status and _owner.has_method("set_status"):
			_owner.set_status("Copied %d theme files to external project!" % int(stats["copied"]), false)

	return stats

func _copy_dir_to_external_recursive(src_abs: String, dst_abs: String, stats: Dictionary) -> void:
	var da = DirAccess.open(src_abs)
	if not da:
		stats["errors"].append("Could not open source folder: " + src_abs)
		return

	if not DirAccess.dir_exists_absolute(dst_abs):
		var mk_err = DirAccess.make_dir_recursive_absolute(dst_abs)
		if mk_err != OK:
			stats["errors"].append("Failed to create folder: " + dst_abs)
			return

	da.list_dir_begin()
	var item = da.get_next()
	while item != "":
		if item != "." and item != ".." and item != ".godot" and item != ".git":
			var src_item = src_abs.path_join(item)
			var dst_item = dst_abs.path_join(item)
			if da.current_is_dir():
				_copy_dir_to_external_recursive(src_item, dst_item, stats)
			else:
				# Skip Godot .import metadata files so the external project manages its own imports cleanly
				if not item.ends_with(".import") and not item.ends_with(".tmp"):
					var ext = item.get_extension().to_lower()
					var dst_uid = ""
					if ext in ["tres", "theme"] and FileAccess.file_exists(dst_item):
						dst_uid = _extract_header_uid(dst_item)
					var copy_err = DirAccess.copy_absolute(src_item, dst_item)
					if copy_err == OK:
						if dst_uid != "":
							_apply_header_uid(dst_item, dst_uid)
						stats["copied"] = int(stats["copied"]) + 1
					else:
						stats["errors"].append("Failed to copy %s -> %s (Error %d)" % [src_item, dst_item, copy_err])
		item = da.get_next()
	da.list_dir_end()
