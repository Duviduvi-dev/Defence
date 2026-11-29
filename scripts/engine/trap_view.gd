class_name TrapView
extends Node2D
## Tegner alle fellene (plassholdere med animasjon) og forhåndsvisningen når man bygger en felle.
## Bare fellene som synes tegnes, og alt går i ett _draw per bilde (ingen node per felle).
## Spikes som spretter opp, lem som åpnes, mace som svinger, flammer, nett, vippebrett som slår, kjever som lukkes.
## Utslitt = grå med kryss (knust av tung fiende = mørkere), slitasje = liten strek under fella.

const TILE := float(Terrain.TILE)
const WOOD := Color(0.36, 0.26, 0.16)
const WOOD_L := Color(0.55, 0.41, 0.24)
const IRON := Color(0.3, 0.31, 0.34)
const IRON_L := Color(0.62, 0.64, 0.68)
const DARK := Color(0.04, 0.03, 0.03)
const FIRE_O := Color(1.0, 0.5, 0.1)
const FIRE_Y := Color(1.0, 0.86, 0.35)

var traps: Traps
var t: Terrain
var _time := 0.0


func setup(tr: Traps) -> void:
	traps = tr
	t = tr.t


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	if traps == null:
		return
	var inv := get_viewport().get_canvas_transform().affine_inverse()
	var view := inv * get_viewport_rect()
	view = view.grow(TILE * 6.0)
	for i in traps.n_hi:
		if traps.tr_alive[i] == 0:
			continue
		var c := traps.tr_cell[i]
		var p := Vector2(c % t.gw, c / t.gw) * TILE
		if not view.has_point(p):
			continue
		var d := traps.tr_def[i]
		match traps.d_beh[d]:
			Traps.B_SPIKES:
				_spikes(i, p)
			Traps.B_PIT:
				_pit(i, p)
			Traps.B_TAR:
				_tar(i, p)
			Traps.B_FIRE:
				_fire(i, p)
			Traps.B_NET:
				_net(i, p)
			Traps.B_BOARD:
				_board(i, p)
			Traps.B_BEAR:
				_bear(i, p)
			Traps.B_MACE:
				_mace(i)
			Traps.B_SLITS:
				_slits(i)
		_wear_marks(i, p)


func _phase(i: int) -> float:
	var a := traps.tr_anim[i]
	if a < 0.0:
		return -1.0
	return clampf(a / Traps.ANIM_TIME[traps.d_beh[traps.tr_def[i]]], 0.0, 1.0)


func _sz(i: int) -> float:
	return traps.d_size[traps.tr_def[i]] * TILE


# --- Hver felletype ---------------------------------------------------------------

func _spikes(i: int, p: Vector2) -> void:
	var s := _sz(i)
	draw_rect(Rect2(p + Vector2(2, 2), Vector2(s - 4, s - 4)), WOOD)
	draw_rect(Rect2(p + Vector2(2, 2), Vector2(s - 4, s - 4)), WOOD.darkened(0.4), false, 1.0)
	var ph := _phase(i)
	var up := 0.0 if ph < 0.0 else (minf(ph * 5.0, 1.0) * (1.0 - maxf(ph - 0.6, 0.0) / 0.4))
	for gy in 3:
		for gx in 3:
			var q := p + Vector2(5.5 + gx * 6.5, 5.5 + gy * 6.5) * (s / TILE)
			if up > 0.05:
				var h := 4.5 * up
				draw_colored_polygon(PackedVector2Array([q + Vector2(-2.2, 1.5), q + Vector2(2.2, 1.5), q + Vector2(0, -h)]), IRON_L)
			else:
				draw_circle(q, 1.3, DARK)


func _pit(i: int, p: Vector2) -> void:
	var s := _sz(i)
	var r := Rect2(p + Vector2(1.5, 1.5), Vector2(s - 3, s - 3))
	if traps.tr_state[i] > 0.0:
		draw_rect(r, DARK)
		draw_rect(r.grow(-3.0), Color(0, 0, 0))
		# Lemmene henger ned på hver side
		var ph := _phase(i)
		var open := 1.0 if ph < 0.0 else ph
		var w := (s * 0.5 - 2.0) * (1.0 - open) + 2.0
		draw_rect(Rect2(r.position, Vector2(w, r.size.y)), WOOD_L)
		draw_rect(Rect2(Vector2(r.end.x - w, r.position.y), Vector2(w, r.size.y)), WOOD_L)
	else:
		draw_rect(r, WOOD)
		draw_line(r.position + Vector2(r.size.x * 0.5, 0), r.position + Vector2(r.size.x * 0.5, r.size.y), WOOD.darkened(0.5), 1.0)
		draw_line(r.position + Vector2(0, r.size.y * 0.33), r.end - Vector2(0, r.size.y * 0.67), WOOD.darkened(0.3), 1.0)
		draw_line(r.position + Vector2(0, r.size.y * 0.66), r.end - Vector2(0, r.size.y * 0.34), WOOD.darkened(0.3), 1.0)
		draw_rect(r, WOOD.darkened(0.5), false, 1.0)


