## One WebSocket connection, polled: connect, send a message, take what came in. Used by the
## client (RemoteSession) and by the server for each player (NetServer), so both ends read
## and write messages the same way. No threads: poll() does the work, from a frame loop or
## a test's loop, which is what lets the web build use it.
class_name NetLink
extends RefCounted

var peer: WebSocketPeer
var url := ""
## Messages that could not be read (not JSON objects with an "op").
var bad := 0
var _was_open := false

func _init(p: WebSocketPeer = null) -> void:
	peer = p if p != null else WebSocketPeer.new()
	_limits(peer)

static func _limits(p: WebSocketPeer) -> void:
	p.inbound_buffer_size = NetProtocol.MAX_MESSAGE
	p.outbound_buffer_size = NetProtocol.MAX_MESSAGE
	p.max_queued_packets = 4096

## Starts connecting. Returns "" or why not.
func open(address: String) -> String:
	url = NetProtocol.url_of(address)
	close()
	peer = WebSocketPeer.new()
	_limits(peer)
	_was_open = false
	var err := peer.connect_to_url(url)
	return "" if err == OK else "can't connect to %s (%s)" % [url, error_string(err)]

func is_open() -> bool:
	return peer.get_ready_state() == WebSocketPeer.STATE_OPEN

func is_connecting() -> bool:
	return peer.get_ready_state() == WebSocketPeer.STATE_CONNECTING

func is_closed() -> bool:
	return peer.get_ready_state() == WebSocketPeer.STATE_CLOSED

## Was it ever open (to tell a refused connection from a dropped one)?
func was_open() -> bool:
	return _was_open

func send(msg: Dictionary) -> bool:
	if not is_open():
		return false
	return peer.send_text(NetProtocol.encode(msg)) == OK

## Sends text already encoded (the server sends one packet text to every seat).
func send_text(text: String) -> bool:
	if not is_open():
		return false
	return peer.send_text(text) == OK

## Does the socket's work and returns the messages that came in, in order.
func poll() -> Array:
	peer.poll()
	var out: Array = []
	if is_open():
		_was_open = true
	while peer.get_available_packet_count() > 0:
		var pkt := peer.get_packet()
		var m := NetProtocol.decode(pkt.get_string_from_utf8())
		if m.is_empty():
			bad += 1
			continue
		out.append(m)
	return out

func close(code: int = 1000, reason: String = "") -> void:
	if peer.get_ready_state() in [WebSocketPeer.STATE_OPEN, WebSocketPeer.STATE_CONNECTING]:
		peer.close(code, reason)
