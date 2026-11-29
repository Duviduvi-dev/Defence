class_name BattleSim
extends RefCounted
## Selve slaget: kartruter, bygninger, veikart, alle soldater og fiender, tårn og piler.
## Ingen noder her. Alt ligger i store tabeller, så tusenvis av enheter går fort.
## battle.gd styrer faser, kamera og knapper, og kaller step() hvert bilde.

@warning_ignore_start("integer_division")

const TILE := 24.0            # én byggerute i piksler
const HASH_CELL := 32.0       # rute for "hvem er i nærheten"-oppslag
const MAX_UNITS := 12000
const MAX_REGIMENTS := 24
const PR_MAX := 6000
const PR_SPEED := 460.0
const TICK_GROUPS := 2        # hver enhet tenker 30 ganger i sekundet (halve hæren per bilde)
const RETARGET_SLICES := 8
const SEP_SLICES := 4
const REACH := 7.0            # så nær må en fiende stå for å slå på en mur
const NEAR_TILES := 3         # soldaten er "framme" når den er så mange ruter fra målet
const SLOT_SPACING := 7.0
const HP_PER_COST := 8.0      # sterke murer gjør veien gjennom dem "lengre" for horden
const FLOW_DELAY := 0.4       # minste tid mellom hver gang veikartet bygges på nytt
const INF_D := 1 << 29
const LOWER_BUDGET := 800  # så mange ruter oppdateres per bilde etter et murbrudd

const TEAM_DEF := 0
const TEAM_HORDE := 1

const U_SPEAR := 0
const U_ARCHER := 1
const U_HUSK := 2
const U_RUNNER := 3

const T_EMPTY := 0
const T_ROCK := 1
const T_PALISADE := 2
const T_GATE := 3
const T_TOWER := 4
const T_KEEP := 5

const BUILD := {
	T_PALISADE: {"label": "Palisade", "cost": 5, "hp": 160.0},
	T_GATE: {"label": "Gate", "cost": 20, "hp": 260.0},
	T_TOWER: {"label": "Archer tower", "cost": 60, "hp": 240.0},
}
const REGIMENTS := {
	"spear": {"label": "Levy spears", "unit": U_SPEAR, "size": 40, "cost": 100},
	"archer": {"label": "Archers", "unit": U_ARCHER, "size": 30, "cost": 120},
}
const TOWER_RANGE := 190.0
const TOWER_COOL := 0.4
const TOWER_DMG := 7.0
const KEEP_RANGE := 220.0
const KEEP_COOL := 0.45
const KEEP_DMG := 6.0

# Verdier per enhetstype: [levy spears, archers, husks, runners]
var u_team := PackedInt32Array([TEAM_DEF, TEAM_DEF, TEAM_HORDE, TEAM_HORDE])
var u_hp := PackedFloat32Array([26.0, 10.0, 14.0, 6.0])
var u_dmg := PackedFloat32Array([4.0, 3.0, 3.0, 2.0])
var u_speed := PackedFloat32Array([50.0, 46.0, 34.0, 72.0])
var u_range := PackedFloat32Array([9.0, 160.0, 7.0, 7.0])
var u_aggro := PackedFloat32Array([56.0, 160.0, 30.0, 14.0])
var u_cool := PackedFloat32Array([0.9, 1.3, 1.0, 0.7])
var u_size := PackedFloat32Array([4.5, 3.6, 4.6, 3.6])
var u_reward := PackedInt32Array([0, 0, 1, 1])
var u_color: Array[Color] = [
	Color(0.95, 0.62, 0.3), Color(1.0, 0.86, 0.45), Color(0.58, 0.52, 0.8), Color(0.45, 0.82, 0.95),
]

## Ett regiment: en blokk soldater som får ordre sammen.
class Regiment:
	var def_id := ""
	var label := ""
	var unit_kind := 0
	var units := PackedInt32Array()
	var goal := Vector2.ZERO
	var facing := Vector2.RIGHT
	var center := Vector2.ZERO
	var alive := 0
	var flow_dirty := true

# --- Kartet ---
var gw := 0
var gh := 0
var cells := 0
var world_size := Vector2.ZERO
var tile := PackedByteArray()
var thp := PackedFloat32Array()
var topen := PackedByteArray()
var no_build := PackedByteArray()
var keep_rect := Rect2i()
var keep_cells := PackedInt32Array()
var keep_hp := 0.0
var keep_max := 0.0
var keep_fallen := false
var keep_center := Vector2.ZERO
var spawns: Array[Dictionary] = []
var struct_version := 0       # øker når bygninger kommer eller forsvinner
var hp_version := 0           # øker når en bygning eller borgen tar skade

# --- Veikart for horden (vektet: murer koster etter hvor sterke de er) ---
var hdist := PackedInt32Array()
var hnext := PackedInt32Array()     # -2 = ikke regnet ut ennå
var hdir := PackedVector2Array()    # myk gåretning per rute (gjelder når hnext er regnet ut)
var horde_flow_dirty := false
var _flow_timer := 0.0
var _lq := PackedInt32Array()       # ruter som venter på å spre en kortere avstand
var _lq_head := 0

# --- Veikart per regiment (vanlig BFS fra regimentets mål) ---
var rdist := PackedInt32Array()
var rnext := PackedInt32Array()
var regiments: Array = []

# --- Enhetene ---
var n_hi := 0
var pos := PackedVector2Array()
var slot := PackedVector2Array()
var sep := PackedVector2Array()
var hp := PackedFloat32Array()
var cool := PackedFloat32Array()
var kind := PackedInt32Array()
var ureg := PackedInt32Array()
var target := PackedInt32Array()
var usel := PackedByteArray()
var _free := PackedInt32Array()
var horde_alive := 0
var ubuf := PackedFloat32Array()    # 12 tall per enhet til MultiMesh: 8 plassering + 4 farge