func _tar(i: int, p: Vector2) -> void:
	var s := _sz(i)
	var c := p + Vector2(s, s) * 0.5
	var dry := traps.tr_wear[i] <= 0.0
	var col := Color(0.28, 0.26, 0.23) if dry else Color(0.07, 0.055, 0.045)
	draw_circle(c, s * 0.42, col)
	draw_circle(c + Vector2(-s * 0.2, -s * 0.12), s * 0.26, col)
	draw_circle(c + Vector2(s * 0.18, s * 0.17), s * 0.25, col)
	if not dry:
		draw_circle(c + Vector2(-s * 0.14, -s * 0.16), s * 0.07, Color(0.35, 0.33, 0.3, 0.7))
	if traps.tr_state[i] > 0.0:
		# Brenner: flammer som blafrer
		for k in 9:
			var a := k * 2.399 + i
			var rr := s * (0.1 + 0.3 * fmod(k * 0.37, 1.0))
			var q := c + Vector2(cos(a), sin(a)) * rr
			var f := 0.55 + 0.45 * sin(_time * 9.0 + k * 1.7 + i)
			draw_circle(q, 3.0 + 3.5 * f, FIRE_O * Color(1, 1, 1, 0.75))
			draw_circle(q + Vector2(0, -1.5), 1.5 + 2.0 * f, FIRE_Y)


func _fire(i: int, p: Vector2) -> void:
	var s := _sz(i)
	var r := Rect2(p + Vector2(2, 2), Vector2(s - 4, s - 4))
	draw_rect(r, IRON)
	var is_ready := traps.tr_cool[i] <= 0.0 and traps.tr_wear[i] > 0.0
	draw_circle(r.get_center(), s * 0.22, Color(0.9, 0.25, 0.05, 0.75) if is_ready else Color(0.3, 0.12, 0.05))
	for k in 4:
		var x := r.position.x + 3.0 + k * (r.size.x - 6.0) / 3.0
		draw_line(Vector2(x, r.position.y + 1), Vector2(x, r.end.y - 1), IRON_L.darkened(0.3), 1.5)
	var ph := _phase(i)
	if ph >= 0.0:
		var d := traps.tr_def[i]
		var rad := (traps._val(d, "radius", 1.0) + (1.0 if traps.d_branch[d] == 1 else 0.0)) * TILE
		var a := 1.0 - ph
		draw_circle(r.get_center(), rad * (0.4 + 0.6 * ph), Color(1.0, 0.45, 0.08, 0.55 * a))
		draw_circle(r.get_center(), rad * (0.25 + 0.4 * ph), Color(1.0, 0.85, 0.35, 0.7 * a))


func _net(i: int, p: Vector2) -> void:
	var s := _sz(i)
	var c := p + Vector2(s, s) * 0.5
	var d := traps.tr_def[i]
	if traps.tr_state[i] > 0.0:
		var r := traps._val(d, "radius", 1.5) * TILE * (1.5 if traps.d_branch[d] == 2 else 1.0)
		var ph := _phase(i)
		if ph >= 0.0:
			r *= 0.3 + 0.7 * ph
		var col := Color(0.82, 0.74, 0.52, 0.85)
		draw_arc(c, r, 0.0, TAU, 32, col, 1.5)
		for k in range(-3, 4):
			var y := r * k / 4.0
			var hw := sqrt(maxf(r * r - y * y, 0.0))
			draw_line(c + Vector2(-hw, y), c + Vector2(hw, y), col, 1.0)
			draw_line(c + Vector2(y, -hw), c + Vector2(y, hw), col, 1.0)
	else:
		# Sammenrullet nett i et hjørne, tau rundt kanten
		draw_rect(Rect2(p + Vector2(3, 3), Vector2(s - 6, s - 6)), Color(0.5, 0.44, 0.3, 0.35), false, 1.0)
		var dim := 1.0 if traps.tr_cool[i] <= 0.0 else 0.5
		draw_circle(c, 6.0, Color(0.6, 0.52, 0.34) * Color(dim, dim, dim))
		draw_arc(c, 6.0, 0.0, TAU, 12, Color(0.35, 0.3, 0.2), 1.5)
		draw_line(c + Vector2(-4, -4), c + Vector2(4, 4), Color(0.35, 0.3, 0.2), 1.0)
		draw_line(c + Vector2(-4, 4), c + Vector2(4, -4), Color(0.35, 0.3, 0.2), 1.0)


