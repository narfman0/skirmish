## The online protocol: JSON text messages over a WebSocket, each an object with an "op".
## Nothing here knows a ruleset: commands, events, questions, states and the table mirror
## are carried as plain data (see docs/online.md for every message).
##
## Plain data means numbers, strings, bools, arrays and string-keyed dictionaries. JSON
## turns every number into a float, so both ends pass what they send and what they get
## through plain(): whole numbers become ints, so a packet read off the wire equals the
## packet the server sent, value for value and type for type.
class_name NetProtocol
extends RefCounted

const VERSION := 1
## The port a server listens on when none is given.
const DEFAULT_PORT := 47000
## The biggest message either end accepts, in bytes (a game's opening message carries the
## table and every unit, tens of kilobytes; a command a few hundred bytes).
const MAX_MESSAGE := 4 * 1024 * 1024
## The biggest message a server takes from a client: commands, a setup with two lists.
const MAX_CLIENT_MESSAGE := 256 * 1024

static func encode(msg: Dictionary) -> String:
	return JSON.stringify(plain(msg))

## A message from text, or {} when it is not a JSON object with an "op".
static func decode(text: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary) or not (parsed as Dictionary).has("op"):
		return {}
	return plain(parsed)

## Vectors to arrays, whole floats to ints, keys to strings, recursively.
static func plain(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			var f: float = v
			if is_finite(f) and f == floorf(f) and absf(f) < 1e15:
				return int(f)
			return f
		TYPE_DICTIONARY:
			var out := {}
			for k in v:
				out[k if k is String else str(k)] = plain(v[k])
			return out
		TYPE_ARRAY:
			var out: Array = []
			for x in v:
				out.append(plain(x))
			return out
		TYPE_VECTOR2:
			return [plain(v.x), plain(v.y)]
		TYPE_VECTOR3:
			return [plain(v.x), plain(v.y), plain(v.z)]
		TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_STRING_ARRAY:
			return plain(Array(v))
		TYPE_STRING_NAME:
			return str(v)
		TYPE_OBJECT:
			return null
	return v

## A short code for a game: five letters and digits with nothing that reads like another.
const CODE_CHARS := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"

static func new_code(crypto: Crypto) -> String:
	var bytes := crypto.generate_random_bytes(5)
	var s := ""
	for i in 5:
		s += CODE_CHARS[bytes[i] % CODE_CHARS.length()]
	return s

## A player's secret for coming back to a seat: 16 random bytes as hex.
static func new_token(crypto: Crypto) -> String:
	return crypto.generate_random_bytes(16).hex_encode()

## A WebSocket address from what a person typed: "host", "host:port" or a full ws:// or
## wss:// URL.
static func url_of(address: String) -> String:
	var a := address.strip_edges()
	if a == "":
		a = "localhost"
	if a.begins_with("ws://") or a.begins_with("wss://"):
		return a
	if a.begins_with("http://"):
		a = a.substr(7)
	elif a.begins_with("https://"):
		return "wss://" + a.substr(8)
	if not a.contains(":"):
		a += ":%d" % DEFAULT_PORT
	return "ws://" + a
