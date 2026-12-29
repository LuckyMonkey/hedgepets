extends SceneTree

## Add-on visitors (scripts/fruit_unlocks.gd): the three Fruitstand pets stay locked until owned, and a lock never
## breaks or holds up the garden. FruitUnlocks.test stands in for the browser and go (nothing is asked of any server).
##   - locked: the pet never notices the garden, the garden page and captions don't promise it, the journal tells a
##     signed-in player where to unlock it, and tells a guest nothing
##   - owned: it comes like anyone else, and the journal stops listing it
##   - a pet that already lives here stays when the answer goes away (signed out, offline)
##   HEDGEPETS_FRESH=1 godot --headless --audio-driver Dummy --path . --script tools/checks/fruit_check.gd --fixed-fps 60
const ADDONS := {"Hedgerow": "hp-hedgerow", "Moonbeam": "hp-moonbeam", "Glimmer": "hp-glimmer"}


func _init() -> void:
	call_deferred("_run")


func _fail(msg: String) -> void:
	print("FAIL: ", msg)
	FruitUnlocks.test = null
	quit(1)


## Everyone but Gerald and Glimmer out of the picture while the visitor loop runs ("elsewhere": a state the loop
## leaves alone, see game_check), and back to "away" for the journal, which lists the away ones.
func _park(game: Node, on: bool) -> void:
	for k in game.pet_state:
		if not k in ["Gerald", "Glimmer"] and game.pet_state[k] == ("away" if on else "elsewhere"):
			game.pet_state[k] = "elsewhere" if on else "away"


func _visit(game: Node, times: int) -> void:
	_park(game, true)
	for i in range(times):
		game._notice_wait = 0.0
		game._visitors()
	_park(game, false)


func _run() -> void:
	Motion.speed = 0.0
	OS.set_environment("HEDGEPETS_FRESH", "1")
	# ---- the data: exactly these three are add-ons, with the ids the Fruitstand sells
	var found := {}
	for p: CharacterArtProfile in CharacterArtProfile.roster():
		if p.dlc != "":
			found[p.pet_name] = p.dlc
	if found != ADDONS:
		return _fail("add-on species are %s, expected %s" % [found, ADDONS])
	FruitUnlocks.test = {"who": "member", "ids": []}     # signed in, owns nothing
	var garden: Node = (load("res://garden.tscn") as PackedScene).instantiate()
	root.add_child(garden)
	await process_frame
	var game: Node = garden.game
	var glimmer: CharacterArtProfile = garden.roster.filter(func(q) -> bool: return q.pet_name == "Glimmer")[0]
	var others: Array = garden.roster.filter(func(q) -> bool: return q.dlc == "")
	if others.any(func(q) -> bool: return not FruitUnlocks.unlocked(q)):
		return _fail("a base-game pet is locked")
	for name: String in ADDONS:
		if game.pet_state[name] != "away":
			return _fail("%s should start away" % name)
	# ---- everything Glimmer needs to notice the garden, and room for it: locked, it still never comes
	var bed: Dictionary = game._dig(Vector2(1.5, 2.0))
	game._plant("lavender", bed, 0)
	var counts: Dictionary = game.garden_counts()
	if not game._met(glimmer.wants["notice"], counts) or not game.grows_for(glimmer):
		return _fail("the check's garden doesn't meet Glimmer's notice wishes: %s" % [glimmer.wants["notice"]])
	game._toast.text = ""
	_visit(game, 6)
	if game.pet_state["Glimmer"] != "away":
		return _fail("locked Glimmer noticed the garden (%s)" % game.pet_state["Glimmer"])
	if str(game._toast.text).to_lower().contains("firefly") or str(game._toast.text).contains("Glimmer"):
		return _fail("a caption promised the locked pet: " + str(game._toast.text))
	var page: String = game.story.page()
	if page.to_lower().contains("firefly") or page.contains("Glimmer"):
		return _fail("the garden page promises the locked pet:\n" + page)
	game._fill_journal()
	var journal: String = game._journal_text.text
	for want: String in ["🔒", "Hedgerow the European hedgehog", "Moonbeam the snowy arctic fox", "Glimmer the firefly", "[url=fruit]Fruitstand[/url]", "are add-on visitors"]:
		if not journal.contains(want):
			return _fail("the journal doesn't explain the locked visitors (missing %s)" % want)
	if not ADDONS.values().has(game._fruit_anchor):
		return _fail("the Fruitstand link has no card to open at")
	print("locked, signed in: stays away; journal: ", journal.substr(journal.find("🔒"), 230).replace("\n", " "))
	# ---- a guest (or no answer yet): still locked, and the journal doesn't send them to a shop they can't use
	for who: String in ["guest", ""]:
		FruitUnlocks.test = {"who": who, "ids": []}
		game._fill_journal()
		if str(game._journal_text.text).contains("🔒") or str(game._journal_text.text).contains("Fruitstand"):
			return _fail("the journal sends a %s to the Fruitstand" % ("guest" if who == "guest" else "player with no answer"))
		_visit(game, 1)
		if game.pet_state["Glimmer"] != "away" or FruitUnlocks.unlocked(glimmer):
			return _fail("Glimmer unlocked without an answer (who '%s')" % who)
	print("guest / no answer: locked, no Fruitstand line")
	# ---- owned: it comes like anyone else, and the journal lists only the other two
	FruitUnlocks.test = {"who": "member", "ids": ["hp-glimmer"]}
	_visit(game, 3)
	if game.pet_state["Glimmer"] == "away":
		return _fail("owned Glimmer never noticed the garden")
	game._fill_journal()
	journal = game._journal_text.text
	var line := journal.substr(journal.find("🔒"), 260)
	if not journal.contains("🔒") or line.contains("Glimmer") or not line.contains("Hedgerow") or not line.contains("Moonbeam"):
		return _fail("the journal's locked line is wrong once Glimmer is owned: " + line)
	print("owned: Glimmer is ", game.pet_state["Glimmer"])
	# ---- all three owned: no locked line at all; one left: the words are singular
	FruitUnlocks.test = {"who": "member", "ids": ["hp-glimmer", "hp-hedgerow"]}
	game._fill_journal()
	journal = game._journal_text.text
	if not journal.contains("Moonbeam the snowy arctic fox is an add-on visitor. Unlock it with Fruit") or game._fruit_anchor != "hp-moonbeam":
		return _fail("one locked visitor isn't worded for one: " + journal.substr(journal.find("🔒"), 200))
	FruitUnlocks.test = {"who": "member", "ids": ADDONS.values()}
	game._fill_journal()
	if str(game._journal_text.text).contains("🔒"):
		return _fail("the journal still shows a lock with everything owned")
	# ---- the answer goes away (signed out, offline): whoever already came stays
	game.pet_state["Glimmer"] = "resident"
	FruitUnlocks.test = {"who": "guest", "ids": []}
	_visit(game, 5)
	if game.pet_state["Glimmer"] != "resident":
		return _fail("a resident add-on pet was sent away when the answer went (%s)" % game.pet_state["Glimmer"])
	game._fill_journal()
	if not str(game._journal_text.text).contains("[b]Glimmer[/b]"):
		return _fail("the journal lost a resident add-on pet")
	print("answer gone: the resident stays")
	# ---- the real thing in the editor binary: everything unlocked, nothing asked
	FruitUnlocks.test = null
	if not FruitUnlocks.unlocked(glimmer):
		return _fail("the editor should have every pet unlocked")
	print("PASS fruit_check")
	quit(0)
