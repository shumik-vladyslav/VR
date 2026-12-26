extends SceneTree
# Для сборки под Quest (build_quest.sh): все файлы, до которых можно дойти от главных сцен: зависимости ресурсов и пути "res://…" в скриптах
var seen := {}
var why := {}
func _init() -> void:
	var q: Array[String] = ["res://Initial.tscn","res://src/app/App.tscn","res://teurgia1.tscn","res://mandala24_3d.tscn","res://altar.tscn","res://src/SettingsManager.cs","res://src/AudioPlayer.tscn","res://src/sky/space_sky.gd","res://src/graphics/graphics_quality.gd","res://src/vr/vr.gd","res://images/om_big.png"]
	var re := RegEx.create_from_string("res://[^\"'\\n\\)\\]%]+")
	while not q.is_empty():
		var p: String = q.pop_back()
		if seen.has(p): continue
		seen[p] = true
		if DirAccess.dir_exists_absolute(p):
			# скрипт собирает имена файлов на ходу — берём папку целиком
			for n in DirAccess.get_files_at(p):
				if n.get_extension() not in ["import", "uid", "blend", "md", "zip", "txt"]:
					q.append(p.path_join(n))
			for n in DirAccess.get_directories_at(p):
				if not FileAccess.file_exists(p.path_join(n).path_join(".gdignore")):
					q.append(p.path_join(n))
			continue
		if not FileAccess.file_exists(p):
			print("MISSING ", p, "   <- ", why.get(p,"")); continue
		var out: Array[String] = []
		for d in ResourceLoader.get_dependencies(p):
			var parts := d.split("::")
			out.append(parts[-1] if parts[-1].begins_with("res://") else parts[0])
		if p.get_extension() in ["gd","cs","gdshader","tscn","tres"]:
			for m in re.search_all(FileAccess.get_file_as_string(p)): out.append(m.get_string())
		for d in out:
			if d in ["res://main.tscn","res://mandala5.tscn"]: continue
			if not why.has(d): why[d] = p
			q.append(d)
	var tot := {}
	var f := FileAccess.open(OS.get_environment("DEPS_OUT"), FileAccess.WRITE)
	for p in seen:
		if not FileAccess.file_exists(p): continue
		var s := 0; var ratio := ""
		if FileAccess.file_exists(p + ".import"):
			var c := ConfigFile.new(); c.load(p + ".import")
			var dest = c.get_value("deps","dest_files",[])
			for k in dest:
				if k.contains(".s3tc.") or k.contains(".bptc."): continue
				var g := FileAccess.open(k, FileAccess.READ)
				if g: s += g.get_length()
		else:
			s = FileAccess.open(p, FileAccess.READ).get_length()
		f.store_line("%d\t%s" % [s, p])
		var e: String = p.get_extension()
		tot[e] = tot.get(e,0)+s
	print(tot)
	quit()
