extends RefCounted
# Detailed side-profile silhouettes for the loadout menu and HUD.
# Drawn procedurally (polygons / thick lines / ellipses) at 2x and
# downscaled for antialiasing. Muzzle points right. Two-tone: light
# body, dark detail cut-outs, small orange/cyan accents so each item
# reads at a glance (mag, drum, scope, bipod, blade, viewport...).

static var _cache := {}

const BODY := Color(0.86, 0.89, 0.93, 1.0)
const MID := Color(0.58, 0.64, 0.72, 1.0)
const DARK := Color(0.16, 0.19, 0.24, 1.0)
const ACCENT := Color(0.95, 0.55, 0.15, 1.0)
const CYAN := Color(0.35, 0.9, 1.0, 1.0)
const CLEAR := Color(0, 0, 0, 0)

static func weapon_texture(wi: int) -> ImageTexture:
	var key := "w%d" % wi
	if _cache.has(key):
		return _cache[key]
	var s := 2.0
	var img := Image.create(720, 200, false, Image.FORMAT_RGBA8)
	img.fill(CLEAR)
	_draw_weapon(img, wi, s)
	img.resize(216, 60, Image.INTERPOLATE_BILINEAR)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex

static func item_texture(kind: String) -> ImageTexture:
	var key := "i_" + kind
	if _cache.has(key):
		return _cache[key]
	var s := 2.0
	var img := Image.create(400, 280, false, Image.FORMAT_RGBA8)
	img.fill(CLEAR)
	_draw_item(img, kind, s)
	img.resize(86, 60, Image.INTERPOLATE_BILINEAR)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


# Discord community icon (top-right main menu): blurple rounded
# square with a white controller-face mark, drawn procedurally.
static func discord_texture() -> ImageTexture:
	if _cache.has("discord"):
		return _cache["discord"]
	var s := 2.0
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	img.fill(CLEAR)
	var blurple := Color(0.345, 0.396, 0.949, 1.0)
	# rounded square
	_rect(img, 28, 14, 72, 100, blurple, s)
	_rect(img, 14, 28, 100, 72, blurple, s)
	for c in [Vector2(28, 28), Vector2(100, 28), Vector2(28, 100), Vector2(100, 100)]:
		_ellipse(img, c, 14, 14, blurple, s)
	# white face: wide rounded blob with ear bumps
	_ellipse(img, Vector2(64, 66), 34, 26, Color.WHITE, s)
	_poly(img, [Vector2(34, 52), Vector2(42, 38), Vector2(56, 46), Vector2(72, 46), Vector2(86, 38), Vector2(94, 52), Vector2(90, 84), Vector2(76, 94), Vector2(52, 94), Vector2(38, 84)], Color.WHITE, s)
	# eyes + mouth cut-outs in blurple
	_ellipse(img, Vector2(52, 66), 5, 8, blurple, s)
	_ellipse(img, Vector2(76, 66), 5, 8, blurple, s)
	_arc(img, Vector2(64, 74), 13.0, 0.25 * PI, 0.75 * PI, 4.0, blurple, s)
	img.resize(128, 128, Image.INTERPOLATE_BILINEAR)
	var tex := ImageTexture.create_from_image(img)
	_cache["discord"] = tex
	return tex

# ---------- drawing primitives (design coords, scaled by s) ----------

static func _poly(img: Image, pts: Array, col: Color, s: float) -> void:
	var p := PackedVector2Array()
	var miny := 1e9
	var maxy := -1e9
	for v in pts:
		var q: Vector2 = v * s
		p.append(q)
		miny = minf(miny, q.y)
		maxy = maxf(maxy, q.y)
	var y0 := maxi(int(floor(miny)), 0)
	var y1 := mini(int(ceil(maxy)), img.get_height() - 1)
	for y in range(y0, y1 + 1):
		var yc := y + 0.5
		var xs: Array = []
		for i in p.size():
			var a := p[i]
			var b := p[(i + 1) % p.size()]
			if (a.y <= yc and b.y > yc) or (b.y <= yc and a.y > yc):
				xs.append(a.x + (yc - a.y) / (b.y - a.y) * (b.x - a.x))
		xs.sort()
		var i := 0
		while i + 1 < xs.size():
			var x0 := maxi(int(ceil(xs[i])), 0)
			var x1 := mini(int(floor(xs[i + 1])), img.get_width() - 1)
			if x1 >= x0:
				img.fill_rect(Rect2i(x0, y, x1 - x0 + 1, 1), col)
			i += 2

static func _rect(img: Image, x: float, y: float, w: float, h: float, col: Color, s: float) -> void:
	_poly(img, [Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)], col, s)

static func _ellipse(img: Image, c: Vector2, rx: float, ry: float, col: Color, s: float) -> void:
	var pts: Array = []
	for i in 40:
		var a := TAU * float(i) / 40.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	_poly(img, pts, col, s)

static func _line(img: Image, a: Vector2, b: Vector2, width: float, col: Color, s: float) -> void:
	var steps := maxi(int(a.distance_to(b) * s), 1)
	for i in steps + 1:
		var c := a.lerp(b, float(i) / float(steps))
		_ellipse(img, c, width * 0.5, width * 0.5, col, s)

static func _polyline(img: Image, pts: Array, width: float, col: Color, s: float) -> void:
	for i in pts.size() - 1:
		_line(img, pts[i], pts[i + 1], width, col, s)

