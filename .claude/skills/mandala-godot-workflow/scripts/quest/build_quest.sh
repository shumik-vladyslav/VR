#!/bin/bash
# Сборка для очков Meta Quest: облегчённая копия проекта (только нужные файлы, текстуры до 2048) → APK.
#   bash build_quest.sh copy     — обновить копию и импортировать (долго: сжатие текстур)
#   bash build_quest.sh export   — собрать build/quest/Mandala.apk
# Основной проект не меняется. Нужны: C:/Users/shumi/tools/{jdk-17,android-sdk,openxr_vendors} и шаблоны экспорта Godot для Android.
set -e
K="$(cygpath -m "$(cd "$(dirname "$0")" && pwd)")"
ROOT="$(cygpath -m "$(cd "$K/../../../../.." && pwd)")"
SRC="$ROOT/mandala_"; DST="$ROOT/build/quest_src"; OUT="$ROOT/build/quest"; TOOLS="C:/Users/shumi/tools"
G="$LOCALAPPDATA/Microsoft/WinGet/Packages/GodotEngine.GodotEngine.Mono_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.3-stable_mono_win64/Godot_v4.3-stable_mono_win64_console.exe"
mkdir -p "$DST" "$OUT"; touch "$ROOT/build/.gdignore"
if [ "$1" = copy ]; then
	DEPS_OUT="$OUT/files.txt" "$G" --headless --path "$SRC" -s "$K/quest_files.gd" > "$OUT/files.log" 2>&1
	cd "$SRC"
	{ cut -f2 "$OUT/files.txt" | sed 's#^res://##'; find . -name "*.cs" -not -path "./.*" -not -path "./obj/*" -not -path "./bin/*" -printf "%P\n"; echo mandala.csproj; ls *.sln 2>/dev/null; } | tr -d '\r' | sort -u > "$OUT/list.txt"
	while IFS= read -r f; do for x in "$f" "$f.import"; do
		if [ -f "$x" ] && { [ ! -f "$DST/$x" ] || [ "$x" -nt "$DST/$x" ]; }; then
			mkdir -p "$DST/$(dirname "$x")"; cp "$x" "$DST/$x"
			case "$x" in
				textures/temple/*.import|textures/*.hdr.import|textures/space/*.import) sed -i 's#^process/size_limit=0#process/size_limit=4096#' "$DST/$x";;
				*.png.import|*.tga.import|*.jpg.import) grep -q '^compress/mode=2' "$x" && sed -i 's#^process/size_limit=0#process/size_limit=2048#' "$DST/$x" || true;;
			esac
		fi; done; done < "$OUT/list.txt"
	mkdir -p "$DST/addons"; cp -r "$TOOLS/openxr_vendors/addons/." "$DST/addons/"
	cp "$K/export_presets.cfg" "$DST/"
	sed -e 's#^textures/vram_compression/import_etc2_astc=true#textures/vram_compression/import_etc2_astc=true\ntextures/vram_compression/import_s3tc_bptc=false#' \
		-e 's#^config/name="mandala"#config/name="Мандала"#' "$SRC/project.godot" > "$DST/project.godot"
	"$G" --headless --path "$DST" --import > "$OUT/import.log" 2>&1
elif [ "$1" = export ]; then
	export JAVA_HOME="$TOOLS/jdk-17" ANDROID_HOME="$TOOLS/android-sdk"
	export GRADLE_OPTS="-Dorg.gradle.daemon=false" # иначе фоновый Gradle не даёт скрипту закончиться
	KS="$TOOLS/quest_keystore/debug.keystore"
	export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$KS" GODOT_ANDROID_KEYSTORE_RELEASE_USER=androiddebugkey GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=android
	export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$KS" GODOT_ANDROID_KEYSTORE_DEBUG_USER=androiddebugkey GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD=android
	B=; [ -d "$DST/android/build" ] || B=--install-android-build-template
	"$G" --headless --path "$DST" $B --export-release "Quest" "$OUT/Mandala.apk" > "$OUT/export.log" 2>&1
	ls -la "$OUT/Mandala.apk"
fi
