## Записи для практики у ВР-алтаря и порядок их по дням недели.
## Файлы — audio/bhajans (из архива «Бхаджаны», имена латиницей: так надёжнее в сборке для Quest).
## Номер записи («1.3») — как в архиве: первая цифра — день, где запись появилась впервые.
## Чтобы добавить бхаджан: положить mp3 в audio/bhajans, вписать в TRACKS и в нужную группу GROUPS.

const DIR := "res://audio/bhajans/"

## id → [номер для показа, название, файл]
const TRACKS := {
	"1.1": ["1.1", "Ганеша арати", "1_01_ganesha_arati.mp3"],
	"1.2": ["1.2", "Лакшми арати", "1_02_lakshmi_arati.mp3"],
	"1.3": ["1.3", "Шива-шадакшара стотра", "1_03_shiva_shadakshara_stotra.mp3"],
	"1.4": ["1.4", "Рудраштакам", "1_04_rudrashtakam.mp3"],
	"1.5": ["1.5", "Шива арати", "1_05_shiva_arati.mp3"],
	"1.6": ["1.6", "Панчабрахма мантры", "1_06_panchabrahma_mantras.mp3"],
	"1.7": ["1.7", "Прартхана", "1_07_prarthana.mp3"],
	"1.8": ["1.8", "Джая кара (понедельник)", "1_08_jaya_kara_mon.mp3"],
	"1.9": ["1.9", "Шанти мантра", "1_09_shanti_mantra.mp3"],
	"1.10": ["1.10", "4БСБ, 5 минут", "1_10_4bsb_5min.mp3"],
	"2.3": ["2.3", "Датта арати", "2_03_datta_arati.mp3"],
	"2.4": ["2.4", "Датта става", "2_04_datta_stava.mp3"],
	"2.5": ["2.5", "Шанти стотра", "2_05_shanti_stotra.mp3"],
	"2.6": ["2.6", "Джая кара (вторник)", "2_06_jaya_kara_tue.mp3"],
	"3.3": ["3.3", "Вишну арати", "3_03_vishnu_arati.mp3"],
	"3.4": ["3.4", "Читтастхайрьякам стотра", "3_04_chittasthairyakam_stotra.mp3"],
	"3.5": ["3.5", "Джая кара (среда)", "3_05_jaya_kara_wed.mp3"],
	"4.1": ["4.1", "Гуру-падука стотра", "4_01_guru_paduka_stotra.mp3"],
	"4.2": ["4.2", "Джая кара (четверг)", "4_02_jaya_kara_thu.mp3"],
	"4.3": ["4.3", "Маха арати (полный вариант)", "4_03_maha_arati_full.mp3"],
	"4.4": ["4.4", "Гуру стотра", "4_04_guru_stotra.mp3"],
	"4.5": ["4.5", "Гуру-йога", "4_05_guru_yoga.mp3"],
	"4.6": ["4.6", "Посвящение заслуг", "4_06_dedication.mp3"],
	"5.3": ["5.3", "Почитание Сарасвати", "5_03_sarasvati_puja.mp3"],
	"5.4": ["5.4", "Ашталакшми стотра", "5_04_ashtalakshmi_stotra.mp3"],
	"5.5": ["5.5", "Джая кара (пятница)", "5_05_jaya_kara_fri.mp3"],
	"6.4": ["6.4", "Нирвана шатакам", "6_04_nirvana_shatakam.mp3"],
	"6.5": ["6.5", "Тотакаштакам", "6_05_totakashtakam.mp3"],
	"6.6": ["6.6", "Джая кара (суббота)", "6_06_jaya_kara_sat.mp3"],
	"shiva_lingashtakam": ["", "Шива лингаштакам", "shiva_lingashtakam.mp3"],
	"shiva_mangalam": ["", "Шива мангалам", "shiva_mangalam.mp3"],
	"shiva_panchakshara": ["", "Шива панчакшара стотра", "shiva_panchakshara_stotra.mp3"],
	"datta_16": ["", "Шестнадцать аватаров Даттатреи", "datta_16_avatars.mp3"],
	"guru_mahapuja": ["", "Гуру-йога, махапуджа (2007)", "guru_yoga_mahapuja_2007.mp3"],
	"lakshmi_puja": ["", "Почитание Лакшми", "lakshmi_puja.mp3"],
	"maha_arati_thu": ["", "Маха арати (четверг)", "maha_arati_thursday.mp3"],
	"pratah": ["", "Пратах калин прартхана", "pratah_kalin_prarthana.mp3"],
}

## Бхаджаны божествам дня: в плейлисте на месте «@группа» играют все её записи подряд.
## Пустая группа видна в списке, но пропускается — записей для неё пока нет.
const GROUPS := {
	"shiva": ["Бхаджаны Шиве", ["shiva_lingashtakam", "shiva_mangalam", "shiva_panchakshara"]],
	"datta": ["Бхаджаны Даттатрее", ["2.4", "datta_16"]],
	"vishnu": ["Бхаджаны Вишну", []],
	"guru": ["Бхаджаны Гуру", ["guru_mahapuja"]],
	"shakti": ["Бхаджаны Ади Шакти, Лакшми, Таре, Сарасвати", ["lakshmi_puja"]],
	"ganesha": ["Бхаджаны Ганеше и сиддхам, Прабхакаре, Рамалинге, Брахману", []],
}

## Практика по дням недели (порядок — как в списке практики)
const PLAYLISTS := [
	["Понедельник", "Пн", ["1.1", "1.2", "1.3", "1.4", "1.5", "1.6", "1.7", "@shiva", "1.8", "1.9", "1.10"]],
	["Вторник", "Вт", ["1.1", "1.2", "2.3", "1.7", "2.5", "@datta", "2.6", "1.9", "1.10"]],
	["Среда", "Ср", ["1.1", "1.2", "3.3", "1.7", "3.4", "@vishnu", "3.5", "1.9", "1.10"]],
	["Четверг", "Чт", ["4.1", "4.2", "4.3", "1.7", "4.4", "@guru", "1.9", "4.5", "1.10"]],
	["Пятница", "Пт", ["1.1", "1.2", "5.3", "1.7", "5.4", "@shakti", "5.5", "1.9", "1.10"]],
	["Суббота", "Сб", ["1.1", "1.2", "1.7", "6.4", "6.5", "@ganesha", "6.6", "1.9", "1.10"]],
]

## Строки списка для показа: [вид, текст, id записи или "", внутри группы]; вид — "track", "group" (заголовок группы), "empty"
static func rows(items: Array) -> Array:
	var out := []
	for item: String in items:
		if item.begins_with("@"):
			var g: Array = GROUPS[item.substr(1)]
			out.append(["group", g[0], "", false])
			if (g[1] as Array).is_empty():
				out.append(["empty", "записей пока нет", "", true])
			for id: String in g[1]:
				out.append(["track", title(id), id, true])
		else:
			out.append(["track", title(id_check(item)), item, false])
	return out

## Все записи архива по порядку
static func all_items() -> Array:
	return TRACKS.keys()

## Записи плейлиста подряд, как они будут играть
static func queue(items: Array) -> Array[String]:
	var out: Array[String] = []
	for r in rows(items):
		if r[0] == "track":
			out.append(r[2])
	return out

static func title(id: String) -> String:
	var t: Array = TRACKS[id]
	return (t[0] + "  " + t[1]) if t[0] != "" else t[1]

static func path(id: String) -> String:
	return DIR + TRACKS[id][2]

static func id_check(id: String) -> String:
	assert(TRACKS.has(id), "нет записи " + id)
	return id