# --- Nærhetsrutenett: ett for horden (a) og ett for forsvarerne (d) ---
var _hw := 0
var _hh := 0
var _ucell := PackedInt32Array()
var _a_count := PackedInt32Array()
var _d_count := PackedInt32Array()
var _a_start := PackedInt32Array()
var _d_start := PackedInt32Array()
var _a_items := PackedInt32Array()
var _d_items := PackedInt32Array()

# --- Tårn ---
var tw_cells := PackedInt32Array()
var _tw_cool := PackedFloat32Array()
var _tw_tgt := PackedInt32Array()
var _towers_dirty := true
var _keep_cool := 0.0
var _keep_tgt := -1

# --- Piler ---
var pr_count := 0
var _pr_from := PackedVector2Array()
var _pr_to := PackedVector2Array()
var _pr_tgt := PackedInt32Array()
var _pr_t := PackedFloat32Array()
var _pr_dur := PackedFloat32Array()
var _pr_dmg := PackedFloat32Array()
var pbuf := PackedFloat32Array()

# --- Tellere ---
var frame := 0
var kills := 0
var losses := 0
var silver_earned := 0
var time := 0.0
var full_rebuilds := 0       # til testen: hvor mange ganger hele veikartet er bygget
var flow_ms := 0.0

var _dx8 := PackedInt32Array([1, -1, 0, 0, 1, 1, -1, -1])
var _dy8 := PackedInt32Array([0, 0, 1, -1, 1, -1, 1, -1])


func _init(map: Dictionary) -> void:
	var sz: Array = map.get("size", [160, 100])
	gw = int(sz[0])
	gh = int(sz[1])
	cells = gw * gh
	world_size = Vector2(gw * TILE, gh * TILE)
	tile.resize(cells)
	tile.fill(T_EMPTY)
	thp.resize(cells)
	thp.fill(0.0)
	topen.resize(cells)
	topen.fill(0)
	no_build.resize(cells)
	no_build.fill(0)
	for r in map.get("rocks", []):
		var ra: Array = r
		_fill_rect(Rect2i(int(ra[0]), int(ra[1]), int(ra[2]), int(ra[3])), T_ROCK)
	var kr: Array = map.get("keep", [10, 45, 5, 8])
	keep_rect = Rect2i(int(kr[0]), int(kr[1]), int(kr[2]), int(kr[3]))
	_fill_rect(keep_rect, T_KEEP)
	for y in range(keep_rect.position.y, keep_rect.end.y):
		for x in range(keep_rect.position.x, keep_rect.end.x):
			keep_cells.append(y * gw + x)
	keep_max = float(map.get("keep_hp", 2000))
	keep_hp = keep_max
	keep_center = (Vector2(keep_rect.position) + Vector2(keep_rect.size) * 0.5) * TILE
	for s in map.get("spawns", []):
		var sd: Dictionary = s
		var at: Array = sd.get("at", [gw - 1, int(gh * 0.5)])
		var sc := Vector2i(clampi(int(at[0]), 0, gw - 1), clampi(int(at[1]), 0, gh - 1))
		spawns.append({"cell": sc, "from": int(sd.get("from_night", 1))})
		# Ingen bygging rett ved stedene der horden kommer inn
		for y in range(maxi(sc.y - 7, 0), mini(sc.y + 8, gh)):
			for x in range(maxi(sc.x - 7, 0), mini(sc.x + 8, gw)):
				no_build[y * gw + x] = 1

	_hw = int(ceil(world_size.x / HASH_CELL))
	_hh = int(ceil(world_size.y / HASH_CELL))
	var hc := _hw * _hh
	_a_count.resize(hc)
	_d_count.resize(hc)
	_a_start.resize(hc + 1)
	_d_start.resize(hc + 1)
	_a_items.resize(MAX_UNITS)
	_d_items.resize(MAX_UNITS)

	pos.resize(MAX_UNITS)
	slot.resize(MAX_UNITS)
	sep.resize(MAX_UNITS)
	hp.resize(MAX_UNITS)
	hp.fill(0.0)
	cool.resize(MAX_UNITS)
	kind.resize(MAX_UNITS)
	ureg.resize(MAX_UNITS)
	ureg.fill(-1)
	target.resize(MAX_UNITS)
	target.fill(-1)
	usel.resize(MAX_UNITS)
	usel.fill(0)
	_ucell.resize(MAX_UNITS)
	ubuf.resize(MAX_UNITS * 12)
	ubuf.fill(0.0)
	for i in range(MAX_UNITS - 1, -1, -1):
		_free.append(i)

	rdist.resize(MAX_REGIMENTS * cells)
	rnext.resize(MAX_REGIMENTS * cells)
	regiments.resize(MAX_REGIMENTS)
	regiments.fill(null)

	_pr_from.resize(PR_MAX)
	_pr_to.resize(PR_MAX)
	_pr_tgt.resize(PR_MAX)
	_pr_t.resize(PR_MAX)
	_pr_dur.resize(PR_MAX)
	_pr_dmg.resize(PR_MAX)
	pbuf.resize(PR_MAX * 8)
	pbuf.fill(0.0)
	for i in range(PR_MAX):
		pbuf[i * 8] = 2.5
		pbuf[i * 8 + 5] = 2.5

	hdist.resize(cells)
	hnext.resize(cells)
	hdir.resize(cells)
	rebuild_horde_flow()
	_rebuild_towers()


