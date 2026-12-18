class_name CarCatalog
extends RefCounted
## Flyby Motorsports — selectable car catalogue (UI reads this list).
## Every entry with unlocked=true has a full physics profile in CarProfiles and
## a visual model handled by CarVisual (legacy Meshy for flyby_gtp, TRELLIS.2
## GLBs under assets/models/trellis/<id>/ for the others).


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
			"class_tag": "LE MANS HYPERCAR · HİBRİT AWD",
			"specs": "690 BG  ·  1030 KG  ·  V8 HİBRİT  ·  9000 D/D",
			"desc": "Yeniden doğan siyah-altın hiper canavar: çift turbolu V8 + ön elektrik aksı, %42 ön tork payı ve devasa yere basma kuvvetiyle 320+ km/s sınıfı.",
			"unlocked": true,
			"accent": Color(1.0, 0.79, 0.20),
			"stats": {"speed": 97, "accel": 96, "braking": 88, "grip": 96},
		},
		{
			"id": "vortex_gt3",
			"name": "VORTEX GT3",
			"class_tag": "FIA GT3 · RWD · V8 BITURBO",
			"specs": "620 BG  ·  1300 KG  ·  4.0L V8 TT  ·  7400 D/D",
			"desc": "Kırmızı-beyaz agresif GT3: düşük devirde patlayan çift turbolu V8 torku, geniş gövde ve yüksek arka kanat yere basma kuvveti.",
			"unlocked": true,
			"accent": Color(0.96, 0.22, 0.16),
			"stats": {"speed": 88, "accel": 86, "braking": 86, "grip": 88},
		},
		{
			"id": "aurora_lmh",
			"name": "AURORA LMH",
			"class_tag": "LE MANS HYPERCAR · AWD · HİBRİT",
			"specs": "720 BG  ·  1040 KG  ·  AWD  ·  8900 D/D",
			"desc": "Mavi-gümüş elektrik destekli hipercar: %45 ön tork payı, çevik 2.58 m dingil mesafesi ve 330 km/s sınıfı son hız.",
			"unlocked": true,
			"accent": Color(0.35, 0.65, 1.0),
			"stats": {"speed": 98, "accel": 97, "braking": 88, "grip": 96},
		},
	]
	return cars


static func get_car(car_id: String) -> Dictionary:
	for car in get_cars():
		if String(car.get("id", "")) == car_id:
			return car
	return {}
