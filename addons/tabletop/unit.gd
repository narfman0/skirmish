## One unit on the table: who it is, whose it is and where it stands. A ruleset extends
## this with its own profile and state.
class_name TTUnit
extends RefCounted

var id := 0
var name := ""
var side := 0
## Table position in inches, seen from above.
var pos := Vector2.ZERO
## Height of the surface the unit stands on, in inches above the table (0 on the ground;
## a roof, a deck or an upper floor is higher). Two units may share a pos on two levels.
## One unit, one position: its models all stand at this level for now.
var elev := 0.0
var activated := false
## Off the table for good (destroyed, routed).
var removed := false
## On the table. False while it waits to be deployed or is held in reserve; such a unit is
## neither living nor ready until it is placed.
var deployed := true
var cost := 0