func _fill_rect(r: Rect2i, t: int) -> void:
	for y in range(maxi(r.position.y, 0), mini(r.end.y, gh)):
		for x in range(maxi(r.position.x, 0), mini(r.end.x, gw)):
			tile[y * gw + x] = t


# ------------------------------------------------------------------ ruter

func cell_at(p: Vector2) -> int:
	if p.x < 0.0 or p.y < 0.0:
		return -1
	var cx := int(p.x / TILE)
	var cy := int(p.y / TILE)
	if cx >= gw or cy >= gh:
		return -1
	return cy * gw + cx


func cell_center(c: int) -> Vector2:
	return Vector2((c % gw + 0.5) * TILE, (c / gw + 0.5) * TILE)


func cell_rect(c: int) -> Rect2:
	return Rect2((c % gw) * TILE, (c / gw) * TILE, TILE, TILE)


func walkable(c: int, team: int) -> bool:
	if c < 0:
		return false
	var t := tile[c]
	if t == T_EMPTY:
		return true
	if t == T_GATE:
		return team == TEAM_DEF or topen[c] == 1
	return false


func _dist_to_cell(p: Vector2, c: int) -> float:
	var r := cell_rect(c)
	var q := Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))
	return p.distance_to(q)


# Murer, porter, tårn og borgen stenger for synet (nærkamp kan ikke slå gjennom en mur).
func _wall_between(a: Vector2, b: Vector2) -> bool:
	for f in [0.25, 0.5, 0.75]:
		var c := cell_at(a.lerp(b, f))
		if c >= 0 and not walkable(c, TEAM_HORDE):
			return true
	return false


# ------------------------------------------------------------------ veikart

func _horde_cost(c: int) -> int:
	var t := tile[c]
	if t == T_EMPTY:
		return 1
	if t == T_ROCK or t == T_KEEP:
		return -1
	if t == T_GATE and topen[c] == 1:
		return 1
	return 1 + int(thp[c] / HP_PER_COST)


# Kostnad for å gå mellom to naboruter: rett = 10, på skrå = 14 (ganger rutens kostnad),
# så horden går i rette linjer i alle retninger i stedet for langs rutenettet.
# På skrå bare hvis begge hjørnerutene er åpne. -1 = umulig.
func _edge_cost(cx: int, cy: int, nx: int, ny: int, nc: int, k: int) -> int:
	var base := _horde_cost(nc)
	if base < 0:
		return -1
	if k < 4:
		return base * 10
	if not (walkable(cy * gw + nx, TEAM_HORDE) and walkable(ny * gw + cx, TEAM_HORDE)):
		return -1
	return base * 14


# Hver rute får "avstand til borgen". Murer kan brytes, men koster ekstra, så horden
# går rundt hvis det finnes en åpning, og bryter gjennom hvis veien rundt er for lang.
func rebuild_horde_flow() -> void:
	_lq.clear()
	_lq_head = 0
	hdist.fill(INF_D)
	hnext.fill(-2)
	var e_cell := PackedInt32Array()
	var e_next := PackedInt32Array()
	var head := PackedInt32Array()
	head.resize(64)
	head.fill(-1)
	for c in keep_cells:
		hdist[c] = 0
		e_cell.append(c)
		e_next.append(head[0])
		head[0] = e_cell.size() - 1
	# Kostnad og "kan gå her" for hver rute regnes ut én gang først (raskere enn funksjonskall)
	var hc := PackedInt32Array()
	hc.resize(cells)
	var hw := PackedByteArray()
	hw.resize(cells)
	for c in cells:
		hc[c] = _horde_cost(c)
		hw[c] = 1 if walkable(c, TEAM_HORDE) else 0
	var d := 0
	while d < head.size():
		var e := head[d]
		while e >= 0:
			var c := e_cell[e]
			e = e_next[e]
			if hdist[c] != d:
				continue
			var cx := c % gw
			var cy := c / gw
			for k in 8:
				var nx := cx + _dx8[k]
				var ny := cy + _dy8[k]
				if nx < 0 or ny < 0 or nx >= gw or ny >= gh:
					continue
				var nc := ny * gw + nx
				var cost := hc[nc]
				if cost < 0:
					continue
				if k < 4:
					cost *= 10
				elif hw[cy * gw + nx] == 1 and hw[ny * gw + cx] == 1:
					cost *= 14
				else:
					continue
				var nd := d + cost
				if nd < hdist[nc]:
					hdist[nc] = nd
					while head.size() <= nd:
						head.append(-1)
					e_cell.append(nc)
					e_next.append(head[nd])
					head[nd] = e_cell.size() - 1
		d += 1


# Neste rute mot borgen (regnes ut første gang noen står der).
func _horde_next(c: int) -> int:
	var v := hnext[c]
	if v != -2:
		return v
	var dc := hdist[c]
	var best := dc
	var bn := -1
	var g := Vector2.ZERO
	if best < INF_D:
		var cx := c % gw
		var cy := c / gw
		for k in 8:
			var nx := cx + _dx8[k]
			var ny := cy + _dy8[k]
			if nx < 0 or ny < 0 or nx >= gw or ny >= gh:
				continue
			var nc := ny * gw + nx
			var dn := hdist[nc]
			if dn >= dc:
				continue
			# Ikke skjær hjørner på skrå forbi murer
			if k >= 4 and not (walkable(cy * gw + nx, TEAM_HORDE) and walkable(ny * gw + cx, TEAM_HORDE)):
				continue
			# Myk retning: alle åpne naboruter som er nærmere borgen trekker litt
			if walkable(nc, TEAM_HORDE):
				var off := Vector2(_dx8[k], _dy8[k])
				g += off / off.length_squared() * float(dc - dn)
			if dn < best:
				best = dn
				bn = nc
	if g == Vector2.ZERO and bn >= 0:
		g = cell_center(bn) - cell_center(c)
	hdir[c] = g.normalized()
	hnext[c] = bn
	return bn


