class_name FruitUnlocks
extends RefCounted

## HedgePets visitors you unlock with Fruit on fridge.run (go.fridge.run/fruit/stand). A species with "dlc" in
## res://pets/species.json is locked until the player owns that Fruitstand add-on: it never notices the garden, the
## garden page and captions never promise it, it isn't among the wild ones in the woods, and the journal says where to
## unlock it. The game only asks go which add-ons this player owns (GET /api/fruit/owned?app=hedgepets, same origin,
## the player's own sign-in); buying happens on fridge.run, never in the game.
##
## The question never holds the garden up and never unlocks anything by accident:
##   - it is asked in the background (start(), then now and then while something is still locked); nothing waits on it
##   - only a good answer changes what is unlocked. Signed out (401): nothing unlocked. Any other failure (offline,
##     a server error, not JSON, a slow answer): the last good answer of this visit stands, which at first is nothing
##   - a pet that already came (noticed, visiting, living here) is never sent away by a lock; only "away" is gated
##   - guests, offline play and desktop builds: nothing unlocked, and the journal doesn't mention the Fruitstand
##     (it only does for a signed-in player, who can act on it). In the editor everything is unlocked, so the pets
##     can be worked on.

const URL := "/api/fruit/owned?app=hedgepets"
const ASK_EVERY := 60.0          # seconds, signed in with something locked: a purchase shows up within a minute
const ASK_SLOWLY := 600.0        # seconds, signed out, or still no answer after a few tries: don't keep knocking
const ASK_AGAIN := 30.0          # seconds, no answer yet: a slow device can miss the first one while the garden opens
const ASK_AGAIN_TRIES := 5       # that many quick tries, then slowly
## Checks only (tools/checks/fruit_check.gd): {"who": "member" | "guest" | "", "ids": [add-on ids]} stands in for
## the browser and go; null is the real thing.
static var test = null
static var _ids := PackedStringArray()
static var _who := ""            # "member" (go answered for a signed-in player), "guest" (401), "" (no answer yet)
static var _asked_at := -100000.0
static var _read_at := -100000.0
static var _tries := 0


## Once, when the garden starts: ask early, so the answer is there before the journal is opened.
static func start() -> void:
	if OS.has_feature("web"):
		ask()


static func ask() -> void:
	if not OS.has_feature("web"):
		return
	_asked_at = Time.get_ticks_msec() / 1000.0
	_tries += 1
	# One request at a time, given up after 15 s. window.__hpFruit = "who|id,id": written only from a good answer or a 401.
	var js := "(function(){try{if(window.__hpFruitBusy)return;window.__hpFruitBusy=1;var done=function(){window.__hpFruitBusy=0};" \
		+ "var c=new AbortController();setTimeout(function(){c.abort()},15000);" \
		+ "fetch(URL,{credentials:'same-origin',cache:'no-store',signal:c.signal}).then(function(r){if(r.status===401)return{guest:1,ids:[]};return r.ok?r.json():null})" \
		+ ".then(function(j){if(j&&Array.isArray(j.ids))window.__hpFruit=(j.guest?'guest':'member')+'|'+j.ids.filter(function(s){return typeof s==='string'&&/^[a-z0-9-]{1,40}$/.test(s)}).join(',')})" \
		+ ".then(done,done)}catch(e){window.__hpFruitBusy=0}})()"
	JavaScriptBridge.eval(js.replace("URL", JSON.stringify(URL)))


## Whether this pet may come: always, unless it is an add-on this player hasn't unlocked.
static func unlocked(p: CharacterArtProfile) -> bool:
	if p.dlc == "":
		return true
	if test != null:
		return (test.get("ids", []) as Array).has(p.dlc)
	if OS.has_feature("editor"):
		return true
	if not OS.has_feature("web"):
		return false
	_read()
	if _ids.has(p.dlc):
		return true
	var wait := ASK_EVERY if _who == "member" else (ASK_AGAIN if _who == "" and _tries <= ASK_AGAIN_TRIES else ASK_SLOWLY)
	if Time.get_ticks_msec() / 1000.0 - _asked_at > wait:
		ask()
	return false


## Whether to tell this player about the Fruitstand: only someone go answered for as signed in can unlock anything.
static func can_unlock() -> bool:
	if test != null:
		return str(test.get("who", "")) == "member"
	if not OS.has_feature("web"):
		return false
	_read()
	return _who == "member"


static func _read() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _read_at < 2.0:
		return
	_read_at = now
	var got := str(JavaScriptBridge.eval("window.__hpFruit||''"))
	if got.contains("|"):
		_who = got.get_slice("|", 0)
		_ids = got.get_slice("|", 1).split(",", false)
