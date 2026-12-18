class_name CarCatalog
extends RefCounted


static func get_cars() -> Array[Dictionary]:
	var cars: Array[Dictionary] = [
		{
			"id": "flyby_gtp",
			"name": "MIDNIGHT VELOCITY GT-P",
			"class_tag": "LM-GT PROTOTİP · RWD",
			"specs": "570 BG  ·  1000 KG  ·  6 İLERİ OTOMATİK",
			"desc": "Karbon monokok şasi, yüksek yere basma kuvveti ve dengeli Monza aerodinamik paketi.",
			"unlocked": true,
			"accent": Color(1.0, 0.356, 0.078),
			"stats": {"speed": 88, "accel": 86, "braking": 76, "grip": 91},
		},
		{
			"id": "apex_v10",
			"name": "APEX V10 GT3",
			"class_tag": "FIA GT3 · RWD · V10",
			"specs": "560 BG  ·  1245 KG  ·  5.2L V10  ·  8800 D/D",
			"desc": "5.2 litrelik atmosferik V10'un 8800 devirlik çığlığı. Arkadan itişli, dengeli ve güçlü frenli gerçek bir GT3 dayanıklılık yarışçısı.",
			"unlocked": true,
			"accent": Color(0.235, 0.792, 0.945),
			"stats": {"speed": 86, "accel": 82, "braking": 88, "grip": 88},
		},
		{
			"id": "monza_lmh",
			"name": "FLYBY HYPERCAR LMH",
			"class_tag": "LE MANS HYPERCAR · AWD",
			"specs": "680 BG  ·  1030 KG  ·  YAKINDA",
			"desc": "Hibrit hiper prototip. Gelecek güncellemede eklenecek.",
			"unlocked": false,
			"accent": Color(1.0, 0.79, 0.20),
			"stats": {"speed": 96, "accel": 94, "braking": 84, "grip": 95},
		},
	]
	return cars


static func get_car(car_id: String) -> Dictionary:
	for car in get_cars():
		if String(car.get("id", "")) == car_id:
			return car
	return {}
