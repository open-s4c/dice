# Embedding a rolled Dice runtime

For integrations that package Dice core and selected modules into a single
archive (including dice-rs), CMake exposes independent object targets sharing
one generated configuration:

```sh
cmake -S dice -B build-roll \
  -DDICE_TESTS=OFF -DDICE_BENCHMARKS=OFF \
  -DDICE_MODULE_DIRS=/path/to/craps/dice-extension \
  -DDICE_ROLL_CONFIG=/path/to/craps/dice-extension/roll/craps.dice \
  -DDICE_ROLL_IMPORT_PATHS=dice=/path/to/craps/dice-extension/roll
cmake --build build-roll --target \
  dice-roll-core dice-roll-self dice-roll-pthread_create dice-roll-malloc dice-roll-fcntl
```

The core target is `dice-roll-core`; generated files live in
`build-roll/dice-roll-core-dice/`. Its companion interface target is
`dice-roll-core-dice.h`. Every available module catalog `dice-<module>.o` in
the built-in module directory or a registered module directory has a
`dice-roll-<module>` object target. These targets are excluded from the
default build; request just the core and the modules you need. Their
implementations use the same generated header and module slots.

The Roll configuration must import the module descriptions that correspond to
the compiled modules. The import path for externally maintained module
descriptions should use the `dice=` namespace, because `add_dice_mods`
assigns slots named `SLOT_DICE_<MODULE>`. Unselected module declarations
may remain in the configuration.

**Legacy and rolled runtime objects must not be combined in a single binary.**
Archive consumers can query CMake's File API (codemodel v2) for artifacts of
`dice-roll-core` and the selected module targets in the active configuration.
Use only these object paths; a previously selected module may still have
object files in the build tree. Link all selected objects into the final
binary, including strong module handlers, rather than relying on ordinary
archive extraction of weak callback fallback definitions.

Events, chains and slots are automatically numbered by Dice Roll from the
configuration, with no explicit numeric IDs. Consumer code must use the
generated header; Rust uses bindgen on that header. The old trace format
need not be compatible with a newly generated numbering scheme.

Leave callback support enabled for Rust subscribers registered with
`ps_subscribe`. Validate record/replay before enabling sealing.
