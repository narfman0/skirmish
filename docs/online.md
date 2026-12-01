# Online play

People play one battle over the network: a server owns the battle, each player's client
shows it with the same screens as a local game. Any ruleset pack in the server's tree can be
hosted; the default is Turf. People can watch a game, and a
player who drops can come back to his seat.

## Run a server

```bash
tools/server_run.sh                 # ws://<every address>:47000
tools/server_run.sh 47010 bind=127.0.0.1 record=$HOME/games
```

It runs headless from this project (the same Godot, `server/server_main.gd`), as long as it
is not stopped. Options after the port: `bind=<address>`, `record=<dir>` (each finished game
written there as `<code>.json`: the ruleset, seed, setup, commands, events and the table,
enough to replay it with the pack's `replay`), `quit_after=<n>` (stop once n games have finished and
the players have left; used by the tests).

The server and both clients need the same ruleset pack and data (Turf's data packs and
tables are in the tree) to build the mirror of the battle (below) A table made for the
battle (setup `layout` `gen:<code>`) is made by the server; the clients get it with the
first snapshot like any table, and the record keeps it whole (`setup.layout`), so it
replays without the generator.

## Play

Menu, **Play online**: the server's address (`host`, `host:port` or a `ws://`/`wss://` URL;
remembered; the web build defaults to the page's own host on port 47000), an optional name,
then:

- **Host a game…**: the setup screen, where each side is *You*, *Computer* or *Other
  player*. The server rolls the seed (the field is ignored; random gangs come from it) and
  says it when the battle is over. A side for the other player waits for someone to join
  with the code shown; a game against the computer starts at once.
- **Join**: the code, or a tap on a game in **Games waiting for a player**.
- **Watch**: the code of a game; watchers see everything the players see and can't order.
- **Back to game ABCDE**: after the game was closed mid-battle, its seat is remembered
  (`user://online.json`) and this button takes it back.