func _rebuild_reg_flow(ri: int) -> void:
	var r: Regiment = regiments[ri]
	if r == null:
		return
	r.flow_dirty = false
	var base := ri * cells
	for c in cells:
		rdist[base + c] = INF_D
		rnext[base + c] = -2
	var gc := cell_at(r.goal)
	if gc < 0 or not walkable(gc, TEAM_DEF):
		return
	var queue := PackedInt32Array([gc])
	rdist[base + gc] = 0
	var qh := 0
	while qh < queue.size():
		var c := queue[qh]
		qh += 1
		var cx := c % gw
		var cy := c / gw
		var nd := rdist[base + c] + 1
		for k in 4:
			var nx := cx + _dx8[k]
			var ny := cy + _dy8[k]
			if nx < 0 or ny < 0 or nx >= gw or ny >= gh:
				continue
			var nc := ny * gw + nx
			if rdist[base + nc] <= nd or not walkable(nc, TEAM_DEF):
				continue
			rdist[base + nc] = nd
			queue.append(nc)


func _reg_next(ri: int, c: int) -> int:
	var base := ri * cells
	var v := rnext[base + c]
	if v != -2:
		return v
	var best := rdist[base + c]
	var bn := -1
	if best < INF_D:
		var cx := c % gw
		var cy := c / gw
		for k in 8:
			var nx := cx + _dx8[k]
			var ny := cy + _dy8[k]
			if nx < 0 or ny < 0 or nx >= gw or ny >= gh:
				continue
			var nc := ny * gw + nx
			if rdist[base + nc] >= best:
				continue
			if k >= 4 and not (walkable(cy * gw + nx, TEAM_DEF) and walkable(ny * gw + cx, TEAM_DEF)):
				continue
			best = rdist[base + nc]
			bn = nc
	rnext[base + c] = bn
	return bn


# ------------------------------------------------------------------ bygninger

func can_build(c: int) -> bool:
	return c >= 0 and tile[c] == T_EMPTY and no_build[c] == 0


func place(t: int, c: int) -> void:
	tile[c] = t
	thp[c] = float(BUILD[t]["hp"])
	topen[c] = 0
	_structures_changed(true, t == T_TOWER)


# River en bygning og gir tilbake halve prisen.
func demolish(c: int) -> int:
	if c < 0 or not BUILD.has(int(tile[c])):
		return 0
	var was := int(tile[c])
	var cost: int = BUILD[was]["cost"]
	tile[c] = T_EMPTY
	thp[c] = 0.0
	topen[c] = 0
	_structures_changed(false, was == T_TOWER)
	_lower_cell(c)
	return int(cost / 2)


func toggle_gate(c: int) -> bool:
	topen[c] = 1 - topen[c]
	if topen[c] == 1:
		_structures_changed(false, false)
		_lower_cell(c)
	else:
		# Port lukket: veien blir lengre, så hele veikartet må bygges på nytt
		_structures_changed(false, false)
		horde_flow_dirty = true
	return topen[c] == 1


func max_hp_of(c: int) -> float:
	if BUILD.has(int(tile[c])):
		return float(BUILD[int(tile[c])]["hp"])
	return 1.0


func damage_tile(c: int, dmg: float) -> void:
	hp_version += 1
	if tile[c] == T_KEEP:
		keep_hp -= dmg
		if keep_hp <= 0.0:
			keep_hp = 0.0
			keep_fallen = true
		return
	thp[c] -= dmg
	if thp[c] <= 0.0:
		var was := int(tile[c])
		tile[c] = T_EMPTY
		thp[c] = 0.0
		topen[c] = 0
		_structures_changed(false, was == T_TOWER)
		_lower_cell(c)


# full = noe ble bygget (veiene kan bli lengre): bygg alle veikart på nytt.
# Ellers ble noe åpnet, og _lower_cell oppdaterer bare området rundt.
func _structures_changed(full: bool, towers: bool) -> void:
	struct_version += 1
	if towers:
		_towers_dirty = true
	if full:
		horde_flow_dirty = true
		for r in regiments:
			if r != null:
				(r as Regiment).flow_dirty = true


# En rute ble billigere å gå gjennom (mur knust, port åpnet). Avstandene kan bare bli
# kortere, så vi sprer forbedringen utover fra ruten i stedet for å regne ut hele kartet.
# Når en hel ring brytes kan det gjelde hele kartet, så arbeidet fordeles over flere bilder
# (_spread_lower). Underveis peker veikartet fortsatt riktig vei, bare litt mindre presist.
func _lower_cell(c0: int) -> void:
	if horde_flow_dirty:
		return
	# Ruten selv og naboene (skrå veier forbi ruten kan også ha åpnet seg)
	var cx0 := c0 % gw
	var cy0 := c0 / gw
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var x := cx0 + dx
			var y := cy0 + dy
			if x >= 0 and y >= 0 and x < gw and y < gh:
				_relax_cell(y * gw + x)


# Regner rutens avstand ut fra naboene. Blir den kortere, legges den i køen for å spre seg.
func _relax_cell(c: int) -> void:
	_forget_next(c)
	if tile[c] == T_KEEP:
		return
	var cx := c % gw
	var cy := c / gw
	var best := hdist[c]
	for k in 8:
		var mx := cx + _dx8[k]
		var my := cy + _dy8[k]
		if mx < 0 or my < 0 or mx >= gw or my >= gh:
			continue
		var dm := hdist[my * gw + mx]
		if dm >= INF_D:
			continue
		var cost := _edge_cost(mx, my, cx, cy, c, k)
		if cost >= 0 and dm + cost < best:
			best = dm + cost
	if best < hdist[c]:
		hdist[c] = best
		_lq.append(c)


