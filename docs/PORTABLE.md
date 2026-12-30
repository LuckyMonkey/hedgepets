# HedgePets as a portable container

The Godot web export behind nginx. HedgePets has no server part, so it is also a GitHub Pages site: https://luckymonkey.github.io/hedgepets/. That is the better home; this image is for a machine without Pages.

## Build

    infrastructure/portable/portable-build.sh hedgepets --with web=build/web      # in fridge-go; makes portable-hedgepets:<commit>

The recipe is `Containerfile` in this repository. The script also scans the finished image for secrets, databases and private paths.

## Run

    docker run -d --name hedgepets --read-only --tmpfs /tmp:mode=1777 --cap-drop ALL --security-opt no-new-privileges \
      --memory 64m -p 127.0.0.1:8080:8080 portable-hedgepets:<commit>

The export itself is made outside the image: run `tools/deploy_web.sh` up to its upload step (Godot 4.7.2), then hand `build/web` over.

| Setting | Default | What |
|---|---|---|
| `PORT` | 8080 | where it listens; health is `/healthz` |
| `BASE_PATH` | `/hedgepets` | where the game is served; empty for the top |

Saves live in the player's browser, so a different address starts with an empty garden.

## What it cannot do away from home

- **Play events**: `/telemetry` accepts and drops them.
- **The survey, How to play and the guest check** (`/hedgepets/feedback`, `/howto`, `/play`) are pages of go.fridge.run and are not here.

## Proof

Glacier (2 CPUs, 4 GB), 30 December 2026 UTC, with a read-only root, no capabilities, the memory limit above, empty data
and a network with no way out (`portable-prove.sh hedgepets <image>`): the page, the engine (40 MB) and the game (43 MB) answered; ready after 680 ms, 2 MiB idle, 11 MiB peak, about 145 MB to download. The game itself was not played: no browser was used.
