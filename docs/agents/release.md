# Release and RPM artifacts

- `.github/workflows/rpm.yml` runs the privacy scan, builds the RPM and SRPM in a Fedora container for each Fedora
  release of its matrix (`releases` job, one place: 44 and 45, both with KWin 6.8 in `updates`),
  and installs the RPMs in a fresh container of the same release over Fedora's own Quickshell 0.2. A release is
  published only when every build and install test of the matrix passed. Quickshell 0.3.2 is built by us, in the same job
  and after the same `dnf upgrade` as rekta-shell, so both stand on one Qt: `packaging/fedora/quickshell.spec` (name
  `quickshell`, release `1.rekta.qt<minor>%{?dist}` (the Qt minor of the build, from `%{_qt6_version}`, so a rebuild against a newer Qt is a newer package that dnf installs over the old one), which sorts above any other build of that version and of Fedora's 0.2, and below the
  next Quickshell release; the tarball from the project's own server, bound to its sha256 in `%prep`; no crash handler,
  as Fedora has no cpptrace). RPM turns its use of Qt's private API into `Requires: …(Qt_6.N_PRIVATE_API)`, so it
  installs only on the Qt it was built against. `ci-build.sh` copies every `quickshell*` and `rekta-shell*` binary
  RPM (debuginfo and debugsource excluded) and `ci-install-test.sh` installs every one it finds: a new sub-package
  needs no change there. `ci-release-assets.sh` writes `SHA256SUMS` and lists the release's files: every binary RPM and,
  of each package, the SRPM of the newest Fedora. The steps live in `packaging/fedora/ci-*.sh`,
  so the Fedora VM runs the same commands: there, `ci-build.sh` runs in a `git init` copy of the VM's `src/` (a `git archive`
  without `.git`) after `dnf install git`, as the workflow does before the checkout.
