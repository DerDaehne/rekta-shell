# QML code and tests

- QML tests have contact sheets, pictures for
  people, which render only on demand: `nix build .#contact-sheets -L` runs the tests once more
  and its result holds them, e.g. `icon-sheet.png`; the flake check never builds it, and
  the gate skips a test that only renders a sheet; `generator-tests` makes sure the
  generator stops on tokens it cannot map instead of dropping them.
- `shell/shell.qml` and `settings/shell.qml` set `QV4_GC_TIMELIMIT=0` with a Quickshell pragma (whole garbage collections): Qt 6.12.1 forgets
  live objects in its stepwise ones (QTBUG-152364). The QML tests read the value from there. It goes once nixpkgs and every Fedora built for
  have a Qt with the fix (expected in 6.12.2); a new Quickshell configuration needs it too.
- `%check` runs the QML tests against Fedora's Qt, which may be newer than the flake's: a test that
  puts words into a box asserts `truncated` (or that they fit) instead of trusting the text's length.
