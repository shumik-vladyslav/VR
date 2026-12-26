---
name: mandala-godot-workflow
description: Как работать с проектом «мандала» (Godot 4.3 C#, папка mandala_) и его 3D-моделями через Godot и Blender из командной строки — правка сцен .tscn, свет, материалы и шейдеры, импорт текстур, проверка результата рендером в PNG, габариты моделей, осмотр и доработка моделей и текстур в Blender (например, более реалистичная кожа). Используй этот навык всегда, когда задача касается сцен, моделей, текстур, света или внешнего вида в mandala_/ (Датта, мандала, teurgia, божества, лотос, пол, VR-версия под Quest), даже если пользователь не называет Godot или Blender прямо — например «сделай пол красивее», «лицо мультяшное», «поправь свет», «добавь кнопку в меню», «проверь, как выглядит сцена».
---

# Проект «мандала»: Godot + Blender из командной строки

Пользователь пишет по-русски, отвечай по-русски. Цель проекта — VR-версия для Meta Quest на Godot.

## Пути

| Что | Где |
|---|---|
| Проект Godot | `C:\Users\shumi\Documents\VR\mandala_` |
| Godot 4.3 .NET (консоль) | `%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine.Mono_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.3-stable_mono_win64\Godot_v4.3-stable_mono_win64_console.exe` |
| Blender 5.2 | `C:\Program Files\Blender Foundation\Blender 5.2\blender.exe` |
| Скрипты навыка | `scripts/` рядом с этим файлом |

Ниже `$G` — путь к консольному Godot, `$B` — к Blender, `$S` — к папке `scripts/`.

## Главные правила (почему — в скобках)

1. **Перед правкой любого `.tscn` убедись, что Godot закрыт** (`tasklist /FI "IMAGENAME eq Godot_v4.3-stable_mono_win64.exe"`). Если запущен — попроси пользователя закрыть Godot целиком, не только таб. (Открытый редактор при сохранении или F5 молча перезаписывает файл своей версией — так терялись правки трижды.) Новые файлы — шейдеры, материалы `.tres`, текстуры — создавать при открытом редакторе можно. После правок скажи, что Godot можно открывать.
2. **Эксперименты — в копии `teurgia1`**: сцена `teurgia1.tscn`, ассеты `models/gods/teurgia1/`. Оригинал (`main.tscn`, `models/gods/datta/`) не трогай. (Пользователь хочет сравнивать с оригиналом и откатываться.)
3. **Проверяй результат глазами**: после изменения внешнего вида сними кадр (`render_shot.gd`) и посмотри PNG через Read. Сравнивай «до/после» с тем же ракурсом и отправляй пользователю кадры через SendUserFile. Если стало хуже — скажи прямо и откати.
4. Сначала делай немного и проверяй: сильные эффекты (SSS, ореол, свет 14+) уже давали «молочное» лицо и пересвет.

## Формат файлов Godot 4.3

- `Transform3D(...)` в `.tscn` — базис **построчно**: `x.x, y.x, z.x, x.y, y.y, z.y, x.z, y.z, z.z, ox, oy, oz`. Для «стоит в точке A и смотрит на B» не считай вручную — используй `look_at_xf.gd`.
- При добавлении узла/ресурса увеличь `load_steps` в шапке `[gd_scene ...]`, если добавил `ext_resource`/`sub_resource`.
- `ext_resource` можно писать без `uid=` — Godot найдёт по пути и сам назначит uid.
- **Копируя ассеты**, убирай `uid="uid://..."` из шапок и ссылок в копиях, а в `.import` — строки `uid=`, `path...=`, `dest_files=`; иначе дубли UID и копия путается с оригиналом. Пути `res://...` в копиях замени на новые.
- После копирования/новых текстур: `"$G" --headless --path mandala_ --import`. Модель `.glb` с текстурами рядом может импортироваться раньше них — тогда удали её `.md5` в `.godot/imported/` и импортируй ещё раз.
- **Новые PNG для 3D** Godot по умолчанию импортирует как 2D (без сжатия и mipmap). Перед первым импортом создай рядом `.import` с `compress/mode=2`, `mipmaps/generate=true` и `compress/normal_map=1` для normal map (`=2` для цвета). Готовый образец — `models/gods/teurgia1/main/textures/Datta_low_Material_3_Normal_skin.png.import` (скопируй, поменяй `source_file`, убери `uid`/`path`/`dest_files`).
- Проект на рендерере **Forward+** (SSR/SSAO/SSIL работают на ПК); на Quest будет Mobile, где их нет.

## Устройство сцен

- `Initial.tscn` → `src/app/App.tscn` (сплэш + меню) → `main.tscn` (Датта), `mandala5.tscn` (Датта + 5 божеств), `teurgia1.tscn` (копия Датты для экспериментов).
- Меню `src/menu/menu_layer.tscn` + `Menu.cs`: кнопки сцен показываются по свойствам `IsStart…Shown`, которые выставляет каждая сцена у своего экземпляра `Menu`. После правки `Menu.cs` — `dotnet build` в `mandala_`.
- `mandala24_3d.tscn` — мандала 24 божеств в 3D, кнопка меню «Мандала 24 божеств» (`src/mandala24_3d/mandala24_3d.gd`: таблица `DEITIES` — id, подпись, место, высота, круг; модели — `deity_kit.gd`, где модели нет — картинка; отдельная сцена с одними картинками удалена; пол-янтра `yantra_floor.gdshader`). Картинки `images/mandala24/parts/<id>.png`, список — `images/mandala24/СПИСОК_БОЖЕСТВ.md`. По сцене ходят от первого лица, как в «Теургии 1» (WASD, мышь, E/Q, 1/2/3 — у ворот / перед Даттой / сверху); пол-янтра увеличена `FLOOR_SCALE`. Кадр: `M24_SHOWN=1 M24_VIEW=1|2|3` (или `M24_POSE="x,y,z,поворот°,наклон°"`) + `--write-movie` (render_shot.gd не подходит — фигуры строит корневой скрипт). Сгенерированные картинки (фигура в золотом ореоле на фиолетовом фоне с искрами) лежат в `images/mandala24/_source/gen/<id>.webp|png` и вырезаются `cut_generated.py` (`-- <gen> <вывод> --preview <папка> [id…]`; лист `sheet_circles.png` показывает найденный круг ореола) → копировать в `parts/`.
- В Датте свет: 3 прожектора на `MainCamera` (едут с камерой), в `teurgia1` ещё `Environment/KeyLight` и `RimLight` (неподвижные). Камера крутится вокруг `Gods/Datta/CameraOrigin` (`Scene.cs`).
- Модель Датты (`datta.glb`): голова с тремя лицами `Golova_low` + глаза `Glasa_low` → `Material_3`; тело/руки `Body_low`, стопы `Stupni_low`, одежда, волосы → `Material_1`; атрибуты → `Material_2`. Текстуры HDRP 4096²: MaskMap R=metallic, G=AO, A=**smoothness** (не roughness). Мир Godot: Y вверх, лицо смотрит в +Z; в Blender после импорта glTF: Z вверх, лицо в −Y.

## Скрипты

### Снимок сцены — `render_shot.gd`
Открывает окно на пару секунд (нужен настоящий рендер, `--headless` не подойдёт).
```powershell
$env:SCENE="res://teurgia1.tscn"; $env:OUT="<scratchpad>\shot.png"; $env:CAM="0,3.05,1.0"; $env:LOOK="0,3.0,0"
& $G --path C:\Users\shumi\Documents\VR\mandala_ --windowed -s "$S\render_shot.gd"
```
Ракурсы Датты: лицо крупно `CAM=0,3.02,0.55`; лицо и плечи `0,3.05,1.0`; по пояс `CAM=0,2.6,1.6 LOOK=0,2.4,0`; вид сверху `CAM=0,20,0.01 LOOK=0,0,0 ORTHO=12` (потом сними `$env:ORTHO`, иначе следующие кадры тоже будут орто). Корневой скрипт сцены и `Menu` отключаются, свет и камера с прожекторами — игровые.

Кадр «как в игре» (с меню и игровой камерой): `& $G --path ... "res://teurgia1.tscn" --windowed --resolution 1280x720 --write-movie <папка>\frame.png --fixed-fps 10 --quit-after 40` — папка должна существовать; смотри последний `frameNNNNNNNN.png`.

### Габариты моделей — `bounds.gd`
`& $G --headless --path ... -s "$S\bounds.gd" -- res://models/gods/teurgia1/others/lotos.tscn` → `BOUNDS ... min max center size`. Нужно, чтобы ставить объекты (пол, свет) точно, а не на глаз. Пример: лотос — низ y≈−0.17, центр (0.05, −0.36) по xz, радиус ≈2.4.

### Трансформ «смотреть на точку» — `look_at_xf.gd`
`& $G --headless -s "$S\look_at_xf.gd" -- "-2.2,4.8,2.4" "0,3.0,0"` → готовая строка `transform = Transform3D(...)` для `.tscn`.

### Осмотр модели в Blender — `blender_inspect.py`
`& $B --background --factory-startup --python "$S\blender_inspect.py" -- <модель.glb>` → объекты, вершины, материалы, размеры.

### Реалистичная кожа — `skin_texture.py`
Добавляет в «нарисованную» ровную кожу неравномерность тона, румянец носа/щёк/губ, тень глазниц и поры в normal map. Маска кожи — по цвету и по выбранным объектам, поэтому одежда и волосы не меняются. Зоны лица находятся сами по объекту глаз.
```powershell
# лицо (голова + глаза)
& $B --background --factory-startup --python "$S\skin_texture.py" -- --glb <...>\teurgia1\main\datta.glb `
  --texdir <...>\teurgia1\main\textures --prefix Datta_low_Material_3 --objects Golova_low --eyes Glasa_low `
  --out <scratchpad>\out --preview <scratchpad>\prev
# тело: поры слабее, бежевая/оранжевая одежда исключена
... --prefix Datta_low_Material_1 --objects Body_low,Stupni_low --pores 0.25 --sat-max 0.4 --preview-center 0,-0.3,2.4
```
Около минуты на 4096². Кроп превью берётся у первого найденного лица (может оказаться боковое — это нормально) или у `--preview-center`. Перед подключением посмотри `prev/crop_masks.png` (красный — щёки и губы, зелёный — нос, синий — глазницы; должны лечь на лицо) и `crop_before/after.png`. Затем скопируй PNG в папку текстур копии, создай `.import` (см. выше), импортируй, поменяй два пути в нужном `Material_N.tres` и сравни рендеры. Откат — вернуть пути на `.tga`.

Чего этот подход не умеет: менять форму лица (глаза, скулы, нос). Это работа 3D-художника в Blender/ZBrush — так и скажи пользователю.

## Практика «Тантрическая теургия 1» (src/practice/)

- `practice.gd` — узел `Practice` в `teurgia1.tscn`: список этапов `STAGES`, звук, время, камера/ходьба, клавиши (WASD, мышь, Q/E, ←/→, ↑/↓, 1…9, Пробел, Esc).
- `practice_menu.gd` — меню по Esc (пауза, перемотка, этапы, подсказки, настройки, выход); общий `Menu` из `menu_layer.tscn` в практике не открывается. `PRACTICE_MENU=1` — открыть меню сразу, для кадра.
- Этап — `stageN_*.gd` с `TITLE`, `AUDIO`, `DURATION`, `CUES` и `apply(t, fx)`: все эффекты считаются из времени записи `t`, без накопленного состояния (поэтому работает перемотка). Новый этап — новый файл + строка в `STAGES`.
- `practice_fx.gd` — эффекты (знак Ом у груди, сияние, свет в глазах, текст, древо); `refuge_tree.gd` — древо Прибежища из `images/refuge_tree/parts`.
- Проверка кадром: `$env:PRACTICE_STAGE=2; $env:PRACTICE_T=50; & $G --path ... res://teurgia1.tscn --windowed --resolution 1280x720 --write-movie <папка>\f.png --fixed-fps 10 --quit-after 25` (мышь в таком запуске отключена; `PRACTICE_POSE="x,y,z,yaw°,pitch°"` — другая точка). Время идёт по записи, а сцена грузится ~1.5 с, поэтому последний кадр (`f00000024`) — это примерно `PRACTICE_T + 4` с; точное время покажет `PRACTICE_DEBUG=1` (печатает `t` каждый кадр). Папку для кадров указывай абсолютным путём, иначе кадры окажутся внутри проекта.

### Облегчение моделей — `glb_slim.py`
`& $B --background --factory-startup --python "$S\glb_slim.py" -- in.glb out.glb --decimate "lepestok.001=0.2,…" --max-image 2048` — упрощает названные меши (имена из JSON файла) и уменьшает текстуры, остальное в файле не меняется байт в байт: обычный экспорт из Blender пересобрал бы и тело, а `body_strip.gd` зависит от его вершин. Исходник бери из `models/gods/datta/…` (там те же файлы): `.glb` в git лежат в LFS, `git show` отдаёт только указатель. Детали с плоскими гранями и фаской портятся при сильном упрощении: трезубец при 0.25 пошёл бликами, при 0.5 — нормально. После встроенных картинок в новых `*.png.import` поставь `compress/mode=2`, иначе текстуры без сжатия.

### Значок на собранный exe — `set_exe_icon.ps1`
Godot без `rcedit` значок не меняет, поэтому после КАЖДОГО экспорта «Теургии 1»: `powershell -ExecutionPolicy Bypass -File "$Sset_exe_icon.ps1" buildTeurgia1Teurgia1.exe mandala_imagesom_icon.ico`. Значок окна ставит `practice.gd` (`_set_window_icon`).

### Очистка записи — `denoise_audio.py`
`& $B --background --factory-startup --python "$S\denoise_audio.py" -- in.mp3 mandala_\audio\teurgia1\name.ogg` — шум ≈ −11 дБ, паузы находит сам. Таймкоды мантр находи по огибающей громкости: пропетые места громче (≈ −35 дБ) пояснений (≈ −47 дБ).

### Что говорится в записи — Whisper (распознавание речи, локально)
Перед тем как ставить эффекты этапа, распознай запись — смысл этапа и моменты берутся из неё, а не из догадок по паузам.
1. WAV 16 кГц моно через Blender `aud`: `aud.Sound(in).resample(16000, True).rechannel(1).write(out.wav, 16000, aud.CHANNELS_MONO, aud.FORMAT_S16, aud.CONTAINER_WAV, aud.CODEC_PCM)`.
2. `C:\Users\shumi\tools\whisper\bin\Release\whisper-cli.exe -m C:\Users\shumi\tools\whisper\ggml-small.bin -l ru -t 8 -f out.wav` — печатает фразы с таймкодами `[мм:сс.ммм --> мм:сс.ммм]`. Имена и санскрит путает («Дататрия», «Годы Словений» = «волны благословений») — смысл и время верные.

### Картинки божеств без ореола — `cut_halo.py`
Для нейросетей «картинка → 3D» (TRELLIS.2 на huggingface.co/spaces/microsoft/TRELLIS.2): с ореолом они лепят фигуру барельефом на диске. Скрипт отделяет фигуру по карте глубины (Depth Anything V2, onnxruntime из `C:\Users\shumi\tools\blender_py`):
`& $B --background --factory-startup --python "$S\cut_halo.py" -- mandala_\images\mandala24\parts <вывод> --preview <scratchpad> [id…]` → `<id>.png` с прозрачным фоном и `sheet.png` (все на тёмном фоне). Готовые лежат в `images/mandala24/_source/no_halo/` (папка с `.gdignore`). Датту не обрабатывать — у неё другая картинка, и 3D-модель уже есть.

### Вырезание фигур из картинки — `cut_figures.py`
Разметка `layout.json` (круг-медальон или рамка/эллипс с вырезанием фиолетового фона, `"base": false` — без подставки), затем `& $B ... --python "$S\cut_figures.py" -- <папка> --preview <scratchpad>` → `parts/*.png` + `parts.json`. Для новых PNG создай `.import` как для 3D (см. выше).

## Что уже пробовали и не сработало
- Шейдер кожи с SSS (даже 0.12) размывает глаза и губы; инверсия roughness на голове делает волосы синими от отражения неба. Материалы Датты оставлены стандартными, реализм — через свет и текстуры.


### Золотые фигуры в 3D-мандале (как статуя)
Не копировать модель: золото — материал `src/mandala24_3d/gold_statue.gdshader`, его собирает `deity_kit.gd` (`set_gold`, `gold_material`) из обычного материала модели (те же текстуры: яркость цвета, normal, AO). Включается в меню сцены по Esc (`mandala24_menu.gd`; при запуске всегда цвет, выбор не запоминается). Кадр с золотом: `M24_GOLD="vishnu,brahma"`, меню открыто: `M24_MENU=1`. Цвет подобран под фиолетовое небо: металл отражает небо и пол, поэтому есть слабое свечение `glow`, а сильное затемнение по AO делает фигуру слишком тёмной.

### ВР-алтарь (`altar.tscn`, `src/altar/altar.gd`, кнопка меню «ВР алтарь» — `IsStartAltarShown`)
Фото алтаря `images/altar/source.jpg` (красный фон, ряды золотых рамок, три створки) режет `cut_altar.py`:
`& $B --background --factory-startup --python "$S\cut_altar.py" -- mandala_\images\altar --preview <scratchpad>` → `parts/<left|center|right>_<ряд>_<столбец>.png`, `parts.json`, `wall.png` (фон с орнаментом без рамок); рамки находит сам, `altar_frames.png` в превью показывает найденные. Сцена строит триптих (боковые створки повёрнуты на `WING_ANGLE`), каждая рамка — золотой короб с картинкой спереди, стол с лампами. Новое фото в большем разрешении — положи как `source.jpg` и перезапусти скрипт (масштаб `MPP` в altar.gd подобран под рамку 128 px: при другом размере фото поменяй его). Кадр: `ALTAR_SHOWN=1 ALTAR_VIEW=1|2|3` (или `ALTAR_POSE="x,y,z,поворот°,наклон°"`) + `--write-movie`.
Подношения в алтаре — тот же `src/practice/offering.gd`, что в «Теургии»: у него есть настройки масштаба (`world_scale`, `reach`, `orbit_*`, `fly_targets`, `tray_positions` …), по умолчанию — значения «Теургии», `altar.gd` (`_setup_offering`) ставит человеческий масштаб. Проверка кадром: `ALTAR_OFFER="кадр взять,кадр поднести"`.

Меню алтаря по Esc — свой `src/altar/altar_menu.gd` (общий `menu_layer.tscn` из сцены убран): плеер практики, плейлисты по дням недели (Пн–Сб, сегодняшний выбран сразу) и «Все записи», список записей, громкость, фон, выход. Записи — `audio/bhajans/*.mp3` (из архива «Бхаджаны.rar», имена латиницей); номера, названия, группы «Бхаджаны …» и порядок дней — в `src/altar/bhajans.gd` (`TRACKS`, `GROUPS`, `PLAYLISTS`; «@группа» в плейлисте разворачивается во все её записи, пустая группа показана, но пропускается). Новый бхаджан: mp3 в `audio/bhajans`, строка в `TRACKS` и id в нужной группе, потом `--import`. Архивы RAR4 с кириллицей встроенный `tar` не читает («unreadable filename») — распаковывать через Проводник: `(New-Object -ComObject Shell.Application).NameSpace(<папка>).CopyHere(NameSpace(<rar>).Items(), 1556)`.

### Фон космоса на выбор (автозагрузка `SpaceSky`, `src/sky/space_sky.gd`)
Сцены с туманностью `Nebula 4 4k.hdr` / `teurgia1_sky.hdr` (меню App, Датта, «Теургия 1», ВР-алтарь) модуль находит сам и подменяет материал неба на выбранный фон; яркость = energy_multiplier туманности сцены × `gain` фона. Выбор — в главном меню (`Menu.cs`, «Фон космоса») и в настройках меню практики (`practice_menu.gd`), хранится в `user://space_sky.cfg`; `SPACE_SKY=<0..4>` — фон на один запуск. Фоны 1–4 — панорамы `textures/space/*.png`, их запекает `src/sky/bake_space_skies.gd` из шейдера `space_bake.gdshader` (пресеты — в начале скрипта): `& $G --path mandala_ --windowed -s res://src/sky/bake_space_skies.gd [-- id …] [параметр=число]`, потом `--import`. Ещё два дневных фона — «Голубое небо» над морем облаков и «Небо и горы»: `sky` запекается тем же шейдером (`mode` 1), а `mountains.png` — рендер настоящего 3D-рельефа в Blender Cycles скриптом `scripts/sky_mountains.py` (кольцо гор вокруг долины, физическое небо, дымка по расстоянию; `blender --background --factory-startup --python sky_mountains.py -- <out.png> [--res 4096] [--samples 32] [--sun-elev 26] [--sun-az 95] [--seed 7] [--exposure -3]`, 4K ≈ несколько минут на CPU; в `bake_space_skies.gd` его нет, чтобы не затереть); у них `fixed: true` — яркость не от туманности сцены, а `gain / background_energy_multiplier`. Сцена со своим небом (мандала 24, mandala5) не меняется.

### Храм — фон «Индуистский храм» (`src/sky/temple/`, пресет в `space_sky.gd`)
Не панорама, а настоящий зал вокруг сцены: белый мрамор с золотом. `temple.gd` ставит четыре повёрнутые копии четверти зала. Модель и огни — `models/temple/temple.glb`, `flames.json`; свет запечён в `textures/temple/temple_<arch|dome|wall|floor|flora>.png` (лампы сцены на храм не действуют). Пол и золото отражают зал по `temple_pano.png` (`temple.gdshader`, сила — `POLISH`, `SHINE` в temple.gd). Место, размер, поворот и яркость в каждой сцене — `TEMPLE_PLACES` в `space_sky.gd`. Проверка: `SPACE_SKY=7`.
Пересборка (всё в `scripts/`, Godot для неё закрывать не нужно; `<пап>` — своя папка в scratchpad; `TEMPLE=1` собирает второй вариант, песчаник с золотом: пользователь его не выбрал, в игре его нет):
1. Правки: `temple_build.py` — формы, материалы, лампы (`M2` — отличия мраморного); `temple_relief.py` — узоры резьбы (карты высот); `temple_out.py` — запекание. Фото камня (CC0, источники рядом) — `textures/temple/_stone/`.
2. Быстрый взгляд: `$B -b --factory-startup --python temple_build.py -- <пап> preview 8 a,e` (a вход, b купол, c угол, d портал, e стена, f колонна) — ≈ 15 с на кадр.
3. Черновик: `… -- <пап> bake 1024 8 arch,dome,wall,floor,flora detail,light 4` — ≈ 1 мин, только проверить цепочку: камень на нём рябит из-за мелких текстур.
4. Чистовое: `… bake 4096 40 …` (колонны и стены выходят 8192; свет ≈ 17 мин, камень ≈ 20 мин, можно двумя запусками: `light` и `detail`), затем `temple_denoise.py -- <пап>` (≈ 1 мин; без него на светлом мраморе пятна от зерна) и `… -- <пап> pano 24 2.3` — в фоне; потом `<python Blender> -X utf8 temple_mix.py <пап> <пап>/tex 2.3 <часть>` по одной части (8K берёт несколько ГБ памяти).
5. `tex/*.png` и панораму — в `textures/temple/`, `temple.glb` и `flames.json` — в `models/temple/`, потом `--import`. Геометрия меняется → развёртка меняется: glb и текстуры только из одного запекания.
Грабли: мелкие предметы (цветы гирлянд) съедают развёртку — им своя часть и своя развёртка (`man`); видимость граней проверяется лучами, поэтому за стенами и потолком стоит подложка (`_add_backing`); фото камня кладётся проекцией box по координатам объекта, а не мира, иначе на повёрнутых четвертях прожилки тянутся.

Храм, полный прогон (≈ 35 минут): `temple_build.py … bake 4096 28 arch,dome,wall,floor,flora light 4` и то же с `detail` — в разные папки (одновременно только если свободно больше 10 ГБ памяти), затем `*_light*.npy` в одну папку → `temple_denoise.py` (≈ 2 мин) → `temple_mix.py <запечённое> <tex> 3.0 <часть>` → `temple_build.py … pano 24 3.0`. `temple_mix.py` пишет ещё и `temple_{arch,wall,dome}_n.png` — рельеф для отражений. Золото, блеск мрамора и отражения в полу — константы `SHINE`, `SHEEN`, `POLISH` в `temple.gd` и формулы в `temple.gdshader`; огонь — `temple_flame.gdshader`: их можно менять без запекания. Карты рельефа храни только в `f4`: на половинной точности склоны идут ступеньками, и золото рябит.

### VR (очки Meta Quest) — `src/vr/vr.gd`, автозагрузка `VRMode`
Включается, только если OpenXR запустился (в `project.godot` — `xr/openxr/enabled.android`, на ПК выключен); без очков ничего не меняет. Сцены по-прежнему двигают свою обычную камеру (`_pos`, `_yaw`), а `vr.gd` ставит к ней XROrigin3D — голова двигается относительно неё. В сценах: `VR.active`, `VR.walk()`, `VR.take_turn()`, `VR.lift()`, `VR.running()`; подсказки с клавишами — через `VR.text()`. Масштаб мира — `SCENE_SCALE` («Теургия 1» 1.8). Новая сцена с ходьбой должна в `_move` вызвать эти функции, а в `_looking()` вернуть true при `VR.active`.
- Все `CanvasLayer` сами уходят на парящую панель (`custom_viewport`), нажатия — лучом; выпадающие списки `OptionButton` заменяются своим списком. Меню с методом `is_open()` и полем `_screen` узнаётся само.
- На Quest рендер — `gl_compatibility`: поправки света — `src/graphics/compat.gd` и `_adapt_for_compat*` в сценах, неба — `SpaceSky.tune()`.
- Проверка без очков: `VR_FAKE=1 VR_OUT=<папка> VR_TEST="60:head 30 -20;80:shot имя;90:menu;100:ui 960 540;110:click;120:quit"` (действия — в `vr_test.gd`), как на Quest — с `--rendering-method gl_compatibility`. Ошибки `canvas_parent_mark_dirty` при закрытии слоёв — безвредная особенность Godot 4.3.

### Сборка для Meta Quest — `scripts/quest/`
`bash "$S/quest/build_quest.sh" copy` (облегчённая копия проекта в `build/quest_src`, ≈15 мин), затем `... export` (≈8 мин) → `build/quest/Mandala.apk` (≈1,1 ГБ, `com.mandala.teurgia`, Quest 2/3/Pro). Сам проект не меняется: дополнение OpenXR Vendors и настройки экспорта есть только в копии. После правок в `mandala_/` нужны оба шага.
- Инструменты — `C:\Users\shumi\tools`: `jdk-17`, `android-sdk`, `openxr_vendors`, `quest_keystore` (ключ подписи не терять: с другим ключом обновление не встанет поверх старого).
- В копию попадает только то, что нашёл `quest_files.gd` по ссылкам из сцен; `main.tscn` и `mandala5.tscn` туда не входят. Файл, который загружается по собранному в коде пути, может не найтись — сверь `build/quest/files.txt` с содержимым APK (`unzip -Z1`).
- Ошибка `SettingsManager.cs is not compiling` в `export.log` сборке не мешает: C# собирается отдельно (`dotnet publish`), в APK должны быть `mandala.dll` и `libcoreclr.so`.
- Установка: `& C:\Users\shumi\tools\android-sdk\platform-tools\adb.exe install -r build\quest\Mandala.apk`; журнал ошибок с шлема — `adb logcat -s godot`.
