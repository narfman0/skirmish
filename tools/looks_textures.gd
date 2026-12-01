## Makes the open look's surface textures: tileable albedo and normal maps, drawn from noise
## and simple patterns in code, written to game/looks/textures/ (committed, so the game
## itself never spends time on them). Rerun after changing a recipe:
##   tools/client_godot.sh --headless -s res://tools/looks_textures.gd [-- only=metal,brick]
## Each texture is <name>.png (albedo, RGB) and <name>_n.png (normal map, OpenGL convention:
## green up). Sizes are modest (256 or 512) for phones.
extends SceneTree

const OUT := "res://game/looks/textures/"

var n := 512
var only: Array = []

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("only="):
			only = Array(arg.substr(5).split(","))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var recipes := {
		"ground": [512, _ground], "concrete": [512, _concrete], "metal": [512, _metal],
		"corrugated": [256, _corrugated], "grate": [256, _grate], "planks": [256, _planks],
		"brick": [512, _brick], "rock": [512, _rock], "foliage": [256, _foliage],
	}
	for name in recipes:
		if not only.is_empty() and not only.has(name):
			continue
		n = int(recipes[name][0])
		var t0 := Time.get_ticks_msec()
		var res: Array = (recipes[name][1] as Callable).call()
		var img: Image = res[0]
		var h: PackedFloat32Array = res[1]
		img.save_png(OUT + name + ".png")
		_normal_map(h, float(res[2]) if res.size() > 2 else 4.0).save_png(OUT + name + "_n.png")
		print("%s: %dx%d in %d ms" % [name, n, n, Time.get_ticks_msec() - t0])
	quit(0)

# ── Helpers ──────────────────────────────────────────────────────────────────

## Seamless noise in 0..1, n*n values.
func noise(seed: int, freq: float, octaves: int = 4, type: int = FastNoiseLite.TYPE_SIMPLEX_SMOOTH, cell_ret: int = -1) -> PackedFloat32Array:
	var fn := FastNoiseLite.new()
	fn.seed = seed
	fn.noise_type = type
	fn.frequency = freq
	fn.fractal_type = FastNoiseLite.FRACTAL_FBM if octaves > 1 else FastNoiseLite.FRACTAL_NONE
	fn.fractal_octaves = octaves
	if cell_ret >= 0:
		fn.cellular_return_type = cell_ret
		fn.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	var img := fn.get_seamless_image(n, n, false, false, 0.1, true)
	img.convert(Image.FORMAT_L8)
	var data := img.get_data()
	var out := PackedFloat32Array()
	out.resize(n * n)
	for i in n * n:
		out[i] = data[i] / 255.0
	return out

func blank(v: float = 0.0) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n * n)
	out.fill(v)
	return out

func _img(cols: PackedColorArray) -> Image:
	var data := PackedByteArray()
	data.resize(n * n * 3)
	for i in n * n:
		var c := cols[i]
		data[i * 3] = clampi(int(c.r * 255.0 + 0.5), 0, 255)
		data[i * 3 + 1] = clampi(int(c.g * 255.0 + 0.5), 0, 255)
		data[i * 3 + 2] = clampi(int(c.b * 255.0 + 0.5), 0, 255)
	return Image.create_from_data(n, n, false, Image.FORMAT_RGB8, data)

## A normal map from a height field (wrapping at the edges), `strength` pixels of slope.
func _normal_map(h: PackedFloat32Array, strength: float) -> Image:
	var data := PackedByteArray()
	data.resize(n * n * 3)
	for y in n:
		for x in n:
			var l := h[y * n + (x - 1 + n) % n]
			var r := h[y * n + (x + 1) % n]
			var u := h[((y - 1 + n) % n) * n + x]
			var d := h[((y + 1) % n) * n + x]
			var nv := Vector3((l - r) * strength, (d - u) * strength, 1.0).normalized()
			var i := (y * n + x) * 3
			data[i] = int((nv.x * 0.5 + 0.5) * 255.0)
			data[i + 1] = int((nv.y * 0.5 + 0.5) * 255.0)
			data[i + 2] = int((nv.z * 0.5 + 0.5) * 255.0)
	return Image.create_from_data(n, n, false, Image.FORMAT_RGB8, data)