func _board(i: int, p: Vector2) -> void:
	var s := _sz(i)
	var c := p + Vector2(s, s) * 0.5
	var dirv := Vector2(Terrain.DX[traps.tr_dir[i]], Terrain.DY[traps.tr_dir[i]])
	var side := Vector2(-dirv.y, dirv.x)
	var ph := _phase(i)
	# Brettet: ligger flatt; når det slår, reiser det seg rundt hengselen (kortere sett ovenfra) og faller tilbake
	var lift := 0.0 if ph < 0.0 else sin(ph * PI)
	var hinge := c - dirv * (s * 0.5 - 3.0)
	var length := (s - 6.0) * (1.0 - 0.75 * lift)
	var half_w := s * 0.5 - 3.0
	var a := hinge + side * half_w
	var b := hinge - side * half_w
	var col := WOOD_L.lightened(0.3 * lift)
	draw_colored_polygon(PackedVector2Array([a, b, b + dirv * length, a + dirv * length]), col)
	draw_line(a, b, IRON, 2.0)
	# Pil i kasteretningen
	var tip := c + dirv * 7.0
	draw_colored_polygon(PackedVector2Array([tip, tip - dirv * 5.0 + side * 3.5, tip - dirv * 5.0 - side * 3.5]), WOOD.darkened(0.4))
	draw_line(c - dirv * 5.0, tip - dirv * 3.0, WOOD.darkened(0.4), 1.5)


func _bear(i: int, p: Vector2) -> void:
	var s := _sz(i)
	var c := p + Vector2(s, s) * 0.5
	var closed := traps.tr_state[i] > 0.0
	draw_circle(c, 2.5, IRON)
	var teeth := 10
	if closed:
		var pts := PackedVector2Array()
		for k in teeth + 1:
			var a := TAU * k / teeth
			pts.append(c + Vector2(cos(a), sin(a)) * (4.5 if k % 2 == 0 else 6.0))
		draw_polyline(pts, IRON_L, 2.0)
		draw_circle(c, 2.0, Color(0.7, 0.05, 0.05))
	else:
		for half in 2:
			var off := Vector2(-3.0 if half == 0 else 3.0, 0)
			var pts := PackedVector2Array()
			for k in teeth / 2 + 1:
				var a := PI * 0.5 + PI * k / (teeth / 2) + (0.0 if half == 0 else PI)
				pts.append(c + off + Vector2(cos(a), sin(a)) * (7.0 if k % 2 == 0 else 5.0))
			draw_polyline(pts, IRON_L, 1.5)
		draw_arc(c, 9.0, 0.0, TAU, 16, IRON, 1.0)


func _mace(i: int) -> void:
	var d := traps.tr_def[i]
	var pv := traps.pivot(i)
	var out := traps.wall_dir(i)
	var side := Vector2(-out.y, out.x)
	draw_rect(Rect2(pv - Vector2(3, 3), Vector2(6, 6)), IRON)
	var ph := _phase(i)
	var ball := pv + out * 7.0
	if ph >= 0.0:
		var reach := traps._val(d, "reach", 3.0) * TILE
		var ang := lerpf(-PI * 0.5, PI * 0.5, ph)
		var arm := out.rotated(ang)
		ball = pv + arm * reach * sin(ph * PI * 0.9 + 0.15)
		draw_arc(pv, reach * 0.95, out.angle() - PI * 0.5, out.angle() + ang, 16, Color(1, 1, 1, 0.25 * (1.0 - ph)), 4.0)
	else:
		ball += side * sin(_time * 2.0 + i) * 1.5
	draw_line(pv, ball, Color(0.5, 0.5, 0.52), 1.5)
	for k in 4:
		var a := TAU * k / 4 + 0.4
		draw_line(ball, ball + Vector2(cos(a), sin(a)) * 7.5, IRON_L, 1.5)
	draw_circle(ball, 5.0, Color(0.2, 0.2, 0.22))
	draw_circle(ball + Vector2(-1.5, -1.5), 1.5, IRON_L)


func _slits(i: int) -> void:
	var pv := traps.pivot(i)
	var out := traps.wall_dir(i)
	var side := Vector2(-out.y, out.x)
	for k in 3:
		var q := pv + side * (k - 1) * 6.5 - out * 1.0
		draw_line(q - out * 4.0, q, DARK, 2.5)
	var ph := _phase(i)
	if ph >= 0.0:
		var a := 1.0 - ph
		var fire := traps.d_branch[traps.tr_def[i]] == 1
		var col := (FIRE_O if fire else Color(1.0, 0.95, 0.7)) * Color(1, 1, 1, a)
		var tip := pv.lerp(traps.tr_aim[i], minf(ph * 3.0, 1.0))
		draw_line(pv, tip, col, 2.0)
		draw_circle(tip, 2.0, col)