static func _arc(img: Image, c: Vector2, r: float, a0: float, a1: float, width: float, col: Color, s: float) -> void:
	var pts: Array = []
	for i in 25:
		var a := lerpf(a0, a1, float(i) / 24.0)
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	_polyline(img, pts, width, col, s)

# ---------- weapons (360x100 design space) ----------

static func _grip_mag(img: Image, s: float, grip_x: float, mag_pts: Array) -> void:
	_poly(img, mag_pts, BODY, s)
	_poly(img, [Vector2(grip_x, 56), Vector2(grip_x + 17, 56), Vector2(grip_x + 9, 88), Vector2(grip_x - 7, 85)], BODY, s)
	_line(img, Vector2(grip_x + 13, 60), Vector2(grip_x + 5, 84), 3.0, DARK, s)
	# trigger + guard
	_arc(img, Vector2(grip_x + 30, 62), 11.0, 0.15, PI * 0.95, 3.5, BODY, s)
	_line(img, Vector2(grip_x + 27, 56), Vector2(grip_x + 24, 68), 3.5, DARK, s)

static func _draw_weapon(img: Image, wi: int, s: float) -> void:
	match wi:
		0:  # Assault rifle: stock, handguard vents, curved mag, muzzle brake
			_poly(img, [Vector2(6, 34), Vector2(58, 40), Vector2(58, 58), Vector2(30, 62), Vector2(14, 80), Vector2(4, 58)], BODY, s)
			_rect(img, 54, 36, 112, 22, BODY, s)
			_poly(img, [Vector2(164, 38), Vector2(256, 41), Vector2(256, 55), Vector2(164, 57)], MID, s)
			for i in 5:
				_rect(img, 178 + i * 16, 45, 9, 5, DARK, s)
			_rect(img, 254, 45, 76, 6, BODY, s)
			_rect(img, 326, 40, 28, 16, BODY, s)
			for i in 3:
				_rect(img, 331 + i * 8, 42, 3, 12, DARK, s)
			_grip_mag(img, s, 70, [Vector2(116, 56), Vector2(136, 56), Vector2(144, 94), Vector2(122, 98), Vector2(112, 72)])
			_rect(img, 66, 22, 10, 15, BODY, s)  # rear sight
			_rect(img, 240, 27, 6, 14, BODY, s)  # front post
			_rect(img, 96, 28, 44, 7, MID, s)  # rail
			_ellipse(img, Vector2(88, 47), 4, 4, ACCENT, s)
		1:  # SMG: compact, long straight mag, foregrip, folding stock
			_poly(img, [Vector2(14, 38), Vector2(52, 42), Vector2(52, 58), Vector2(28, 60), Vector2(16, 72)], BODY, s)
			_rect(img, 50, 36, 104, 24, BODY, s)
			_poly(img, [Vector2(152, 40), Vector2(224, 42), Vector2(224, 55), Vector2(152, 57)], MID, s)
			for i in 4:
				_rect(img, 164 + i * 15, 46, 8, 5, DARK, s)
			_rect(img, 222, 45, 52, 6, BODY, s)
			_rect(img, 270, 41, 34, 14, BODY, s)  # suppressor-ish muzzle
			_rect(img, 282, 41, 3, 14, DARK, s)
			_rect(img, 294, 41, 3, 14, DARK, s)
			_grip_mag(img, s, 62, [Vector2(104, 58), Vector2(122, 58), Vector2(128, 98), Vector2(110, 98)])
			_poly(img, [Vector2(190, 56), Vector2(204, 56), Vector2(200, 82), Vector2(188, 80)], BODY, s)  # foregrip
			_rect(img, 78, 24, 52, 7, MID, s)
			_rect(img, 70, 14, 8, 12, BODY, s)
			_ellipse(img, Vector2(96, 48), 4, 4, ACCENT, s)
		2:  # Grenade launcher: huge drum, fat barrel
			_poly(img, [Vector2(8, 36), Vector2(54, 42), Vector2(54, 60), Vector2(28, 64), Vector2(12, 80), Vector2(4, 58)], BODY, s)
			_rect(img, 50, 38, 62, 24, BODY, s)
			_ellipse(img, Vector2(158, 56), 42, 38, BODY, s)  # drum
			_ellipse(img, Vector2(158, 56), 42, 38, CLEAR, s)
			_ellipse(img, Vector2(158, 56), 40, 36, BODY, s)
			for i in 6:
				var a := TAU * float(i) / 6.0 + 0.4
				_ellipse(img, Vector2(158, 56) + Vector2(cos(a) * 24, sin(a) * 21), 8, 8, DARK, s)
			_ellipse(img, Vector2(158, 56), 7, 7, MID, s)
			_rect(img, 196, 42, 104, 15, BODY, s)  # fat barrel
			_rect(img, 296, 38, 34, 23, BODY, s)  # muzzle bell
			_ellipse(img, Vector2(330, 49), 4, 9, DARK, s)
			_grip_mag(img, s, 62, [Vector2(96, 60), Vector2(108, 60), Vector2(104, 78), Vector2(94, 76)])
			_rect(img, 84, 24, 40, 7, MID, s)
			_rect(img, 238, 28, 6, 14, BODY, s)
		4:  # LMG: box mag, belt, bipod, carry handle
			_poly(img, [Vector2(4, 34), Vector2(54, 40), Vector2(54, 58), Vector2(28, 62), Vector2(12, 80), Vector2(2, 56)], BODY, s)
			_rect(img, 50, 34, 118, 26, BODY, s)
			_poly(img, [Vector2(166, 38), Vector2(252, 41), Vector2(252, 55), Vector2(166, 57)], MID, s)
			for i in 5:
				_rect(img, 180 + i * 15, 45, 8, 5, DARK, s)
			_rect(img, 250, 45, 72, 6, BODY, s)
			_rect(img, 318, 40, 30, 16, BODY, s)
			for i in 3:
				_rect(img, 324 + i * 8, 42, 3, 12, DARK, s)
			# belt over the top into the feed tray
			for i in 6:
				_rect(img, 118 + i * 10, 24 + i, 6, 10, Color(0.85, 0.65, 0.3, 1), s)
			_rect(img, 76, 14, 46, 7, MID, s)  # carry handle
			_rect(img, 82, 20, 6, 14, MID, s)
			_rect(img, 112, 20, 6, 14, MID, s)
			# big box magazine
			_poly(img, [Vector2(96, 58), Vector2(150, 58), Vector2(146, 96), Vector2(100, 96)], BODY, s)
			_rect(img, 104, 68, 38, 5, DARK, s)
			_rect(img, 104, 80, 38, 5, DARK, s)
			_grip_mag(img, s, 58, [Vector2(84, 58), Vector2(92, 58), Vector2(90, 68), Vector2(83, 66)])
			# bipod
			_line(img, Vector2(238, 56), Vector2(222, 96), 6.0, BODY, s)
			_line(img, Vector2(238, 56), Vector2(258, 96), 6.0, BODY, s)
		6:  # Shotgun: heat shield, pump, tube, hammer
			_poly(img, [Vector2(2, 32), Vector2(56, 40), Vector2(56, 60), Vector2(28, 64), Vector2(12, 84), Vector2(0, 56)], BODY, s)
			_rect(img, 52, 38, 58, 24, BODY, s)
			_ellipse(img, Vector2(66, 30), 8, 10, BODY, s)  # exposed hammer
			_rect(img, 108, 40, 196, 11, BODY, s)  # barrel + heat shield
			for i in 9:
				_ellipse(img, Vector2(126 + i * 20, 45), 4, 3, DARK, s)
			_rect(img, 304, 38, 30, 15, BODY, s)
			_ellipse(img, Vector2(334, 45), 4, 6, DARK, s)
			_rect(img, 112, 56, 150, 7, MID, s)  # magazine tube
			_poly(img, [Vector2(150, 52), Vector2(206, 52), Vector2(206, 68), Vector2(150, 68)], BODY, s)  # pump
			for i in 5:
				_rect(img, 158 + i * 11, 54, 4, 12, DARK, s)
			_grip_mag(img, s, 60, [Vector2(88, 60), Vector2(96, 60), Vector2(94, 70), Vector2(87, 68)])
			_ellipse(img, Vector2(316, 34), 4, 4, ACCENT, s)  # bead
		8:  # Double-Barrel Sniper: twin barrels, scope, wood stock
			_poly(img, [Vector2(2, 36), Vector2(56, 42), Vector2(56, 60), Vector2(28, 64), Vector2(12, 84), Vector2(0, 58)], BODY, s)
			_rect(img, 52, 40, 66, 22, BODY, s)  # receiver
			_rect(img, 116, 38, 190, 7, BODY, s)  # upper barrel
			_rect(img, 116, 49, 190, 7, MID, s)  # lower barrel (pair reads side-by-side)
			_rect(img, 150, 36, 10, 22, ACCENT, s)  # barrel band
			_rect(img, 238, 36, 10, 22, ACCENT, s)
			_poly(img, [Vector2(304, 34), Vector2(346, 38), Vector2(346, 58), Vector2(304, 62)], BODY, s)  # twin muzzle rings
			_ellipse(img, Vector2(344, 42), 3, 4, DARK, s)
			_ellipse(img, Vector2(344, 53), 3, 4, DARK, s)
			# scope with brass rings
			_rect(img, 66, 15, 76, 13, BODY, s)
			_poly(img, [Vector2(138, 12), Vector2(158, 17), Vector2(158, 27), Vector2(138, 31)], BODY, s)
			_ellipse(img, Vector2(156, 22), 3, 6, CYAN, s)
			_rect(img, 96, 5, 16, 11, MID, s)  # turret
			_rect(img, 78, 28, 8, 12, ACCENT, s)
			_rect(img, 122, 28, 8, 12, ACCENT, s)
			# twin hammers + wood forend, no magazine
			_line(img, Vector2(56, 40), Vector2(44, 26), 6.0, BODY, s)
			_ellipse(img, Vector2(43, 25), 5, 4, ACCENT, s)
			_poly(img, [Vector2(118, 56), Vector2(196, 56), Vector2(188, 70), Vector2(124, 70)], MID, s)
			_grip_mag(img, s, 58, [Vector2(72, 60), Vector2(88, 60), Vector2(84, 84), Vector2(70, 82)])
		3:  # Pistol
			_poly(img, [Vector2(96, 30), Vector2(262, 30), Vector2(268, 44), Vector2(262, 52), Vector2(110, 52), Vector2(96, 44)], BODY, s)
			for i in 4:
				_line(img, Vector2(116 + i * 9, 34), Vector2(112 + i * 9, 50), 3.5, DARK, s)  # slide serrations
			_rect(img, 108, 20, 10, 11, BODY, s)
			_rect(img, 246, 21, 7, 10, BODY, s)
			_rect(img, 262, 36, 12, 10, MID, s)
			_poly(img, [Vector2(104, 52), Vector2(150, 52), Vector2(138, 98), Vector2(100, 96), Vector2(98, 64)], BODY, s)  # grip
			_line(img, Vector2(116, 60), Vector2(108, 92), 3.0, DARK, s)
			_arc(img, Vector2(168, 60), 15.0, 0.1, PI * 0.95, 4.0, BODY, s)
			_line(img, Vector2(162, 52), Vector2(156, 66), 4.0, DARK, s)
			_rect(img, 96, 94, 46, 6, MID, s)  # mag base
			_ellipse(img, Vector2(132, 42), 4, 4, ACCENT, s)
		5:  # Revolver: pentagon cylinder, underlug, hammer, curved grip
			_poly(img, [Vector2(92, 44), Vector2(128, 40), Vector2(128, 62), Vector2(100, 66), Vector2(88, 56)], BODY, s)  # frame
			_poly(img, [Vector2(84, 34), Vector2(104, 26), Vector2(110, 36), Vector2(94, 46)], BODY, s)  # hammer
			var cyl: Array = []
			for i in 5:
				var a := -PI / 2.0 + TAU * float(i) / 5.0
				cyl.append(Vector2(152, 52) + Vector2(cos(a) * 27, sin(a) * 27))
			_poly(img, cyl, BODY, s)
			for i in 5:
				var a2 := -PI / 2.0 + TAU * float(i) / 5.0
				_ellipse(img, Vector2(152, 52) + Vector2(cos(a2) * 15, sin(a2) * 15), 5, 5, DARK, s)
			_ellipse(img, Vector2(152, 52), 5, 5, MID, s)
			_poly(img, [Vector2(176, 40), Vector2(306, 42), Vector2(310, 52), Vector2(300, 58), Vector2(178, 60)], BODY, s)  # barrel
			_poly(img, [Vector2(178, 58), Vector2(272, 58), Vector2(262, 70), Vector2(182, 70)], MID, s)  # underlug
			_rect(img, 292, 30, 7, 12, BODY, s)
			_ellipse(img, Vector2(295, 30), 3, 3, ACCENT, s)
			_poly(img, [Vector2(92, 62), Vector2(122, 64), Vector2(112, 98), Vector2(84, 96), Vector2(82, 74)], BODY, s)  # grip
			_arc(img, Vector2(138, 68), 13.0, 0.1, PI * 0.9, 4.0, BODY, s)
		7:  # Smart Pistol: suppressed, LAM box, orange accents
			_poly(img, [Vector2(70, 32), Vector2(216, 32), Vector2(222, 46), Vector2(216, 54), Vector2(84, 54), Vector2(70, 44)], BODY, s)
			_rect(img, 216, 36, 84, 15, MID, s)  # suppressor
			_rect(img, 232, 36, 4, 15, DARK, s)
			_rect(img, 268, 36, 4, 15, DARK, s)
			_ellipse(img, Vector2(300, 43), 4, 6, DARK, s)
			_rect(img, 150, 54, 52, 17, BODY, s)  # LAM
			_ellipse(img, Vector2(198, 62), 5, 6, CYAN, s)
			_poly(img, [Vector2(80, 54), Vector2(122, 54), Vector2(112, 98), Vector2(76, 96), Vector2(74, 66)], BODY, s)
			_arc(img, Vector2(140, 62), 14.0, 0.1, PI * 0.95, 4.0, BODY, s)
			_rect(img, 88, 22, 34, 9, DARK, s)  # rear display
			_rect(img, 92, 25, 26, 3, CYAN, s)
			_rect(img, 96, 40, 44, 5, ACCENT, s)
			for i in 3:
				_line(img, Vector2(92 + i * 9, 36), Vector2(88 + i * 9, 52), 3.5, DARK, s)

		9:  # Triple Action Thunder: single-shot .50 BMG breech pistol, huge brake
			_poly(img, [Vector2(58, 44), Vector2(128, 40), Vector2(134, 64), Vector2(66, 70)], BODY, s)  # receiver/breech
			_rect(img, 128, 42, 150, 13, BODY, s)  # single fat barrel
			_rect(img, 128, 55, 120, 6, MID, s)  # underlug
			_rect(img, 278, 34, 58, 30, DARK, s)  # huge muzzle brake
			for i in 3:
				_rect(img, 288 + i * 16, 36, 7, 26, CLEAR, s)  # brake slots
			_ellipse(img, Vector2(336, 49), 4, 7, DARK, s)  # .50 bore
			_rect(img, 84, 30, 34, 10, DARK, s)  # rear sight / hammer area
			_ellipse(img, Vector2(262, 36), 4, 5, ACCENT, s)  # front post
			_poly(img, [Vector2(72, 66), Vector2(108, 66), Vector2(100, 100), Vector2(66, 98)], Color(0.45, 0.30, 0.18, 1), s)  # pistol grip
			_arc(img, Vector2(122, 72), 13.0, 0.1, PI * 0.9, 4.0, BODY, s)

		10:  # Burst pistol: machine pistol, compensator, front grip, ext mag
			_poly(img, [Vector2(72, 32), Vector2(248, 32), Vector2(254, 46), Vector2(246, 54), Vector2(86, 54), Vector2(72, 44)], BODY, s)
			for i in 5:
				_line(img, Vector2(92 + i * 9, 36), Vector2(88 + i * 9, 52), 3.5, DARK, s)
			_rect(img, 248, 34, 62, 19, MID, s)  # compensator
			for i in 3:
				_rect(img, 258 + i * 18, 34, 8, 8, DARK, s)
			_ellipse(img, Vector2(310, 43), 4, 7, DARK, s)
			_poly(img, [Vector2(208, 54), Vector2(228, 54), Vector2(226, 86), Vector2(210, 86)], BODY, s)  # folding front grip
			_poly(img, [Vector2(82, 54), Vector2(124, 54), Vector2(116, 92), Vector2(80, 90), Vector2(78, 66)], BODY, s)
			_poly(img, [Vector2(92, 88), Vector2(118, 88), Vector2(114, 99), Vector2(90, 99)], MID, s)  # extended mag
			_arc(img, Vector2(144, 62), 14.0, 0.1, PI * 0.95, 4.0, BODY, s)
			_rect(img, 84, 21, 10, 12, BODY, s)
			_rect(img, 228, 22, 7, 11, BODY, s)
			_rect(img, 104, 40, 36, 5, ACCENT, s)  # burst marking
		11:  # AK rifle: wood stock/handguard, curved mag, gas tube, slant brake
			_poly(img, [Vector2(2, 34), Vector2(54, 40), Vector2(54, 58), Vector2(28, 62), Vector2(12, 80), Vector2(0, 56)], Color(0.62, 0.42, 0.24, 1), s)
			_rect(img, 50, 36, 104, 23, BODY, s)
			_poly(img, [Vector2(152, 40), Vector2(238, 42), Vector2(238, 58), Vector2(152, 60)], Color(0.62, 0.42, 0.24, 1), s)  # wood handguard
			for i in 4:
				_rect(img, 166 + i * 18, 45, 8, 10, DARK, s)
			_rect(img, 150, 30, 96, 7, MID, s)  # gas tube
			_rect(img, 238, 44, 74, 6, BODY, s)
			_poly(img, [Vector2(308, 38), Vector2(344, 42), Vector2(340, 56), Vector2(308, 54)], BODY, s)  # slant brake
			_rect(img, 282, 22, 9, 24, BODY, s)  # tall front sight
			_ellipse(img, Vector2(286, 22), 3, 3, ACCENT, s)
			# strongly curved magazine
			_poly(img, [Vector2(104, 57), Vector2(128, 57), Vector2(142, 82), Vector2(150, 97), Vector2(126, 99), Vector2(112, 76)], BODY, s)
			_grip_mag(img, s, 62, [Vector2(86, 58), Vector2(94, 58), Vector2(92, 68), Vector2(85, 66)])
			_line(img, Vector2(66, 44), Vector2(104, 56), 5.0, DARK, s)  # selector lever
			_rect(img, 72, 24, 40, 7, MID, s)
		12:  # High-powered revolver: huge cylinder, long ported barrel, wood grip
			_poly(img, [Vector2(64, 42), Vector2(112, 36), Vector2(114, 68), Vector2(78, 72), Vector2(60, 58)], BODY, s)
			_poly(img, [Vector2(52, 30), Vector2(78, 20), Vector2(86, 34), Vector2(64, 44)], BODY, s)  # hammer
			var cyl13: Array = []
			for i in 5:
				var a13 := -PI / 2.0 + TAU * float(i) / 5.0
				cyl13.append(Vector2(140, 52) + Vector2(cos(a13) * 34, sin(a13) * 34))
			_poly(img, cyl13, BODY, s)
			for i in 5:
				var a14 := -PI / 2.0 + TAU * float(i) / 5.0
				_ellipse(img, Vector2(140, 52) + Vector2(cos(a14) * 19, sin(a14) * 19), 6, 6, DARK, s)
			_poly(img, [Vector2(168, 36), Vector2(322, 38), Vector2(328, 50), Vector2(318, 60), Vector2(170, 62)], BODY, s)  # long barrel
			for i in 3:
				_rect(img, 282 + i * 14, 36, 7, 10, DARK, s)  # compensator ports
			_poly(img, [Vector2(170, 60), Vector2(286, 60), Vector2(276, 74), Vector2(174, 74)], MID, s)  # underlug
			_rect(img, 306, 24, 8, 14, BODY, s)
			_ellipse(img, Vector2(310, 24), 3, 3, ACCENT, s)
			_poly(img, [Vector2(66, 68), Vector2(104, 70), Vector2(94, 99), Vector2(58, 97), Vector2(56, 80)], Color(0.62, 0.42, 0.24, 1), s)  # wood grip
			_arc(img, Vector2(122, 74), 14.0, 0.1, PI * 0.9, 4.0, BODY, s)

		13:  # RPG-7: tube, warhead cone, wood grips
			_poly(img, [Vector2(6, 28), Vector2(34, 36), Vector2(34, 58), Vector2(6, 68)], DARK, s)
			_rect(img, 30, 38, 190, 18, Color(0.34, 0.40, 0.24, 1), s)
			for i in 3:
				_rect(img, 70 + i * 42, 36, 26, 22, Color(0.52, 0.36, 0.20, 1), s)
			_poly(img, [Vector2(212, 20), Vector2(292, 20), Vector2(352, 47), Vector2(292, 74), Vector2(212, 74)], Color(0.34, 0.40, 0.24, 1), s)  # big warhead
			_rect(img, 104, 56, 14, 34, Color(0.52, 0.36, 0.20, 1), s)
			_rect(img, 168, 56, 13, 30, Color(0.52, 0.36, 0.20, 1), s)
			_rect(img, 120, 22, 10, 16, BODY, s)
		14:  # Auto GL (reference): vented shroud, box mag, skeleton stock, foregrip
			_poly(img, [Vector2(238, 34), Vector2(330, 34), Vector2(352, 44), Vector2(352, 78), Vector2(330, 84), Vector2(268, 62), Vector2(238, 58)], BODY, s)
			_rect(img, 150, 30, 96, 34, BODY, s)
			_arc(img, Vector2(168, 24), 11.0, PI, TAU, 4.0, BODY, s)
			_rect(img, 28, 32, 126, 32, MID, s)
			for i in 4:
				_rect(img, 44 + i * 28, 38, 16, 8, DARK, s)
				_rect(img, 44 + i * 28, 52, 16, 7, DARK, s)
			_ellipse(img, Vector2(28, 48), 10, 17, DARK, s)
			_rect(img, 74, 62, 15, 34, BODY, s)  # foregrip
			_rect(img, 158, 62, 44, 36, DARK, s)  # box mag
			for i in 3:
				_rect(img, 158, 70 + i * 10, 44, 3, MID, s)
			_poly(img, [Vector2(216, 62), Vector2(238, 62), Vector2(228, 98), Vector2(208, 96)], BODY, s)
		15:  # DMR: long barrel, scope, straight mag
			_poly(img, [Vector2(6, 36), Vector2(56, 40), Vector2(56, 58), Vector2(28, 64), Vector2(12, 80), Vector2(4, 58)], BODY, s)
			_rect(img, 52, 36, 120, 22, BODY, s)
			_rect(img, 170, 42, 150, 8, MID, s)
			_rect(img, 318, 38, 30, 16, BODY, s)
			_rect(img, 92, 18, 74, 13, DARK, s)  # scope tube
			_ellipse(img, Vector2(168, 24), 7, 9, Color(0.35, 0.85, 1.0, 1), s)
			_rect(img, 108, 30, 8, 8, DARK, s)
			_rect(img, 142, 30, 8, 8, DARK, s)
			_grip_mag(img, s, 72, [Vector2(118, 56), Vector2(140, 56), Vector2(138, 92), Vector2(118, 92)])