static func sstep(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

## Thin lines where cellular noise's two nearest cells meet: cracks, 1 on a crack.
func cracks(seed: int, freq: float, width: float, cover: float = 0.5) -> PackedFloat32Array:
	var c := noise(seed, freq, 1, FastNoiseLite.TYPE_CELLULAR, FastNoiseLite.RETURN_DISTANCE2_SUB)
	var wob := noise(seed + 7, freq * 3.0, 2)
	var mask := noise(seed + 3, freq * 0.6, 3)
	var out := blank()
	for i in n * n:
		var m := sstep(1.0 - cover, 1.0 - cover + 0.15, mask[i])
		out[i] = (1.0 - sstep(0.0, width, c[i] + (wob[i] - 0.5) * width * 0.8)) * m
	return out

# ── Recipes: each returns [albedo Image, height field, normal strength] ─────

## The table's ground: packed dirt and broken asphalt, gravel, cracks and oil stains.
func _ground() -> Array:
	var big := noise(11, 0.004, 4)
	var mid := noise(12, 0.02, 4)
	var fine := noise(13, 0.12, 2)
	var grit := noise(14, 0.5, 1, FastNoiseLite.TYPE_VALUE)
	var cr := cracks(15, 0.02, 0.035, 0.4)
	var stain := noise(16, 0.01, 3)
	var cols := PackedColorArray()
	cols.resize(n * n)
	var h := blank()
	var dirt := Color(0.35, 0.33, 0.3)
	var asph := Color(0.3, 0.3, 0.31)
	for i in n * n:
		var asphalt := sstep(0.5, 0.65, big[i] + (mid[i] - 0.5) * 0.3) * 0.8
		var c := dirt.lerp(asph, asphalt)
		c = c * (0.82 + mid[i] * 0.3 + (fine[i] - 0.5) * 0.12)
		var g := grit[i]
		if g > 0.86:
			c = c.lerp(Color(0.62, 0.58, 0.52), (g - 0.86) * 4.0)
		elif g < 0.1:
			c = c * (0.7 + g * 3.0)
		var crack := cr[i] * (0.35 + asphalt * 0.65)
		c = c * (1.0 - crack * 0.4)
		var oil := sstep(0.74, 0.84, stain[i])
		c = c.lerp(Color(0.14, 0.13, 0.13), oil * 0.4)
		cols[i] = c
		h[i] = mid[i] * 0.6 + fine[i] * 0.25 + (g - 0.5) * 0.15 - crack * 0.6 + asphalt * 0.1
	return [_img(cols), h, 3.0]

## Cast concrete: tonal mottling, fine pores, form-tie holes on a grid, water streaks down.
func _concrete() -> Array:
	var mot := noise(21, 0.008, 4)
	var fine := noise(22, 0.15, 2)
	var pores := noise(23, 0.6, 1, FastNoiseLite.TYPE_VALUE)
	var streak := noise(24, 0.03, 3)
	var cr := cracks(25, 0.012, 0.025, 0.3)
	var cols := PackedColorArray()
	cols.resize(n * n)
	var h := blank()
	var base := Color(0.6, 0.58, 0.55)
	for y in n:
		for x in n:
			var i := y * n + x
			var c := base * (0.85 + mot[i] * 0.25 + (fine[i] - 0.5) * 0.08)
			# Streaks: noise stretched down the wall (sampled from a squashed row).
			var s := streak[(y / 8) * n + x]
			c = c * (1.0 - sstep(0.55, 0.75, s) * 0.18)
			var pore := 1.0 if pores[i] > 0.93 else 0.0
			# Form-tie holes every 128 pixels, and the joint lines of the formwork.
			var fx := x % 128
			var fy := y % 128
			var tie := 1.0 if Vector2(fx - 64, fy - 64).length() < 4.5 else 0.0
			var joint := 1.0 if (fy == 0 or fy == 1) else 0.0
			c = c * (1.0 - pore * 0.3 - tie * 0.55 - joint * 0.25 - cr[i] * 0.3)
			cols[i] = c
			h[i] = mot[i] * 0.3 + fine[i] * 0.2 - pore * 0.4 - tie * 1.0 - joint * 0.6 - cr[i] * 0.7
	return [_img(cols), h, 4.0]

## Painted steel plates: panel seams with rivets, worn paint showing rust, rust run down
## from the rivets. Mostly neutral, so a tint can colour it.
func _metal() -> Array:
	var wear := noise(31, 0.02, 5)
	var fine := noise(32, 0.2, 2)
	var rustn := noise(33, 0.05, 3)
	var cols := PackedColorArray()
	cols.resize(n * n)
	var h := blank()
	var paint := Color(0.62, 0.62, 0.6)
	var rust := Color(0.45, 0.24, 0.12)
	var panel := 128
	for y in n:
		for x in n:
			var i := y * n + x
			var px := x % panel
			var py := y % (panel * 2)
			var seam := 1.0 if (px < 2 or py < 2) else 0.0
			var rivet := 0.0
			for rx in [6, panel - 6]:
				for ry in range(6, panel * 2, 20):
					var d := Vector2(px - rx, py - ry).length()
					if d < 3.0:
						rivet = maxf(rivet, 1.0 - d / 3.0)
			# Rust below rivets and seams runs down the plate.
			var run := 0.0
			for rx in [6, panel - 6]:
				if absi(px - rx) < 3:
					run = maxf(run, 0.6 * (1.0 - absf(px - rx) / 3.0))
			var edge := 1.0 - minf(minf(px, panel - px), minf(py, panel * 2 - py)) / 14.0
			var chip := sstep(0.7, 0.76, wear[i] + (fine[i] - 0.5) * 0.25 + clampf(edge, 0.0, 1.0) * 0.18)
			var r := clampf(chip + run * rustn[i] * 0.7 + sstep(0.78, 0.92, rustn[i]) * 0.3, 0.0, 1.0)
			var c := paint * (0.9 + fine[i] * 0.15)
			c = c.lerp(rust * (0.8 + rustn[i] * 0.4), r)
			c = c * (1.0 - seam * 0.55) * (1.0 + rivet * 0.25)
			cols[i] = c
			h[i] = -seam * 0.8 + rivet * 0.9 - chip * 0.15 + fine[i] * 0.05
	return [_img(cols), h, 5.0]

## Corrugated container wall: vertical ridges, dents, rust patches and scrapes.
func _corrugated() -> Array:
	var wear := noise(41, 0.03, 4)
	var dent := noise(42, 0.015, 3)
	var cols := PackedColorArray()
	cols.resize(n * n)
	var h := blank()
	for y in n:
		for x in n:
			var i := y * n + x
			var ridge := sin(float(x) / n * TAU * 8.0)
			var shade := 0.78 + 0.22 * ridge
			var r := sstep(0.68, 0.8, wear[i]) * 0.8
			var c := Color(0.7, 0.7, 0.7) * shade
			c = c.lerp(Color(0.38, 0.2, 0.1) * shade, r)
			c = c * (0.9 + dent[i] * 0.2)
			cols[i] = c
			h[i] = ridge * 0.5 + (dent[i] - 0.5) * 0.3
	return [_img(cols), h, 6.0]

## Steel grating on a deck: diamond-plate tread with drainage slots, worn bright on the
## raised diamonds.
func _grate() -> Array:
	var wear := noise(51, 0.05, 3)
	var cols := PackedColorArray()
	cols.resize(n * n)
	var h := blank()
	for y in n:
		for x in n:
			var i := y * n + x
			var cx := x % 32
			var cy := y % 32
			var alt := ((x / 32) + (y / 32)) % 2 == 0
			var dx := float(cx - 16)
			var dy := float(cy - 16)
			var a := (dx + dy) * 0.7071 if alt else (dx - dy) * 0.7071
			var b := (dx - dy) * 0.7071 if alt else (dx + dy) * 0.7071
			var diamond := 1.0 if (absf(a) < 9.0 and absf(b) < 2.2) else 0.0
			var slot := 1.0 if (absi(cx - 16) < 2 and cy > 3 and cy < 29 and not alt) else 0.0
			var c := Color(0.42, 0.43, 0.44) * (0.9 + wear[i] * 0.2)
			c = c.lerp(Color(0.6, 0.6, 0.6), diamond * 0.6)
			c = c.lerp(Color(0.36, 0.22, 0.14), sstep(0.65, 0.8, wear[i]) * 0.6)
			c = c * (1.0 - slot * 0.85)
			cols[i] = c
			h[i] = diamond * 0.6 - slot * 1.0
	return [_img(cols), h, 5.0]

## Weathered planks: grain along them, gaps between, nail heads, greyed by the sun.
func _planks() -> Array:
	var grain := noise(61, 0.01, 3)
	var fine := noise(62, 0.3, 2)
	var cols := PackedColorArray()
	cols.resize(n * n)
	var h := blank()
	var board := 32
	for y in n:
		for x in n:
			var i := y * n + x
			var bi := y / board
			var by := y % board
			var shift := (bi * 97) % n
			var g := grain[(bi * board + (by / 4)) % n * n + (x + shift) % n]
			var line := 0.5 + 0.5 * sin((float(by) + g * 30.0) * 0.9)
			var gap := 1.0 if by < 2 else 0.0
			var endj := 1.0 if ((x + shift) % 128) < 2 else 0.0
			var nail := 0.0
			for ny in [7, board - 7]:
				var d := Vector2(((x + shift) % 128) - 6, by - ny).length()
				if d < 2.2:
					nail = 1.0
			var tone := 0.85 + float((bi * 37) % 5) * 0.05
			var c := Color(0.5, 0.4, 0.3).lerp(Color(0.55, 0.52, 0.48), 0.45) * tone
			c = c * (0.85 + line * 0.15 + (fine[i] - 0.5) * 0.1)
			c = c * (1.0 - gap * 0.7 - endj * 0.6)
			c = c.lerp(Color(0.2, 0.2, 0.22), nail * 0.8)
			cols[i] = c
			h[i] = line * 0.15 - gap * 1.0 - endj * 0.8 + nail * 0.3
	return [_img(cols), h, 4.0]

## Old brick in running bond, mortar joints, soot and some pale bricks.
func _brick() -> Array:
	var soot := noise(71, 0.01, 4)
	var fine := noise(72, 0.2, 2)
	var chip := noise(73, 0.08, 2)
	var cols := PackedColorArray()
	cols.resize(n * n)
	var h := blank()
	var bw := 64
	var bh := 32
	for y in n:
		for x in n:
			var i := y * n + x
			var row := y / bh
			var off := (bw / 2) if row % 2 == 1 else 0
			var bx := (x + off) % bw
			var by := y % bh
			var brick_id := row * 31 + (x + off) / bw * 7
			var mort := 1.0 if (bx < 3 or by < 3) else 0.0
			var t := float(brick_id * 7919 % 100) / 100.0
			var c := Color(0.55, 0.3, 0.22).lerp(Color(0.66, 0.42, 0.3), t)
			if brick_id % 11 == 0:
				c = Color(0.68, 0.62, 0.52)
			c = c * (0.85 + fine[i] * 0.2)
			var chipped := sstep(0.72, 0.78, chip[i]) * (1.0 - mort)
			c = c.lerp(Color(0.6, 0.55, 0.5), chipped * 0.5)
			c = c.lerp(Color(0.62, 0.6, 0.56) * (0.85 + fine[i] * 0.2), mort)
			c = c * (1.0 - sstep(0.6, 0.9, soot[i]) * 0.45)
			cols[i] = c
			h[i] = (1.0 - mort) * 0.8 - chipped * 0.3 + fine[i] * 0.1
	return [_img(cols), h, 4.0]

## Rock: layered strata, cracks, lichen in the hollows.
func _rock() -> Array:
	var big := noise(81, 0.01, 5)
	var fine := noise(82, 0.08, 3)
	var cr := cracks(83, 0.015, 0.04, 0.35)
	var cols := PackedColorArray()
	cols.resize(n * n)
	var h := blank()
	for y in n:
		for x in n:
			var i := y * n + x
			var strata := 0.5 + 0.5 * sin((float(y) + big[i] * 120.0) * 0.12)
			var c := Color(0.5, 0.45, 0.4).lerp(Color(0.62, 0.56, 0.48), strata * 0.6 + fine[i] * 0.4)
			c = c * (0.8 + big[i] * 0.3)
			c = c * (1.0 - cr[i] * 0.55)
			var lichen := sstep(0.62, 0.72, fine[i]) * (1.0 - strata) * 0.5
			c = c.lerp(Color(0.45, 0.48, 0.3), lichen)
			cols[i] = c
			h[i] = strata * 0.35 + big[i] * 0.4 + fine[i] * 0.2 - cr[i] * 0.8
	return [_img(cols), h, 4.0]

## Foliage: clumps of leaves, light on top and dark in between.
func _foliage() -> Array:
	var cl := noise(91, 0.06, 1, FastNoiseLite.TYPE_CELLULAR, FastNoiseLite.RETURN_DISTANCE)
	var fine := noise(92, 0.25, 3)
	var tone := noise(93, 0.02, 2)
	var cols := PackedColorArray()
	cols.resize(n * n)
	var h := blank()
	for i in n * n:
		var bump := 1.0 - clampf(cl[i], 0.0, 1.0)
		var c := Color(0.2, 0.3, 0.14).lerp(Color(0.4, 0.5, 0.22), bump * 0.7 + fine[i] * 0.3)
		c = c.lerp(Color(0.38, 0.33, 0.18), tone[i] * 0.35)
		c = c * (0.65 + bump * 0.45)
		cols[i] = c
		h[i] = bump * 0.8 + fine[i] * 0.3
	return [_img(cols), h, 3.0]