func _spread_lower(budget: int) -> void:
	var done := 0
	while _lq_head < _lq.size() and done < budget:
		var c := _lq[_lq_head]
		_lq_head += 1
		done += 1
		_forget_next(c)
		var cx := c % gw
		var cy := c / gw
		var d := hdist[c]
		for k in 8:
			var nx := cx + _dx8[k]
			var ny := cy + _dy8[k]
			if nx < 0 or ny < 0 or nx >= gw or ny >= gh:
				continue
			var nc := ny * gw + nx
			var cost := _edge_cost(cx, cy, nx, ny, nc, k)
			if cost < 0:
				continue
			if d + cost < hdist[nc]:
				hdist[nc] = d + cost
				_lq.append(nc)
	if _lq_head >= _lq.size():
		_lq.clear()
		_lq_head = 0


# Glem "neste rute" for en rute og naboene, så de regnes ut på nytt neste gang.
func _forget_next(c: int) -> void:
	var cx := c % gw
	var cy := c / gw
	for dy in range(-1, 2):
		var y := cy + dy
		if y < 0 or y >= gh:
			continue
		for dx in range(-1, 2):
			var x := cx + dx
			if x >= 0 and x < gw:
				hnext[y * gw + x] = -2


func _rebuild_towers() -> void:
	_towers_dirty = false
	tw_cells = PackedInt32Array()
	for c in cells:
		if tile[c] == T_TOWER:
			tw_cells.append(c)
	_tw_cool.resize(tw_cells.size())
	_tw_cool.fill(0.0)
	_tw_tgt.resize(tw_cells.size())
	_tw_tgt.fill(-1)


# ------------------------------------------------------------------ enheter

func _alloc() -> int:
	var s := _free.size()
	if s == 0:
		return -1
	var i := _free[s - 1]
	_free.resize(s - 1)
	if i >= n_hi:
		n_hi = i + 1
	return i


func free_slots() -> int:
	return _free.size()


func _write_unit(i: int) -> void:
	var o := i * 12
	var k := kind[i]
	var p := pos[i]
	ubuf[o + 2] = 0.0
	ubuf[o + 3] = p.x
	ubuf[o + 6] = 0.0
	ubuf[o + 7] = p.y
	if hp[i] <= 0.0:
		ubuf[o] = 0.0
		ubuf[o + 1] = 0.0
		ubuf[o + 4] = 0.0
		ubuf[o + 5] = 0.0
	elif k >= U_HUSK:
		# Horden tegnes som ruter (dreid 45 grader), soldatene som firkanter
		var a := u_size[k] * 0.7071
		ubuf[o] = a
		ubuf[o + 1] = -a
		ubuf[o + 4] = a
		ubuf[o + 5] = a
	else:
		var s := u_size[k]
		ubuf[o] = s
		ubuf[o + 1] = 0.0
		ubuf[o + 4] = 0.0
		ubuf[o + 5] = s
	_write_color(i)


func _write_color(i: int) -> void:
	var o := i * 12
	var col: Color = u_color[kind[i]]
	if usel[i] == 1:
		col = col.lerp(Color.WHITE, 0.45)
	ubuf[o + 8] = col.r
	ubuf[o + 9] = col.g
	ubuf[o + 10] = col.b
	ubuf[o + 11] = 1.0


func random_spawn_point(sc: Vector2i) -> Vector2:
	for t in 8:
		var p := (Vector2(sc) + Vector2(randf_range(-3.0, 4.0), randf_range(-3.0, 4.0))) * TILE
		if walkable(cell_at(p), TEAM_HORDE):
			return p
	return (Vector2(sc) + Vector2(0.5, 0.5)) * TILE


func spawn_horde(k: int, at: Vector2, hp_mult: float) -> int:
	var i := _alloc()
	if i < 0:
		return -1
	kind[i] = k
	ureg[i] = -1
	hp[i] = u_hp[k] * hp_mult
	cool[i] = randf() * u_cool[k]
	target[i] = -1
	sep[i] = Vector2.ZERO
	pos[i] = at
	usel[i] = 0
	_write_unit(i)
	horde_alive += 1
	return i


func create_regiment(def_id: String, at: Vector2) -> int:
	var ri := -1
	for m in MAX_REGIMENTS:
		if regiments[m] == null:
			ri = m
			break
	if ri < 0:
		return -1
	var d: Dictionary = REGIMENTS[def_id]
	var count: int = d["size"]
	if _free.size() < count:
		return -1
	var r := Regiment.new()
	r.def_id = def_id
	r.label = d["label"]
	r.unit_kind = d["unit"]
	r.goal = nearest_walkable(at)
	var list := PackedInt32Array()
	for m in count:
		var i := _alloc()
		list.append(i)
		kind[i] = r.unit_kind
		ureg[i] = ri
		hp[i] = u_hp[r.unit_kind]
		cool[i] = randf() * u_cool[r.unit_kind]
		target[i] = -1
		sep[i] = Vector2.ZERO
		usel[i] = 0
	r.units = list
	r.alive = count
	regiments[ri] = r
	_assign_slots(ri)
	for i in list:
		pos[i] = slot[i]
		_write_unit(i)
	r.center = r.goal
	_rebuild_reg_flow(ri)
	_build_hash()
	return ri