# ---------- items (200x140 design space) ----------

static func _draw_item(img: Image, kind: String, s: float) -> void:
	match kind:
		"axe":
			_line(img, Vector2(52, 126), Vector2(128, 34), 13.0, MID, s)  # handle
			_line(img, Vector2(52, 126), Vector2(128, 34), 5.0, DARK, s)
			_ellipse(img, Vector2(48, 130), 9, 9, ACCENT, s)
			# sci-fi head: angular blade, glowing edge, rear spike
			_poly(img, [Vector2(116, 18), Vector2(168, 10), Vector2(186, 44), Vector2(172, 86), Vector2(138, 66), Vector2(122, 44)], BODY, s)
			_polyline(img, [Vector2(168, 10), Vector2(186, 44), Vector2(172, 86)], 7.0, CYAN, s)
			_poly(img, [Vector2(118, 30), Vector2(84, 18), Vector2(112, 48)], BODY, s)  # spike
			_ellipse(img, Vector2(140, 42), 6, 6, ACCENT, s)
		"frag":
			_ellipse(img, Vector2(100, 86), 46, 48, BODY, s)
			for i in 3:
				_arc(img, Vector2(100, 86), 30.0 + i * 0.1, 0.3, PI - 0.3, 4.0, DARK, s)
				_line(img, Vector2(66 + i * 34, 52), Vector2(66 + i * 34, 120), 4.0, DARK, s)
			_line(img, Vector2(56, 86), Vector2(144, 86), 4.0, DARK, s)
			_rect(img, 86, 30, 28, 16, MID, s)  # neck
			_poly(img, [Vector2(100, 30), Vector2(152, 14), Vector2(158, 26), Vector2(112, 42)], BODY, s)  # lever
			_arc(img, Vector2(66, 26), 15.0, 0, TAU, 5.0, ACCENT, s)  # pull ring
		"molotov":
			_poly(img, [Vector2(78, 52), Vector2(122, 52), Vector2(128, 130), Vector2(72, 130)], Color(0.25, 0.45, 0.25, 1), s)
			_rect(img, 88, 30, 24, 24, Color(0.25, 0.45, 0.25, 1), s)
			_poly(img, [Vector2(100, 4), Vector2(122, 26), Vector2(106, 34), Vector2(118, 44), Vector2(92, 40), Vector2(84, 24)], ACCENT, s)
			_rect(img, 78, 86, 44, 26, BODY, s)
		"smoke":
			_ellipse(img, Vector2(64, 92), 42, 34, MID, s)
			_ellipse(img, Vector2(108, 74), 48, 40, BODY, s)
			_ellipse(img, Vector2(142, 98), 38, 30, MID, s)
			_rect(img, 88, 104, 26, 30, DARK, s)
		"cloak":
			_poly(img, [Vector2(100, 12), Vector2(146, 52), Vector2(162, 130), Vector2(128, 118), Vector2(100, 130), Vector2(72, 118), Vector2(38, 130), Vector2(54, 52)], BODY, s)
			_ellipse(img, Vector2(100, 52), 27, 30, DARK, s)  # hood opening
			_ellipse(img, Vector2(100, 58), 16, 19, MID, s)
			_ellipse(img, Vector2(100, 92), 7, 7, CYAN, s)  # clasp
			_line(img, Vector2(72, 78), Vector2(62, 122), 4.0, DARK, s)
			_line(img, Vector2(128, 78), Vector2(138, 122), 4.0, DARK, s)
		"stim":
			# syringe diagonal, needle up-right
			_line(img, Vector2(128, 52), Vector2(178, 12), 5.0, BODY, s)  # needle
			_poly(img, [Vector2(58, 108), Vector2(112, 46), Vector2(136, 66), Vector2(84, 128)], BODY, s)  # barrel
			_poly(img, [Vector2(72, 104), Vector2(108, 62), Vector2(122, 74), Vector2(88, 116)], ACCENT, s)  # liquid
			for i in 4:
				var t := 0.25 + i * 0.18
				var c := Vector2(66, 116).lerp(Vector2(122, 56), t)
				_line(img, c + Vector2(-7, -6), c + Vector2(7, 6), 3.0, DARK, s)
			_line(img, Vector2(44, 96), Vector2(76, 128), 8.0, MID, s)  # finger flange
			_line(img, Vector2(58, 108), Vector2(30, 134), 8.0, MID, s)  # plunger rod
			_line(img, Vector2(16, 122), Vector2(44, 148 - 14), 9.0, BODY, s)  # thumb pad (clamped in canvas)
		"grapple":
			# rope curve into a 3-prong grappling hook (prongs open right)
			var pts: Array = []
			for i in 25:
				var tt := float(i) / 24.0
				pts.append(Vector2(14, 126).lerp(Vector2(84, 76), tt) + Vector2(0, sin(tt * PI) * -26.0))
			_polyline(img, pts, 6.0, MID, s)
			_line(img, Vector2(80, 80), Vector2(112, 66), 13.0, BODY, s)  # shaft
			_ellipse(img, Vector2(112, 66), 11, 11, BODY, s)  # hub
			# three curved prongs with pointed tips, opening forward
			_polyline(img, [Vector2(112, 62), Vector2(140, 34), Vector2(168, 30), Vector2(182, 48)], 10.0, BODY, s)
			_poly(img, [Vector2(182, 48), Vector2(164, 44), Vector2(176, 62)], BODY, s)
			_polyline(img, [Vector2(116, 68), Vector2(152, 66), Vector2(178, 76)], 10.0, BODY, s)
			_poly(img, [Vector2(178, 76), Vector2(160, 66), Vector2(162, 86)], BODY, s)
			_polyline(img, [Vector2(112, 72), Vector2(138, 100), Vector2(166, 104), Vector2(180, 90)], 10.0, BODY, s)
			_poly(img, [Vector2(180, 90), Vector2(162, 94), Vector2(174, 76)], BODY, s)
			_ellipse(img, Vector2(112, 66), 5, 5, CYAN, s)
		"smart":
			# reuse pistol silhouette scaled into item canvas via offset draw:
			# draw simplified smart pistol large
			_poly(img, [Vector2(18, 44), Vector2(122, 44), Vector2(128, 62), Vector2(122, 72), Vector2(30, 72), Vector2(18, 58)], BODY, s)
			_rect(img, 122, 49, 62, 18, MID, s)
			_rect(img, 136, 49, 4, 18, DARK, s)
			_rect(img, 162, 49, 4, 18, DARK, s)
			_rect(img, 82, 72, 40, 20, BODY, s)
			_ellipse(img, Vector2(118, 82), 6, 7, CYAN, s)
			_poly(img, [Vector2(28, 72), Vector2(64, 72), Vector2(56, 130), Vector2(24, 128), Vector2(22, 86)], BODY, s)
			_arc(img, Vector2(80, 82), 16.0, 0.1, PI * 0.95, 5.0, BODY, s)
			_rect(img, 34, 32, 36, 10, DARK, s)
			_rect(img, 38, 35, 28, 4, CYAN, s)
			_rect(img, 40, 54, 40, 6, ACCENT, s)
			# lock diamonds
			for c in [Vector2(160, 22), Vector2(186, 44)]:
				_polyline(img, [c + Vector2(0, -11), c + Vector2(11, 0), c + Vector2(0, 11), c + Vector2(-11, 0), c + Vector2(0, -11)], 4.0, ACCENT, s)
		"hmg":
			_rect(img, 34, 44, 86, 30, BODY, s)  # receiver
			_rect(img, 118, 54, 66, 9, BODY, s)  # barrel
			_poly(img, [Vector2(180, 48), Vector2(198, 52), Vector2(198, 66), Vector2(180, 70)], BODY, s)  # brake
			_rect(img, 52, 30, 34, 14, MID, s)  # top cover
			for i in 4:
				_rect(img, 88 + i * 10, 34, 6, 10, ACCENT, s)  # belt
			_poly(img, [Vector2(40, 74), Vector2(78, 74), Vector2(74, 108), Vector2(44, 108)], MID, s)  # ammo box
			_line(img, Vector2(34, 52), Vector2(12, 70), 8.0, BODY, s)  # spade grip
			_line(img, Vector2(34, 66), Vector2(14, 84), 8.0, BODY, s)
			# tripod
			_line(img, Vector2(86, 74), Vector2(52, 134), 9.0, BODY, s)
			_line(img, Vector2(92, 74), Vector2(96, 134), 9.0, BODY, s)
			_line(img, Vector2(98, 74), Vector2(136, 134), 9.0, BODY, s)
			_ellipse(img, Vector2(90, 74), 10, 10, MID, s)
		"shield":
			_poly(img, [Vector2(52, 10), Vector2(148, 10), Vector2(158, 60), Vector2(146, 124), Vector2(100, 136), Vector2(54, 124), Vector2(42, 60)], BODY, s)
			_rect(img, 66, 34, 68, 20, DARK, s)  # viewport
			_rect(img, 70, 38, 60, 12, CYAN, s)
			_line(img, Vector2(66, 66), Vector2(62, 118), 5.0, DARK, s)  # ribs
			_line(img, Vector2(100, 66), Vector2(100, 126), 5.0, DARK, s)
			_line(img, Vector2(134, 66), Vector2(138, 118), 5.0, DARK, s)
			for i in 4:
				_line(img, Vector2(58 + i * 24, 104), Vector2(70 + i * 24, 92), 7.0, ACCENT, s)  # hazard stripe
		"slide_boost":
			# boot sliding with speed lines + booster flame
			_poly(img, [Vector2(58, 62), Vector2(104, 62), Vector2(112, 96), Vector2(150, 108), Vector2(152, 124), Vector2(56, 124)], BODY, s)
			_rect(img, 50, 122, 108, 10, DARK, s)
			for i in 3:
				_line(img, Vector2(8, 72 + i * 22), Vector2(48, 72 + i * 22), 7.0, CYAN, s)
			_poly(img, [Vector2(150, 104), Vector2(190, 116), Vector2(150, 128)], ACCENT, s)
			_ellipse(img, Vector2(82, 52), 16, 18, MID, s)
		"jump_boost":
			# boot launching up with chevrons + flame
			_poly(img, [Vector2(66, 44), Vector2(108, 44), Vector2(116, 76), Vector2(148, 88), Vector2(150, 104), Vector2(64, 104)], BODY, s)
			_rect(img, 58, 102, 98, 10, DARK, s)
			_poly(img, [Vector2(84, 112), Vector2(124, 112), Vector2(104, 140)], ACCENT, s)
			for i in 2:
				_polyline(img, [Vector2(150, 62 - i * 26), Vector2(172, 40 - i * 26), Vector2(194, 62 - i * 26)], 9.0, CYAN, s)
			_ellipse(img, Vector2(88, 34), 15, 17, MID, s)
		"wall_hang":
			# wall panel + hanging pilot silhouette
			_rect(img, 18, 8, 44, 128, MID, s)
			for i in 4:
				_line(img, Vector2(18, 38 + i * 28), Vector2(62, 38 + i * 28), 4.0, DARK, s)
			_ellipse(img, Vector2(112, 38), 17, 19, BODY, s)  # helmet
			_rect(img, 98, 34, 28, 7, CYAN, s)  # visor
			_line(img, Vector2(104, 54), Vector2(66, 34), 13.0, BODY, s)  # arm to wall
			_line(img, Vector2(112, 56), Vector2(118, 96), 17.0, BODY, s)  # torso
			_line(img, Vector2(118, 96), Vector2(98, 130), 12.0, BODY, s)  # legs
			_line(img, Vector2(118, 96), Vector2(142, 124), 12.0, BODY, s)
			_ellipse(img, Vector2(66, 34), 8, 8, ACCENT, s)
		"booster_pack":
			# twin-tank jetpack with forward flame + speed chevrons
			_rect(img, 62, 26, 30, 78, BODY, s)  # left tank
			_rect(img, 102, 26, 30, 78, BODY, s)  # right tank
			_ellipse(img, Vector2(77, 26), 15, 12, MID, s)
			_ellipse(img, Vector2(117, 26), 15, 12, MID, s)
			_rect(img, 70, 44, 54, 12, ACCENT, s)  # chest strap band
			_rect(img, 88, 56, 18, 34, DARK, s)  # center pack
			_ellipse(img, Vector2(97, 72), 7, 7, CYAN, s)  # core light
			_poly(img, [Vector2(66, 104), Vector2(88, 104), Vector2(77, 122)], MID, s)  # nozzles
			_poly(img, [Vector2(106, 104), Vector2(128, 104), Vector2(117, 122)], MID, s)
			_poly(img, [Vector2(68, 122), Vector2(86, 122), Vector2(77, 144)], ACCENT, s)  # flames
			_poly(img, [Vector2(108, 122), Vector2(126, 122), Vector2(117, 144)], ACCENT, s)
			for i in 2:
				_polyline(img, [Vector2(146 + i * 26, 44), Vector2(166 + i * 26, 68), Vector2(146 + i * 26, 92)], 9.0, CYAN, s)
