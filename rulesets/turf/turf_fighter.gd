## One fighter on the table: a single model with a stat line, gear, skills and a state.
## Built from a roster entry (TurfGang) against a data pack (TurfData).
class_name TurfFighter
extends TTUnit

## Roster id (stays the same across a campaign), gang, fighter type, role.
var uid := ""
var gang_id := ""
var type_id := ""
var role := ""
## The stat line as it stands for this battle (type, advances, lasting harm, gear).
var move := 5
var aim := 4
var fight := 4
var body := 3
var health_max := 1
var nerve := 4
var health := 1
## "up", "down" or "out".
var state := "up"
var pinned := false
var battered := false
var rattled := false
var burning := false
## [{"id", "jammed": bool, "used": int}] (Fists are not listed: every fighter has them).
var weapons: Array = []
## Gear ids (armour and kit).
var gear: Array = []
var skills: Array = []
## The armour number (0: none).
var armour := 0

# The activation in progress.
var acting := false
var actions := 0
var shots := 0
var free_used: Array = []
## Took a reaction this round.
var reacted := false
## Called by a leader this round: activates next and may not Call.
var called := false

## Waiting off the table to arrive late; arrived and must Enter this round.
var late := false
var arriving := false
## Held back to set up by Lurker.
var lurking := false
## Not in this battle's crew (kept for the roster).
var benched := false
## The id of the objective carried, or "".
var carrying := ""
## Fired a weapon that is not Quiet since the start of the last activation (darkness).
var lit := false
## Once-a-battle things used ("tonic").
var once: Array = []
## Ids of the enemies this fighter put Down / Out, and Works that scored (campaign).
var downs_caused: Array = []
var outs_caused: Array = []
var work_scored := 0
## Who last put this fighter Down (id), for the campaign's experience.
var downed_by := 0

const FIELDS := ["id", "name", "side", "elev", "activated", "removed", "deployed", "cost", "uid",
	"gang_id", "type_id", "role", "move", "aim", "fight", "body", "health_max", "nerve", "health",
	"state", "pinned", "battered", "rattled", "burning", "armour", "acting", "actions", "shots",
	"reacted", "called", "late", "arriving", "lurking", "benched", "carrying", "lit", "work_scored",
	"downed_by"]
const LISTS := ["weapons", "gear", "skills", "free_used", "once", "downs_caused", "outs_caused"]

func has_skill(s: String) -> bool:
	return skills.has(s)

func has_gear(g: String) -> bool:
	return gear.has(g)

func is_up() -> bool:
	return state == "up" and not removed

func is_down() -> bool:
	return state == "down" and not removed

## On the table now (not waiting, not benched, not Out).
func on_table() -> bool:
	return deployed and not removed

func weapon_entry(id: String) -> Dictionary:
	for w in weapons:
		if w.id == id:
			return w
	return {}

func to_dict() -> Dictionary:
	var d := {"pos": TTPlain.plain(pos)}
	for f in FIELDS:
		d[f] = TTPlain.plain(get(f))
	for f in LISTS:
		d[f] = TTPlain.plain(get(f))
	return d

## Sets every field from to_dict() (onto this same object).
func load_dict(d: Dictionary) -> void:
	pos = TTPlain.unplain(d.pos)
	for f in FIELDS:
		var v: Variant = d.get(f)
		match typeof(get(f)):
			TYPE_INT:
				set(f, int(v))
			TYPE_FLOAT:
				set(f, float(v) if v != null else 0.0)
			TYPE_BOOL:
				set(f, bool(v))
			TYPE_STRING:
				set(f, str(v))
			_:
				set(f, v)
	for f in LISTS:
		set(f, (TTPlain.unplain(d.get(f, [])) as Array).duplicate(true))

static func from_dict(d: Dictionary) -> TurfFighter:
	var f := TurfFighter.new()
	f.load_dict(d)
	return f

func describe() -> String:
	var ws: Array = []
	for w in weapons:
		ws.append(w.id)
	return "%s [%s] M%d A%d+ F%d+ B%d H%d N%d+ %s %s" % [name, type_id, move, aim, fight, body, health_max, nerve,
		",".join(ws), ",".join(gear + skills)]
