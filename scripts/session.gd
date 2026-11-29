extends Node
## Autoload "Session": valg fra hovedmenyen som slaget trenger (kart, lengde på kampanjen),
## og testmodus fra kommandolinjen (-- --autotest --nights=3).

const LENGTHS := {"short": 0.6, "normal": 1.0, "long": 1.4}
const LENGTH_LABELS := {"short": "Short", "normal": "Normal", "long": "Long"}

var map_path := "res://data/maps/thornwick.json"
var length_id := "normal"
var autotest := false
var autotest_nights := 3
var shot_dir := ""        # --shot=<mappe>: ta skjermbilder og avslutt (se battle.gd)
var fps_bench := false    # --fpsbench: mål bilder per sekund med 2000/5000/8000 enheter (feltestene)
var win_size := Vector2i(1600, 900)   # --size=BxH: vindusstørrelse for testverktøyene (f.eks. 3840x2160)


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--autotest":
			autotest = true
		elif arg.begins_with("--nights="):
			autotest_nights = maxi(1, int(arg.get_slice("=", 1)))
		elif arg.begins_with("--size="):
			var wh := arg.get_slice("=", 1).split("x")
			if wh.size() == 2:
				win_size = Vector2i(int(wh[0]), int(wh[1]))
		elif arg == "--fpsbench":
			fps_bench = true
		elif arg.begins_with("--shot="):
			shot_dir = arg.get_slice("=", 1)
	if shot_dir != "" or fps_bench:
		dev_tool_setup()


func length_mult() -> float:
	var m: float = LENGTHS.get(length_id, 1.0)
	return m


# Testverktøy (tools/run.ps1): vinduet starter bitte lite i hjørnet, flyttes så helt ut av skjermen
# i full størrelse, så skjermbildene blir riktige uten at det dekker skjermen din. Tar ikke tastaturet.
func dev_tool_setup() -> void:
	AudioServer.set_bus_mute(0, true)
	var w := get_window()
	w.set_flag(Window.FLAG_NO_FOCUS, true)
	w.position = Vector2i(-30000, -30000)
	w.size = win_size