func regiment_width(ri: int) -> float:
	var r: Regiment = regiments[ri]
	if r == null:
		return 0.0
	return _cols_for(r.units.size()) * SLOT_SPACING


func _cols_for(count: int) -> int:
	return clampi(ceili(sqrt(count * 2.0)), 4, 16)


# Gir hver soldat en plass i formasjonen: bredde på tvers av retningen, rekker bakover.
func _assign_slots(ri: int) -> void:
	var r: Regiment = regiments[ri]
	var cnt := r.units.size()
	var cols := _cols_for(cnt)
	var f := r.facing
	var side := Vector2(-f.y, f.x)
	for m in cnt:
		var col := m % cols
		var row := m / cols
		var sp := r.goal + side * (col - (cols - 1) * 0.5) * SLOT_SPACING - f * row * SLOT_SPACING
		var tries := 0
		while not walkable(cell_at(sp), TEAM_DEF) and tries < 6:
			sp -= f * TILE * 0.5
			tries += 1
		slot[r.units[m]] = sp


func nearest_walkable(p: Vector2) -> Vector2:
	var c := cell_at(p)
	if walkable(c, TEAM_DEF):
		return p
	var cx := clampi(int(p.x / TILE), 0, gw - 1)
	var cy := clampi(int(p.y / TILE), 0, gh - 1)
	for rad in range(1, 8):
		for dy in range(-rad, rad + 1):
			for dx in range(-rad, rad + 1):
				if absi(dx) != rad and absi(dy) != rad:
					continue
				var nx := cx + dx
				var ny := cy + dy
				if nx < 0 or ny < 0 or nx >= gw or ny >= gh:
					continue
				var nc := ny * gw + nx
				if walkable(nc, TEAM_DEF):
					return cell_center(nc)
	return p


func order_move(ri: int, goal: Vector2, facing: Vector2) -> void:
	var r: Regiment = regiments[ri]
	if r == null:
		return
	r.goal = nearest_walkable(goal)
	if facing.length_squared() > 0.01:
		r.facing = facing.normalized()
	_assign_slots(ri)
	_rebuild_reg_flow(ri)


func set_selected(list: Array[int]) -> void:
	for ri in MAX_REGIMENTS:
		var r: Regiment = regiments[ri]
		if r == null:
			continue
		var s := 1 if list.has(ri) else 0
		for i in r.units:
			usel[i] = s
			_write_color(i)


func regiment_at(p: Vector2) -> int:
	var j := _find(p, TEAM_DEF, 1, 12.0 * 12.0, false)
	if j >= 0:
		return ureg[j]
	for ri in MAX_REGIMENTS:
		var r: Regiment = regiments[ri]
		if r != null and r.center.distance_to(p + Vector2(0, 14)) < 12.0:
			return ri
	return -1


# Ved daggry: tomme regimenter er tapt, de andre fylles opp igjen.
func dawn_reinforce() -> Array[String]:
	var lost: Array[String] = []
	for ri in MAX_REGIMENTS:
		var r: Regiment = regiments[ri]
		if r == null:
			continue
		if r.alive <= 0:
			lost.append(r.label)
			for i in r.units:
				ureg[i] = -1
				usel[i] = 0
				_free.append(i)
			regiments[ri] = null
			continue
		for i in r.units:
			if hp[i] <= 0.0:
				hp[i] = u_hp[kind[i]]
				pos[i] = slot[i]
				target[i] = -1
				_write_unit(i)
		r.alive = r.units.size()
	pr_count = 0
	_build_hash()
	return lost


func take_silver() -> int:
	var s := silver_earned
	silver_earned = 0
	return s


# ------------------------------------------------------------------ ett steg

func step(dt: float) -> void:
	frame += 1
	time += dt
	_flow_timer -= dt
	if horde_flow_dirty and _flow_timer <= 0.0:
		horde_flow_dirty = false
		_flow_timer = FLOW_DELAY
		var t0 := Time.get_ticks_usec()
		rebuild_horde_flow()
		full_rebuilds += 1
		flow_ms = (Time.get_ticks_usec() - t0) / 1000.0
	if _lq_head < _lq.size():
		_spread_lower(LOWER_BUDGET)
	if _towers_dirty:
		_rebuild_towers()
	for ri in MAX_REGIMENTS:
		var r: Regiment = regiments[ri]
		if r != null and r.flow_dirty:
			_rebuild_reg_flow(ri)
			break
	var group := frame % TICK_GROUPS
	if group == 0:
		_build_hash()
	_update_units(group, dt * TICK_GROUPS)
	_update_towers(dt)
	_update_projectiles(dt)
	if frame % 8 == 0:
		_update_centers()


func _update_centers() -> void:
	for ri in MAX_REGIMENTS:
		var r: Regiment = regiments[ri]
		if r == null:
			continue
		var sum := Vector2.ZERO
		var cnt := 0
		for i in r.units:
			if hp[i] > 0.0:
				sum += pos[i]
				cnt += 1
		r.center = sum / cnt if cnt > 0 else r.goal


func _build_hash() -> void:
	_a_count.fill(0)
	_d_count.fill(0)
	for i in range(n_hi):
		if hp[i] <= 0.0:
			_ucell[i] = -1
			continue
		var p := pos[i]
		var c := clampi(int(p.y / HASH_CELL), 0, _hh - 1) * _hw + clampi(int(p.x / HASH_CELL), 0, _hw - 1)
		_ucell[i] = c
		if kind[i] >= U_HUSK:
			_a_count[c] += 1
		else:
			_d_count[c] += 1
	var hc := _hw * _hh
	_a_start[0] = 0
	_d_start[0] = 0
	for c in range(hc):
		_a_start[c + 1] = _a_start[c] + _a_count[c]
		_d_start[c + 1] = _d_start[c] + _d_count[c]
	var a_fill := _a_start.duplicate()
	var d_fill := _d_start.duplicate()
	for i in range(n_hi):
		var c := _ucell[i]
		if c < 0:
			continue
		if kind[i] >= U_HUSK:
			_a_items[a_fill[c]] = i
			a_fill[c] += 1
		else:
			_d_items[d_fill[c]] = i
			d_fill[c] += 1