Then it is the usual battle: deployment by hand, orders, previews, questions to the player
who is not active (Hit the dirt, Snap shot), asked on that player's screen only. The top bar says "(other player)" for the
other side and what the screen waits for ("waiting for the server", "the other player is
answering", "connection lost, trying to get back"). If the connection drops, the client
tries to come back by itself for about a minute and is sent what it missed; the other side
sees "away" and "back". The battle waits for a side that is away when it is that side's
decision. Saving to a file is a local game's (online, the server keeps the battle).

## How it is built

- **`game/net/`** (no ruleset in it): `NetProtocol` (messages, plain data), `NetLink` (one
  polled WebSocket), `RemoteSession` (a `GameSession`). No threads: everything is polled from
  the frame loop, so it runs in the web build.
- **`server/`**: `NetServer` (the listener, games by code, the protocol), `NetRoom` (one
  game: seats, tokens, watchers, the packets sent so far, the checks), `GameAdapter` (what a
  ruleset gives the server, as plain data), `PackAdapter` (any pack: it hosts the client's own `LocalSession` on the server and
  takes the pack's public snapshot), `server_main.gd`.
- **The mirror.** The screens ask previews synchronously (paths, range shading, odds,
  charges, deployment spots), which a socket can't answer in time. The server sends a
  *public snapshot* of the battle with every packet (and the table once); the client builds
  a copy of the battle from it (`LocalSession.mirror` with the pack the server names) and the
  previews and the check before sending a command run on the copy. The copy has no dice of
  the battle's: nothing it rolls counts, and it can't predict a roll. A new ruleset needs
  nothing here: its pack is the server's and the mirror's.
- **Commands go off at once.** `RemoteSession.submit` checks the command on the mirror
  (whose turn, the rules' own checks), sends it, and returns `{"ok", "sent"}`; the session is
  `busy()` until the server answers, and a refusal comes back as a notice. The screen takes
  no input while the session is busy.

## The protocol

JSON text messages over a WebSocket, each an object with `"op"`. Numbers that are whole
are read as integers (both ends), so a packet off the wire is value for value the packet
the server made. Version 1 (`NetProtocol.VERSION`); a client of another version is refused
when it hosts, joins, watches or comes back.

Client to server:

| op | fields | |
|---|---|---|
| `list` | | games waiting for a player |
| `host` | `v`, `setup` (the setup screen's config: `pack`, `teams`, `rosters`, `budget`, `layout`, `scenario`, `humans`, and `side`), `name` | a new game; you take `side` |
| `join` | `v`, `code`, `name` | the open seat of a game |
| `watch` | `v`, `code` | |
| `rejoin` | `v`, `code`, `token`, `seen` (optional: packets already had) | back to your seat |
| `cmd` | `seq`, `cmd` (a `GameSession` command) | |
| `leave` | | leave the game (the seat is kept for the token) |
| `ping` | `t` | answered by `pong` |

Server to client:

| op | fields | |
|---|---|---|
| `games` | `games`: `[{code, names, map, points (the budget), host, open_side}]` | |
| `seat` | `code`, `side` (-1 watching), `role` (`player`/`watcher`), `token` | |
| `lobby` | `code` | waiting for the other player |
| `start` | `code`, `side`, `ruleset`, `info` (names, humans, sides, map, budget; `seed` once over), `map` (the layout), `mirror` (public snapshot with the table), `state`, `seen` (packets so far), `away`, `names`, `question` (if one waits for you) | the game as it stands |
| `packet` | `n` (its number), `packet` (`{events, moves, dice, notes, state}`), `mirror` (public snapshot without the table), `seed` (once over) | to every seat and watcher |

Doors need nothing of their own in the protocol: a door shut as part of a move is the
command's `close`, every door's state is in the public snapshot (Turf's `state.doors`) and
in the view (`doors`), and a door opened or shut is an event with its cue.
| `question` | `q` (a `GameSession` question) | only to the side asked |
| `waiting` | `text` | the other player is being asked something |
| `result` | `seq`, `ok`, `error` or `waiting` | the answer to your `cmd` |
| `presence` | `away: [bool per side]`, `names` | a player left or came back |
| `error` | `error` | a request refused (bad code, full game, bad token, bad message) |

A game: host -> `seat`, `lobby`; join -> `seat`; both -> `start`, then `packet`s as the
battle goes (each player's own commands and the computer's steps), `question` to the side
asked, `result` to the sender. Back after a drop: `rejoin` with `seen` -> `seat`, the
packets missed, the question if one waits; without `seen` (a new client) -> `start`.

## What the server trusts, and what it doesn't

- **Nothing a client says about the battle.** The battle is built on the server from the
  setup, with data from the server's own packs and a seed the server rolls (a roster a
  client sends is checked by the pack like any other). A command is
  taken only from the seat whose turn it is (or, for an answer, the side asked), and then
  through the rules' own checks (`LocalSession.submit`, the pack's `submit`); a refused one
  changes nothing and is not logged. Watchers can't give commands. Tested in
  `tests/test_client_net.gd`.
- **What it never sends:** the dice (seed and generator state), the AI's dice and memory,
  the command log, anything the pack keeps out of its public snapshot, and
  the pending command while the other player is asked. The seed is told when the battle is
  over, so the result can be replayed.
- **What it does send that a player could use:** the whole board as a tabletop shows it
  (every gang, every fighter's state and gear, which the local game also
  shows face up).
- **Tokens** are 16 random bytes; whoever has a seat's token can take the seat (and the
  earlier connection is closed). Codes are 5 characters from 31, random.
- Limits: 200 games, 400 connections, 256 KB per client message, 40 messages a second per
  connection (then it is closed), a 10-second handshake, a game with nobody connected is
  closed after 30 minutes.

## What a public server would still need

Not done here, and it should not be put on the internet as it is:

- **TLS.** It speaks plain `ws://`. Put it behind a reverse proxy that ends TLS (`wss://`),
  or the browser build served over https will refuse to connect to it at all.
- **Accounts and abuse limits.** Anyone who reaches it can host 200 games and list them.
  It needs per-address limits, a cap on games per connection, and probably accounts or at
  least signed tokens that survive a restart.
- **Persistence.** Games live in memory: a restart loses them. Saving each room
  (the pack's save plus seats) to disk would let games survive it.
- **Clocks and forfeits.** A player can stall a game forever; there is no turn timer or
  concession.
- **Hidden information.** If the owner's own rules hide anything (cards in hand, hidden
  deployment), the public snapshot and packets must be filtered per side, not just once for
  everyone.
- **Versioning of the rules data.** Both clients need the same packs and layouts as the
  server; a mismatch is not detected yet (the mirror would measure on different data).
- **Private packs.** A server whose tree holds a pack marked `PRIVATE` would offer it; a
  public server should run from a tree without such packs.

## Checking it

```bash
timeout 900 tools/client_godot.sh --headless -s res://tools/run_tests.gd -- client_net
timeout 900 tools/client_godot.sh --headless -s res://tools/client_smoke.gd -- only=online
timeout 1500 tools/reach_net_play.sh          # a server and two windows under Xvfb
tools/reach_web_check.sh <dir> online         # Chromium hosts, Firefox joins (web build)
```
