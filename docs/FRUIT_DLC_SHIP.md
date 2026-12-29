# HedgePets Fruit DLC: ready to ship (not shipped)

Written 2026-12-29 on branch `fruit-dlc-ship`. The owner decided on 2026-12-28: "HedgePets Fruit DLC: finish and ship
it." This branch gets it ready and stops before production. Nothing here is live: the game is not deployed, nothing
is merged to `main` in either repository, and the Fruitstand still keeps the three add-ons as drafts.

## What it is

Three add-on visitors, unlocked with Fruit (fridge.run's play currency) at the Fruitstand:

| Pet | Animal | Add-on id | Draft price | Comes for |
|---|---|---|---|---|
| Hedgerow | European hedgehog | `hp-hedgerow` | 300 Fruit | a brush pile; a fern and a leaf pile; two grown ferns |
| Moonbeam | snowy arctic fox | `hp-moonbeam` | 300 Fruit | a tidied garden; asters; asters in flower and rocks |
| Glimmer | firefly | `hp-glimmer` | 200 Fruit | lavender; a puddle; lavender in flower and a lawn chair |

- **Game** (this repo): the three are species with `"dlc"` in `pets/species.json`. `scripts/fruit_unlocks.gd` asks
  go which add-ons this player owns (`GET /api/fruit/owned?app=hedgepets`, same origin, the player's own sign-in).
  A locked pet never notices the garden. Buying happens on fridge.run, never in the game.
- **go** (`LuckyMonkey/fridge-go`, branch `fruit-hedgepets-dlc`): the three products in
  `src/data/fruit_catalog.json` lose `"status": "draft"`. The route, the purchase and the Pantry were already built
  and live (Fruit 0.4); only the draft switch kept the three off the stand.

The base game is unchanged for anyone who unlocks nothing: same roster, same garden. Nothing decays, nothing is
urgent, and no pet is ever taken away.

## What a player sees

- **Signed in, nothing unlocked:** the journal's "Around the neighbourhood" ends with one line: "🔒 Hedgerow the
  European hedgehog, Moonbeam the snowy arctic fox and Glimmer the firefly are add-on visitors. Unlock one with Fruit
  at the Fruitstand on fridge.run and it can find your garden like anyone else." The link opens
  `go.fridge.run/fruit/stand#<the first locked pet>` in a new tab. The garden page and the captions never promise a
  locked pet, and it is not among the wild ones in the woods.
- **Fruitstand:** a section "HedgePets visitors" with three cards: the emoji (🦔 🦊 ✨), the name, "Add-on · " and
  the about line, the price and Buy (or "You need N more Fruit"). After buying: "In your Pantry"; the Pantry card
  says "Unlocked in HedgePets" with an "Open HedgePets" button.
- **After buying:** within a minute (or on the next load) the pet can notice the garden when its wishes are met,
  like any other. The journal lists only what is still locked.
- **A guest, signed out, offline, a desktop build, GitHub Pages:** nothing is unlocked and the journal does not
  mention the Fruitstand. A pet that already came stays.

## Release steps, in order

Do the game first. If the catalogue goes first, people can buy something the live game does not have yet.

1. **Owner's calls** (see the end): prices, the Fruitstand copy, Glimmer's look from the captures.
2. **Game: merge.** Pull request `fruit-dlc-ship` -> `main` in `LuckyMonkey/hedgepets`. Merging `main` starts the
   GitHub Pages export (`.github/workflows/pages.yml`); on Pages the ownership question gets no answer, so the three
   stay locked there and the journal says nothing about them.
3. **Game: deploy.** `scripts/telemetry.gd` `VERSION` is already bumped to `2026.12.29a` (bump it again if the deploy
   is on a later day or is repeated). On the laptop, in the merged checkout:
   `DEPLOY_NOTE="Three add-on visitors: Hedgerow, Moonbeam, Glimmer" tools/deploy_web.sh`
   It compiles the woods, bakes, exports, uploads to `fridge:/srv/apps/hedgepets/web`, restarts the `hedgepets`
   container and pings the owner's phone. Read its output for `ERROR` and `SHADER ERROR`.
   (`tools/deploy_web.sh --build-only` stops after the export; the dry run below used it on the fridge.)
4. **Game: verify,** signed in as the owner at `https://go.fridge.run/hedgepets/?v=2026.12.29a`:
   - the garden loads and plays as before;
   - `https://go.fridge.run/api/fruit/owned?app=hedgepets` answers `{"app":"hedgepets","ids":[],"objects":[]}`
     (and 401 in a private window);
   - the journal ends with the 🔒 line naming all three (until step 5 its link opens a Fruitstand without those
     cards, so do step 5 straight after);
   - in a private window as a guest (captcha pass): no 🔒 line, the game plays;
   - `go.fridge.run/hedgepets/telemetry/report` shows version `2026.12.29a`.
5. **go: merge and deploy.** Pull request `fruit-hedgepets-dlc` -> `main` in `LuckyMonkey/fridge-go` (two commits:
   the catalogue with its tests, and one How to play line that can be dropped on its own). Deploy go the usual way.
   Nothing in the data changes: the catalogue is a file in the repository, `var/fruit.db` is untouched.
6. **Fruitstand: verify.** `https://go.fridge.run/fruit/stand` shows "HedgePets visitors" with Hedgerow 300,
   Moonbeam 300, Glimmer 200. Buying one is the owner's own choice with his own Fruit; nobody is given Fruit or an
   add-on for the test. If he buys one: the Pantry shows "Unlocked in HedgePets", the owned route lists its id, and
   in the game the 🔒 line drops that pet within a minute.
7. **Afterwards:** a line in go's `changelog.md` (suggested: "**HedgePets has three add-on visitors:** Hedgerow the
   hedgehog, Moonbeam the arctic fox and Glimmer the firefly. Unlock one with Fruit at the Fruitstand and it can find
   your garden like any other hedgepet. The garden is whole without them."), the wiki's `guides/hedgepets.md`, and
   `AGENTS.md` here still says the roster is closed at 47 (see the owner's calls).

## Rollback

- **Take the add-ons off sale (go only, quick):** put `"status": "draft"` back on the three products (or revert the
  go merge) and deploy go. They leave the Fruitstand and cannot be bought; anyone who already bought one keeps it
  (the Pantry and the owned route do not look at `status`). `ops/tests/fruit.php` checks this switch.
- **Take the game back:** check out the previous `main` (`8cc4aaa`) and run `tools/deploy_web.sh` again, after taking
  the add-ons off sale. Not rehearsed: a save in which an add-on pet already lives in the garden would be opened by a
  build that does not know that pet. The loader skips unknown pets' states, but the other saved lists that name pets
  (introductions, variants seen, followers, the bucket) were not tried against it.
- Nothing in either change migrates data, so there is nothing to restore.

## What was tested

All of this ran on the fridge on 2026-12-28/29, one Godot at a time under `nice -n 15` with the machine busy
(load 8 to 20), Godot 4.7.2 headless with `--audio-driver Dummy`, `HEDGEPETS_FRESH=1`, a private HOME, fresh
worktrees with no bake cache, 600 s allowed per check. "main" is `origin/main` `8cc4aaa`; "branch" is this branch.

| Check | main | branch | Note |
|---|---|---|---|
| `game_check` | PASS | PASS (twice) | same last line: appeal 5, guests 3, gap 11.0 |
| `story_check` | PASS | PASS (twice) | |
| `descriptions_check` | PASS | PASS | |
| `pet_parity_check` | PASS, 48 pets, 48 identical | PASS, 51 pets, 51 identical (twice) | baked and live builds agree for the three new pets |
| `perch_check` | PASS | PASS (twice) | Glimmer is a small bird-plan pet, so it perches like Lantern |
| `nursery_check` | PASS | PASS | also the check that no lore name appears |
| `den_check` | PASS | PASS | |
| `collect_check` | PASS | PASS | |
| `determinism_check` | true (371 leaves) | true (371 leaves) | |
| `fruit_check` (new) | - | PASS (twice) | locked, guest, no answer, owned, one left, all owned, answer gone |

No check failed or timed out on either side. "Twice": once early, once after Glimmer's final look. The checks run
once (descriptions, nursery, den, collect, determinism) ran on the same code, some while a tried-out look for
Glimmer was in the data; none of them depends on one pet's leaves. Both worktrees imported with exit 0.

- **The browser snippet** that asks go (`scripts/fruit_unlocks.gd`), run under Node with a stand-in `fetch`: 17 of 17
  cases. Owns two; owns none; 401; 500; a sign-in page instead of JSON; network failure; `ids` not a list; `fetch`
  throwing; each from an empty start and after an earlier good answer; and a second ask while one is out sends no
  second request. Only a good answer or a 401 changed what was unlocked.
- **go** (`fruit-hedgepets-dlc`): `ops/tests/fruit.php` in a throwaway `fridge-php:8.6-gd` container with no
  network, its own copy of the code and a fresh `var/fruit.db`: main 75 pass, 1 fail; branch 78 pass, 1 fail. The
  one failure ("an offer that hasn't started can't be bought") is the same on main: the test depends on the date
  and has failed since 1 December. The very first run of main's copy stopped at the next line with an uncaught
  "already in your Pantry"; two re-runs did not. Not looked into further; it is not in this change.
  To repeat it: copy `public src tests scripts agents changelog.md ops/tests` into an empty folder with `var/sessions`,
  then `docker run --rm --network none -u $(id -u) -v <folder>:/gotest -e GO_ROOT=/gotest fridge-php:8.6-gd php /gotest/ops/tests/fruit.php`.
- **Glimmer's look:** captured on the fridge in the pet viewer, front and behind, before and after, beside
  Hedgerow, Moonbeam, Lantern and Vesper: `docs/acceptance/glimmer_before_after.png`. The fridge has no display
  and no Xvfb; the captures ran Godot under Xvfb with Mesa llvmpipe inside the existing `frown-headless` image
  (nothing installed). To repeat on a machine with a display or Xvfb:
  `PETS=Glimmer,Hedgerow,Moonbeam,Lantern,Vesper xvfb-run -a -s "-screen 0 1080x1920x24" godot --audio-driver Dummy --rendering-driver opengl3 --path . --script tools/capture/capture_new_pets.gd`
  (pictures in `/tmp/hedgepets-views`; `SPECIES_FILE=<old species.json> OUT_TAG=_before` for the before picture).
- **Web export dry run:** `tools/deploy_web.sh --build-only` on the fridge at commit `3c4ba14`, exit 0 in 695 s:
  woods compiled (8.1 MB, "compiled used: true"), shadows baked (garden 109 shapes, woods 10), startup cache baked
  ("round trip: 1837 / 1837 entries identical", 24.3 MB), Web preset and Woods Pack exported ("DONE" twice).
  `build/web` is 97 MB: `index.pck` 43.2 MB, `index.wasm` 39.5 MB, `woods.pck` 17.6 MB, exactly one
  apple-touch-icon in `index.html`. The fridge lacked two things the script needs, supplied without installing
  anything: the Web export template (`web_nothreads_release.zip` and `version.txt` copied from the laptop into a
  private HOME) and Xvfb (the same container as the captures, behind an `xvfb-run` stand-in on the PATH).
  The script only prints the last three export lines, so an earlier `ERROR` line would not have been seen.
  The export was not loaded in a browser.

## Where things are (fridge, until the release is done)

- `~/work/hedgepets-fruit`: this branch's worktree, with the dry run's `build/web` (97 MB) and the two caches
  (33 MB, git-ignored). The build is from `3c4ba14`; only documents changed after it. It can be the release build
  if the releaser prefers not to build on the laptop, but `deploy_web.sh`'s upload step was not tried from the fridge.
- `~/work/hp-fruit-job`: check logs and summaries (`main*`, `dlc*`), `export.log`, the capture and export helpers
  (`capture.sh`, `export.sh`, `bin/`, `xvfb-wrap.sh`) and the private HOME with the export template.
- Remove both when the release is done: `git worktree remove` from `~/work/hedgepets-tat4d`, then the job folder.

## What was not tested

- **The game in a real browser.** Nobody has seen this build run: not on the laptop, not on a phone. The ownership
  question was exercised as its browser snippet under Node with made-up answers and as game logic with a stand-in,
  never as the exported game talking to go. Step 4 above is the first real test.
- **A real purchase end to end** (Fruitstand -> Pantry -> owned route -> the pet arrives). The go side is covered by
  `ops/tests/fruit.php` on a throwaway database; nothing was bought anywhere, and no Fruit was given to anyone.
- **Glimmer on a phone, and in the garden at garden distance.** The captures are the pet viewer under a software
  renderer. Whether it reads as a firefly is the owner's eye to judge; it has no light.
- **Rollback of the game** over a save that already has an add-on pet (see Rollback).
- **The dev copy** (`dev.fridge.run/hedgepets`): not used. It would be the place to rehearse step 4 without touching
  production: `infrastructure/HEDGEPETS_DEV.md` in fridge-go.
- **go pages by hand:** the Fruitstand section and the How to play line were not opened in a browser (the How to
  play file passes `php -l`; its page test `hpt.php` needs go's test servers and was not run).
- **Checks left out on purpose** (not about species or visitors, or known to be unreliable): `life_check` (flaky),
  `collision_check` (borderline, random), `foliage_bake_check`, `woods_clip_check`, `world_editor_check` (fail on a
  fresh worktree), and the woods/sky/motion/hide/grab/stuck/yard checks.

## The owner's calls

1. **Prices:** Hedgerow 300, Moonbeam 300, Glimmer 200 Fruit are the drafts' numbers (the catalogue's own note calls
   its prices "test values"). The welcome grant is 100 Fruit, so no new member can afford one without gifts or Wild
   Fruit. A price is changed by adding a new offer (`hp-hedgerow@2`), never by editing `@1` once it has been used;
   before release `@1` is unused and can simply be edited.
2. **Fruitstand copy and art:** the about lines call Hedgerow "her", Moonbeam "him" and Glimmer "it"; the game never
   says. The cards use emoji (Moonbeam's is 🦊, the red fox; Glimmer's is ✨). Captures of the real pets could
   replace them, but dlc cards only draw an emoji today.
3. **Glimmer's look:** `docs/acceptance/glimmer_before_after.png`. Fuller and tidier, still a small golden-olive
   ball with no light of its own. If a firefly must glow, that is new art (a part of its own), not a tweak.
4. **The roster rule:** `AGENTS.md` says the roster is closed at 47, and these are three more animals. This branch
   treats them as add-on visitors outside that roster (`docs/GARDEN.md` says so) and leaves the rule's wording to
   the owner.
5. **The pet viewer** (`/hedgepets/?viewer`) shows every pet, the locked ones too. Left as it is (a free look, not a
   visit); say if locked pets should be hidden there.
6. **The How to play line** on go (its own commit): keep, reword or drop.