# Nærmeste levende enhet på et lag innen max_d2. los = sjekk at ingen mur er i veien.
func _find(p: Vector2, team: int, r: int, max_d2: float, los: bool) -> int:
	var cx := clampi(int(p.x / HASH_CELL), 0, _hw - 1)
	var cy := clampi(int(p.y / HASH_CELL), 0, _hh - 1)
	var x0 := maxi(cx - r, 0)
	var x1 := mini(cx + r, _hw - 1)
	var y0 := maxi(cy - r, 0)
	var y1 := mini(cy + r, _hh - 1)
	var want_horde := team == TEAM_HORDE
	var best := -1
	var bd := max_d2
	for gy in range(y0, y1 + 1):
		var row := gy * _hw
		for gx in range(x0, x1 + 1):
			var c := row + gx
			var s: int
			var e: int
			if want_horde:
				s = _a_start[c]
				e = _a_start[c + 1]
			else:
				s = _d_start[c]
				e = _d_start[c + 1]
			for kk in range(s, e):
				var j: int = _a_items[kk] if want_horde else _d_items[kk]
				if hp[j] <= 0.0:
					continue
				var d2 := p.distance_squared_to(pos[j])
				if d2 < bd:
					if los and _wall_between(p, pos[j]):
						continue
					bd = d2
					best = j
					if d2 < 36.0:
						return best
	return best


func _separation(i: int, p: Vector2) -> Vector2:
	var c := _ucell[i]
	if c < 0:
		return Vector2.ZERO
	var s := _a_start[c]
	var cnt := _a_start[c + 1] - s
	if cnt <= 1:
		return Vector2.ZERO
	var push := Vector2.ZERO
	var offset := (i + frame) % cnt
	for m in range(mini(cnt, 10)):
		var j := _a_items[s + (offset + m) % cnt]
		if j == i:
			continue
		var d := p - pos[j]
		var d2 := d.length_squared()
		if d2 < 20.0 and d2 > 0.0001:
			var dl := sqrt(d2)
			push += d / dl * (4.5 - dl)
	return push * 6.0


func _update_units(group: int, dt: float) -> void:
	for i in range(group, n_hi, TICK_GROUPS):
		if hp[i] <= 0.0:
			continue
		var k := kind[i]
		var p := pos[i]
		var c := cell_at(p)
		if c < 0:
			c = clampi(int(p.y / TILE), 0, gh - 1) * gw + clampi(int(p.x / TILE), 0, gw - 1)
		var tg := target[i]
		if tg >= 0 and hp[tg] <= 0.0:
			tg = -1
		cool[i] -= dt
		var v := Vector2.ZERO
		var spd := u_speed[k]
		var rng := u_range[k]
		var team := TEAM_DEF
		if k <= U_ARCHER:
			# --- Soldat ---
			var ri := ureg[i]
			var rd := rdist[ri * cells + c]
			var arrived := rd <= NEAR_TILES or rd >= INF_D
			var anchor := p
			var aggro := rng
			if k == U_SPEAR:
				if arrived:
					anchor = slot[i]
					aggro = u_aggro[k]
				else:
					aggro = 20.0
			if tg >= 0 and anchor.distance_squared_to(pos[tg]) > aggro * aggro:
				tg = -1
			if tg < 0 and (i + frame) % RETARGET_SLICES == 0:
				tg = _find(anchor, TEAM_HORDE, ceili(aggro / HASH_CELL), aggro * aggro, k == U_SPEAR)
			var busy := false
			if tg >= 0:
				var tp := pos[tg]
				if p.distance_squared_to(tp) <= rng * rng:
					busy = arrived or k == U_SPEAR
					if cool[i] <= 0.0:
						cool[i] = u_cool[k]
						if k == U_ARCHER:
							_shoot(p, tg, u_dmg[k])
						else:
							_hit(tg, u_dmg[k])
				elif k == U_SPEAR:
					busy = true
					v = (tp - p).normalized() * spd
			if not busy:
				if not arrived:
					var nx := _reg_next(ri, c)
					var aim := slot[i] if nx < 0 else cell_center(nx)
					v = (aim - p).normalized() * spd
				else:
					var to_s := slot[i] - p
					var dl := to_s.length()
					if dl > 0.6:
						v = to_s / dl * minf(spd, dl / dt)
		else:
			# --- Horden ---
			team = TEAM_HORDE
			var ag := u_aggro[k]
			if tg >= 0 and p.distance_squared_to(pos[tg]) > ag * ag * 1.5:
				tg = -1
			if tg < 0 and (i + frame) % RETARGET_SLICES == 0:
				tg = _find(p, TEAM_DEF, 1, ag * ag, true)
			if tg >= 0:
				var tp := pos[tg]
				if p.distance_squared_to(tp) <= rng * rng:
					if cool[i] <= 0.0:
						cool[i] = u_cool[k]
						_hit(tg, u_dmg[k])
				else:
					v = (tp - p).normalized() * spd
			else:
				var nx := _horde_next(c)
				if nx >= 0:
					if walkable(nx, TEAM_HORDE):
						# Hver skapning svinger litt fra side til side, så horden går som en bred flokk
						var dir := hdir[c]
						var weave := sin(time * 0.8 + float(i) * 2.399) * 0.6
						v = (dir + Vector2(-dir.y, dir.x) * weave) * spd
					elif _dist_to_cell(p, nx) <= REACH:
						# Står inntil en mur eller borgen: slå på den
						if cool[i] <= 0.0:
							cool[i] = u_cool[k]
							damage_tile(nx, u_dmg[k])
					else:
						v = (cell_center(nx) - p).normalized() * spd
			if (i + frame) % SEP_SLICES == 0:
				sep[i] = _separation(i, p)
			v += sep[i]
		target[i] = tg

		if v != Vector2.ZERO:
			var np := p + v * dt
			var nc := cell_at(np)
			var free_here := not walkable(c, team)   # står i en mur (bygget oppå): la den gå ut
			if nc >= 0 and (nc == c or free_here or walkable(nc, team)):
				p = np
			else:
				# Gli langs muren i stedet for å sette seg fast
				var px := Vector2(np.x, p.y)
				var py := Vector2(p.x, np.y)
				var cx := cell_at(px)
				var cy := cell_at(py)
				if cx >= 0 and (cx == c or walkable(cx, team)):
					p = px
				elif cy >= 0 and (cy == c or walkable(cy, team)):
					p = py
			pos[i] = p
			var o := i * 12
			ubuf[o + 3] = p.x
			ubuf[o + 7] = p.y


