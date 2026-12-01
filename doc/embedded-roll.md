# Embedding a rolled Dice runtime

For integrations that package Dice core and selected modules into a single
archive (including `dice-rs`), CMake can build an **opt-in object target**
without adding legacy dispatcher objects to the same archive:

```sh
cmake -S dice -B build-roll \
  -DDICE_TESTS=OFF -DDICE_BENCHMARKS=OFF \
  -DDICE_MODULE_DIRS=/path/to/craps/dice-extension \
  -DDICE_ROLL_CONFIG=/path/to/craps/dice-extension/roll/craps.dice \
  -DDICE_ROLL_IMPORT_PATHS=dice=/path/to/craps/dice-extension/roll \
  '-DDICE_ROLL_MODULES=self;pthread_create;malloc;fcntl'
cmake --build build-roll --target dice-roll-runtime
```

An empty `DICE_ROLL_MODULES` list builds only the configured core.\nThe CMake object target is `dice-roll-runtime`; generated files live in
`build-roll/dice-roll-runtime-dice/`. Its companion interface target is
`dice-roll-runtime-dice.h`.

The Roll configuration must import the module descriptions that correspond to
the compiled modules. The import path for externally maintained module
descriptions should use the `dice=` namespace, because `add_dice_mods`
assigns slots named `SLOT_DICE_<MODULE>`.

**Legacy and rolled runtime objects must not be combined in a single binary.**
For archive consumers, CMake generates `dice-roll-runtime-objects-<config>.txt`
in the build directory, listing the exact object paths for the selected target,
one per line. Use this list instead of scanning the build directory: a deselected
module can leave an object file behind during an incremental build.

Events, chains and slots are automatically numbered by Dice Roll from the
configuration, with no explicit numeric IDs. Consumer code must use the
generated header; Rust uses bindgen on that header. The old trace format
need not be compatible with a newly generated numbering scheme.

Leave callback support enabled for Rust subscribers registered with
`ps_subscribe`. Validate record/replay before enabling sealing.