- Quickshell's RPMs and SRPM are kept in GitHub's own actions cache, so a run builds them only when something they stand
  on changed. `ci-build.sh --cache-key` prepares the container and names the key: the sum of `quickshell.spec` (which pins
  the tarball's sum), Fedora, the architecture and the exact `qt6-qtbase-devel` and `qt6-qtdeclarative-devel`.
  `ci-quickshell-cache.sh` notes each file's checksum when saving and uses a restored entry only with that key, those
  checksums, the name `quickshell*` and the spec's `Version`; otherwise the run builds Quickshell as without a cache.
  Only a push to `main` writes it; a tag and the rebuild of a release neither read nor write it. An entry that does not
  fit is never overwritten (cache keys are fixed): delete it with `gh cache delete <key>`.
- The RPM uses Fedora's own KWin and requires exactly the `kwin-libs` version it was built against
  (`%{_kwin_version}` from `kwin-devel`): KWin 6.8 loads an effect only when its plugin IID names KWin's own
  `major.minor.patch` and skips it otherwise. A Fedora KWin update is therefore held back by `dnf` until an RPM
  built against it is installed; `ci-install-test.sh` checks the pin.
- Build, install test, `rekta-update` and the Fedora VM use only `fedora` and `updates`, never `updates-testing`: it
  carries the next Qt, and Quickshell needs exactly the private-API symbols of the Qt it was built against. A Fedora
  Qt minor that comes after a release is not met by it: `rekta-update` then changes nothing
  until the release's RPMs are rebuilt against that Qt. Whether `dnf upgrade` holds Qt back until then is untried.
- `rekta-update` picks, by `rpm -E %fedora` and the architecture, every binary `rekta-shell*` and `quickshell` RPM of
  the newest release built for this Fedora (no fixed list; debuginfo, debugsource and SRPMs never), checks each against
  `SHA256SUMS` and installs them in one `dnf --refresh` call: dnf's solver alone decides on KWin, Qt and Plasma, the
  script has no checks of its own for them and only explains a refusal afterwards (KWin is named only when the numbers say so); `allow_downgrade=False` keeps dnf from downgrading them. The installed script first
  hands over to the newest release's own one, checked against `SHA256SUMS`, when that release is newer than the package; a copy run from
  anywhere else, a checkout's too, runs as it is and never hands over. For a Fedora the release has no RPMs for
  it says which it has, in one sentence, exit 1, before any RPM is downloaded. `rekta-update-checks-before-dnf`
  proves this with stubs (44, 45, 43, an invented sub-package, an older Quickshell, a system without Qt, a refusal by dnf).
- The packages rekta-shell does not require stand in `optional` in `rekta-update`; `rekta-update-checks-before-dnf` holds that list
  against the spec. Once rekta-shell is installed, an optional package is only updated where it is installed, so one that somebody
  removed stays away and never makes `--check` answer 100. A first install takes them all but `-tiling-krohnkite` (only with
  `--tiling`). A package that is new in a later version arrives with the update when rekta-shell requires it; a new optional one
  goes into `optional`, and only first installs and those who install it themselves get it.
- What is due, `rekta-update` reads from the RPMs' file names alone, so nothing is downloaded when all is current; a file name
  has a dot for every special character (`ci-safe-names.sh`), and installed versions are compared in that spelling. A version with `~` or an epoch would compare wrongly there; ours have neither.
- `rekta-update` speaks German on a German system, otherwise English: every sentence stands once in `words_de` and once in
  `words_en`, with the same keys. In a terminal the sentences go to standard output; in a pipe, a file and with `--json`
  standard output holds only `installed`, `available` and `result` (names and values are an interface, listed in `--help`) and
  the sentences go to standard error, without colour and without a line that changes. `tests/rekta-update.sh` (check
  `rekta-update-speaks`, bash and dash) compares every case word for word; it runs without a build:
  `sh tests/rekta-update.sh packaging/fedora/rekta-update dash cases.txt` also writes all outputs to `cases.txt`.
- Every push to `main` leaves the RPM and SRPM as a workflow artifact named
  `rekta-shell-<version>-fc<release>-<sha7>` (30 days; pull requests 7 days):
  `gh run download <run-id> -n <artifact name>`.
- Tags are `v` plus the spec's `Version` in tag form (`packaging/version.sh tag`; `ci-check-tag.sh` checks it). A tag
  publishes the GitHub release with the RPMs of every Fedora release (the file names carry `.fc44`/`.fc45`), one SRPM
  of each package (the newest Fedora's) and one `SHA256SUMS` over all of them; its notes are the annotated tag's message, and every
  `0.x.y` is a pre-release.
- Release schema (superseding the earlier 0.1.N one, which raised the patch number with every release, 0.1.1 to 0.1.5): the
  SemVer base stays until the maintainer raises it (a beta, 1.0, a large step). A pre-release on that base only appends date, time and commit: spec `Version: 0.1.5^20261122.1830gitabc1234`
  (Fedora Packaging Guidelines, "Versioning": the caret marks a post-release snapshot, so it sorts after
  `0.1.5` and before `0.1.6`), tag `v0.1.5+20261122.1830.abc1234` (git tags cannot hold `^`, so SemVer build metadata
  spells the same version). Date and time are UTC, so two releases of one day still sort by time. The hash is main's head
  before the release commit. The `release-schema` check proves the order base < pre-release < next pre-release < new base
  with rpm's own comparison.
- `scripts/release.sh [<base>] <notes-file> [--dry-run]` checks main and CI, sets the spec's `Version` (a pre-release
  without `<base>`, a new base `x.y.z` with it, which must be above the current one), commits, scans and
  tags with the notes as message (format in the script's header); it never pushes, it prints the two pushes. The notes need a
  short paragraph below the title and a German one under `## Auf Deutsch`: `rekta-update` shows it as what is new (the English
  one where the German is missing, as in older releases), and in full the points under `## Before you update on Fedora`, in German
  those below the paragraph of `## Auf Deutsch`.
  Stable releases (`1.0.0` and later) are set by the maintainer only.
- The `copr` job of `rpm.yml` is a second channel next to the GitHub release: after `release` on a `v*` tag,
  `packaging/fedora/ci-copr.sh build rpms <chroot>...` (CI only, not delivered) uploads the newest SRPM of Quickshell and then of
  rekta-shell with `copr-cli build`, which waits for each build and fails with it, so rekta-shell is never built after a
  failed Quickshell. COPR builds the binary RPMs again from the SRPM in its own chroots, signs them, and the spec works out
  the KWin and Qt versions there. The chroots are `fedora-<N>-x86_64` of the `releases` job's matrix, the one place to add a
  Fedora. The job needs the secrets `COPR_LOGIN` and `COPR_TOKEN` and the variables `COPR_USERNAME` and `COPR_TOKEN_EXPIRES`
  (the token's last day, `YYYY-MM-DD`; it lives 180 days, and the script warns 30 days before its end and fails after it);
  without the two secrets it prints a notice and succeeds, so forks and a repository without a COPR stay green. The
  secrets stand only in the one step's `env`; the script writes `~/.config/copr` itself (mode 600) and never prints a value.
  `ci-copr-builds-quickshell-before-rekta-shell` proves it with stand-ins for `dnf` and `copr-cli`. A failure in the job
  leaves the release as it is.
- A release runs only on the KWin and Qt minor it was built against, and rekta-shell's `Release` names both
  (`1.qt<minor>.kwin<version>%{?dist}`), so a rebuild of the same sources is a newer package for dnf and still sorts below
  the next release. `.github/workflows/copr-rebuild.yml` (daily and "Run workflow") keeps the newest GitHub release
  installable without anyone releasing: `packaging/fedora/ci-rebuild.sh stale` compares the names of its files with what
  `fedora` and `updates` offer, and when they differ calls `rpm.yml` with the release's tag, which builds
  that tag's sources and runs the same install test; only then `ci-rebuild.sh publish` puts the newer RPMs into the
  release, renews `SHA256SUMS` and removes what they replace, and the `copr` job follows. From the first change until the
  COPR build is done the release holds the file `rebuild-unfinished` (`ci-rebuild.sh finish` removes it): while it is there
  the next run does the rebuild again, so a run that broke off anywhere is finished. It needs no COPR secrets. A new
  KWin series (6.8 to 6.9) needs a new spec: it only warns. A release from before the names carried the mark is left
  alone. `release.sh` does not count this workflow's runs. `ci-rebuild-replaces-what-fedora-left-behind` proves it with
  stand-ins for `gh` and `docker`. ponytail: a failed rebuild or COPR build is tried again every day, without a limit.
  GitHub switches scheduled workflows off after 60 days without activity.
