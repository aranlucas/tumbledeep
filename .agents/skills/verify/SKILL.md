---
name: verify
description: Verify Tumbledeep after changes to dungeon generation, movement, multiplayer, combat or relics. Run the Godot headless checks, inspect playtest summaries and record any manual checks still needed.
---

# Verify Tumbledeep

Use Godot 4.8 from the repository root. Run in a temporary copy to keep imports, saves and logs separate from a developer's game.

## Prepare a clean copy

```sh
(
  set -eu
  run=$(mktemp -d)
  printf 'Temporary game directory %s\n' "$run"
  mkdir -p "$run/home" "$run/game"
  rsync -a --exclude '.godot/' --exclude '.git/' --exclude '.env*' game/ "$run/game/"
  export HOME="$run/home" XDG_CONFIG_HOME="$run/home/config"
  export XDG_DATA_HOME="$run/home/data" XDG_CACHE_HOME="$run/home/cache"
  godot --headless --path "$run/game" --import
  godot --headless --path "$run/game" -s tests/unstick.gd
  godot --headless --path "$run/game" -s tests/relics.gd
  godot --headless --path "$run/game" -s tests/grab.gd
  godot --headless --path "$run/game" -s tests/party.gd
  godot --headless --path "$run/game" -s tests/menu.gd
  godot --headless --path "$run/game" -s tests/forks.gd
  for size in 1 2 3 4; do
    godot --headless --path "$run/game" -s tests/playtest.gd -- "players=$size" runs=1 skill=0.6 seed=1
  done
)
```

Inspect the import log for missing assets and script errors. Fix these before interpreting playtest results.

## Review the simulation checks

Expect a nonzero wall count with zero stuck heroes, zero relic, fork, party and menu problems, and zero wrong grabs. Check for a summary for each party size. The playtest script can exit successfully even if a bot got stuck. Investigate any `STUCK` lines and record the seed, party size, floor and room. Win rates vary with game balance.

For a movement or multiplayer change, add `(cd "$run" && game/tests/playtest.sh runs=2 skill=0.6)` after the loop inside the subshell. For an input or rendering change, add `godot --path "$run/game"` in the same place. Check joining, leaving and camera framing on one screen. Report manual checks separately.

## Finish

Record the Godot version, commands, wall and relic results, and stalls by party size. Keep relevant logs for any failure. Remove only the temporary directory created for this run once its evidence is saved.
