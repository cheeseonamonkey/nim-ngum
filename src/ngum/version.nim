## ngum/version — single source of truth for the package version.
##
## `ngum.nimble`, `VERSION`, and `ngumVersion` must agree; bump all three
## together. `tests/version_test.nim` fails when they drift.

const ngumVersion* = "0.4.0"
