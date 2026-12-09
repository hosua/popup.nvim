# Parity tests of popup.ui

- `scenarios/*.par`: what is driven (harness: the config's `scripts/parity/`, README there). Each runs on the OpenTUI reference and on this build.
- `goldens/<palette>/`: frames and traces captured **once** from the reference (`parity.py capture --target opentui ...`); palettes `pinned`, `real`, `light` (`light` only for the smoke scenarios).
- `overlay/`: config files the swap changes (`configs/danger.lua` calls `popup.ui`).
- `pending/` + `pending-goldens/`: scenarios whose kind is not ported yet (input fidelity, stacking). Reference goldens exist; the package that ports the kind moves the scenario into `scenarios/` and makes it pass. `run.sh` ignores them.
- Run: `NVIM_CONFIG_REPO=<lua-base config> bash tests/parity/run.sh [scenario.par ...]` (`PARITY_REPEAT=2` also fails flaky runs).
- `confirm-context.par` has no luv-callback case on purpose: the reference raised E5560 there (difference D7, covered by `tests/integration`).