func _hit(j: int, dmg: float) -> void:
	hp[j] -= dmg
	if hp[j] <= 0.0:
		_kill(j)


func _kill(j: int) -> void:
	hp[j] = 0.0
	target[j] = -1
	var o := j * 12
	ubuf[o] = 0.0
	ubuf[o + 1] = 0.0
	ubuf[o + 4] = 0.0
	ubuf[o + 5] = 0.0
	var k := kind[j]
	if k >= U_HUSK:
		kills += 1
		silver_earned += u_reward[k]
		horde_alive -= 1
		_free.append(j)
	else:
		losses += 1
		var r: Regiment = regiments[ureg[j]]
		if r != null:
			r.alive -= 1


func _update_towers(dt: float) -> void:
	for t in range(tw_cells.size()):
		var tp := cell_center(tw_cells[t])
		_tw_cool[t] -= dt
		var tg := _tw_tgt[t]
		if tg >= 0 and (hp[tg] <= 0.0 or tp.distance_squared_to(pos[tg]) > TOWER_RANGE * TOWER_RANGE):
			tg = -1
		if tg < 0 and (t + frame) % 6 == 0:
			tg = _find(tp, TEAM_HORDE, ceili(TOWER_RANGE / HASH_CELL), TOWER_RANGE * TOWER_RANGE, false)
		_tw_tgt[t] = tg
		if tg >= 0 and _tw_cool[t] <= 0.0:
			_tw_cool[t] = TOWER_COOL
			_shoot(tp, tg, TOWER_DMG)
	# Borgen har egne bueskyttere
	_keep_cool -= dt
	if _keep_tgt >= 0 and (hp[_keep_tgt] <= 0.0 or keep_center.distance_squared_to(pos[_keep_tgt]) > KEEP_RANGE * KEEP_RANGE):
		_keep_tgt = -1
	if _keep_tgt < 0 and frame % 6 == 3:
		_keep_tgt = _find(keep_center, TEAM_HORDE, ceili(KEEP_RANGE / HASH_CELL), KEEP_RANGE * KEEP_RANGE, false)
	if _keep_tgt >= 0 and _keep_cool <= 0.0:
		_keep_cool = KEEP_COOL
		_shoot(keep_center, _keep_tgt, KEEP_DMG)


func _shoot(from: Vector2, tg: int, dmg: float) -> void:
	if pr_count >= PR_MAX:
		return
	var c := pr_count
	_pr_from[c] = from
	_pr_to[c] = pos[tg]
	_pr_tgt[c] = tg
	_pr_t[c] = 0.0
	_pr_dur[c] = maxf(from.distance_to(pos[tg]) / PR_SPEED, 0.05)
	_pr_dmg[c] = dmg
	pr_count += 1


func _update_projectiles(dt: float) -> void:
	var i := 0
	while i < pr_count:
		var tg := _pr_tgt[i]
		var alive := hp[tg] > 0.0
		if alive:
			_pr_to[i] = pos[tg]
		var t := _pr_t[i] + dt
		if t >= _pr_dur[i]:
			if alive:
				_hit(tg, _pr_dmg[i])
			# Fjern pilen: flytt den siste inn på denne plassen
			pr_count -= 1
			var last := pr_count
			if i != last:
				_pr_from[i] = _pr_from[last]
				_pr_to[i] = _pr_to[last]
				_pr_tgt[i] = _pr_tgt[last]
				_pr_t[i] = _pr_t[last]
				_pr_dur[i] = _pr_dur[last]
				_pr_dmg[i] = _pr_dmg[last]
			continue
		_pr_t[i] = t
		var q := _pr_from[i].lerp(_pr_to[i], t / _pr_dur[i])
		pbuf[i * 8 + 3] = q.x
		pbuf[i * 8 + 7] = q.y
		i += 1


# Gjør ferdig alt som venter (veikart, tårnliste), f.eks. rett før natten starter.
func flush() -> void:
	_spread_lower(1 << 30)
	if horde_flow_dirty:
		horde_flow_dirty = false
		rebuild_horde_flow()
	if _towers_dirty:
		_rebuild_towers()
	for ri in MAX_REGIMENTS:
		var r: Regiment = regiments[ri]
		if r != null and r.flow_dirty:
			_rebuild_reg_flow(ri)