# Slitasje-strek, og kryss over en utslitt felle.
func _wear_marks(i: int, p: Vector2) -> void:
	var d := traps.tr_def[i]
	var w := traps.tr_wear[i] / traps.d_wear[d]
	var s := _sz(i)
	var base := p
	if traps.d_wall[d] == 1:
		base = traps.pivot(i) - Vector2(TILE, TILE) * 0.5 + traps.wall_dir(i) * 6.0
		s = TILE
	if w <= 0.0:
		var col := Color(0.15, 0.15, 0.15, 0.85) if traps.tr_smashed[i] == 1 else Color(0.55, 0.55, 0.55, 0.8)
		draw_rect(Rect2(base + Vector2(2, 2), Vector2(s - 4, s - 4)), Color(0.2, 0.2, 0.2, 0.45))
		draw_line(base + Vector2(4, 4), base + Vector2(s - 4, s - 4), col, 2.5)
		draw_line(base + Vector2(s - 4, 4), base + Vector2(4, s - 4), col, 2.5)
	elif w < 0.75:
		var bw := s - 6.0
		draw_rect(Rect2(base + Vector2(3, s - 3.5), Vector2(bw, 2.5)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(base + Vector2(3, s - 3.5), Vector2(bw * w, 2.5)), Color(1.0 - w, 0.25 + 0.65 * w, 0.2))


# --- Forhåndsvisning ------------------------------------------------------------------

## Tegner fotavtrykket (grønt = kan bygges, rødt = nei) og området fella treffer, på ci (overlegget).
## c = øvre venstre rute (gulv) / murruten (mur), dirn = ønsket retning.
func draw_preview(ci: CanvasItem, d: int, c: int, dirn: int) -> void:
	if d < 0 or d >= traps.def_count or c < 0 or c >= t.cells:
		return
	var ok_col := Color(0.4, 1.0, 0.5, 0.4)
	var bad_col := Color(1.0, 0.3, 0.25, 0.45)
	var area_col := Color(1.0, 0.95, 0.6, 0.75)
	var got := traps.can_build(d, c, dirn)
	var size := traps.d_size[d]
	var p := Vector2(c % t.gw, c / t.gw) * TILE
	if traps.d_wall[d] == 1:
		ci.draw_rect(Rect2(p, Vector2(TILE, TILE)), ok_col if got >= 0 else bad_col)
		if got < 0:
			return
		var out := Vector2(Terrain.DX[got], Terrain.DY[got])
		var pv := t.cell_center(c) + out * TILE * 0.5
		if traps.d_beh[d] == Traps.B_MACE:
			var r := traps._val(d, "reach", 3.0) * TILE
			ci.draw_arc(pv, r, out.angle() - PI * 0.5, out.angle() + PI * 0.5, 24, area_col, 2.0)
			ci.draw_line(pv + Vector2(-out.y, out.x) * r, pv - Vector2(-out.y, out.x) * r, area_col, 1.0)
			ci.draw_line(pv, pv + out * r, area_col, 1.0)
		else:
			var ln := traps.slit_length_at(c, got, int(traps._val(d, "range", 8.0)))
			var side := Vector2(out.y, out.x).abs() * TILE * 0.5
			var a := pv - side
			var b := pv + out * ln + side
			ci.draw_rect(Rect2(a, Vector2.ZERO).expand(b), area_col, false, 2.0)
		return
	var r2 := Rect2(p, Vector2(size, size) * TILE)
	ci.draw_rect(r2, ok_col if got >= 0 else bad_col)
	var cen := r2.get_center()
	match traps.d_beh[d]:
		Traps.B_FIRE:
			var rad := (traps._val(d, "radius", 1.0) + (1.0 if traps.d_branch[d] == 1 else 0.0)) * TILE
			ci.draw_arc(cen, rad, 0.0, TAU, 32, area_col, 2.0)
		Traps.B_NET:
			var rad := traps._val(d, "radius", 1.5) * TILE * (1.5 if traps.d_branch[d] == 2 else 1.0)
			ci.draw_arc(cen, rad, 0.0, TAU, 32, area_col, 2.0)
		Traps.B_BOARD:
			var dv := Vector2(Terrain.DX[dirn], Terrain.DY[dirn])
			var dist := traps._val(d, "throw_dist", 3.0) * TILE * (1.5 if traps.d_branch[d] == 1 else 1.0)
			var end := cen + dv * dist
			ci.draw_line(cen, end, area_col, 2.0)
			ci.draw_circle(end, 4.0, area_col)
			ci.draw_rect(Rect2(end - Vector2(TILE, TILE) * 0.5, Vector2(TILE, TILE)), area_col, false, 1.0)
		_:
			ci.draw_rect(r2, area_col, false, 2.0)
