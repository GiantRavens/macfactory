# macfactory: disposable clean macOS virtual machines for installer testing

Run a command in a Mac that has never seen it, then throw that Mac away. For
testing installers and setup scripts the way a new user meets them: no
Homebrew, no Command Line Tools, fresh font registry, fresh app settings.
Projects can gate every `git push` on a clean-Mac run of their own test.

macOS and Mac are trademarks of Apple Inc. This project is not affiliated with,
sponsored by or endorsed by Apple.

```bash
brew install openai/tools/tart
git clone https://github.com/GiantRavens/macfactory && cd macfactory
./macfactory bootstrap --plan clean-mac-27.2   # what it will do, nothing yet
./macfactory bootstrap clean-mac-27.2          # macOS from Apple's restore image
./macfactory run --repo ~/code/myproject -- ./install.sh
./macfactory run --keep --repo . -- true       # leave the VM up to inspect it
./macfactory list
./macfactory clean                             # delete leftover qa-* clones
```

Needs an Apple-silicon Mac. `macvm` and `macvm-gate` are kept as aliases of
the old names.

## Apple software and images

macfactory contains no Apple software and distributes no disk images. You build
every image yourself, on your own Mac:

- **macOS comes from Apple.** `bootstrap` runs `tart create --from-ipsw latest`,
  which asks Apple's servers, through Apple's Virtualization framework, for the
  newest macOS restore image your Mac can virtualize. You then go through Setup
  Assistant yourself, and accept macOS's license there, as on a new Mac.
  Apple's macOS license allows running additional copies of macOS in virtual
  machines on a Mac you own, within limits it sets (currently two): read the
  license for your macOS version.
- **No Apple Account.** Setup Assistant asks you to sign in; skip it. An image
  signed in to your Apple Account, or your developer account, would carry it
  into every clone, and into any image you shared.
- **Command Line Tools need your own acceptance.** They are licensed under the
  Xcode and Apple SDKs Agreement. `prepare/clt-iterm2.sh` refuses to install
  them unless you set `APPLE_LICENSE_ACCEPTED=1`, which says you have read it.
- **Keep images private.** A built image contains macOS. Don't `tart push` one
  to a public registry or share it outside the Macs you are licensed to use it on.
- **Third-party shortcut.** `bootstrap --third-party` pulls a prebuilt base
  image (`alt=` in `images.lock`) published by Cirrus Labs instead of
  installing from Apple. It is faster and fully unattended, but it is their
  build under their terms, and it differs from a new Mac: Gatekeeper is off
  (use `run --gatekeeper on` for faithful tests), and it has extra settings
  (Screen Sharing on, Safari automation enabled).

The other software the prepare scripts download (iTerm2, Hammerspoon, Lua) is
fetched from its own official site at build time, pinned by version and,
where possible, by SHA-256. tart is under the Fair Source license
(FSL-1.1-ALv2); macfactory only calls it.

## How a run works

tart drives Apple's Virtualization framework. A run prints its plan first,
then: APFS-clones the golden image (instant, near-zero disk), boots it headless,
waits for an IP and SSH, optionally turns Gatekeeper on, copies the repo in by
tar over SSH (no `.git`, venvs or caches), runs the command in it, streams the
output, and deletes the clone. Each run logs to `$MACFACTORY_RUNS/<id>/`:
`plan.json`, `events.jsonl`, `vm.log`, `command.log`, `result.json`. The exit
status is the command's, or 2 if the VM never got far enough to run it.

SSH sessions start with a bare `PATH`; macfactory runs `path_helper` first, so
the command sees `/usr/local/bin` the way a new user's Terminal does.

## Settings

From the environment, else `~/.config/macfactory/config` (`KEY=value` lines):

| Setting | Default | Meaning |
|---|---|---|
| `TART_HOME` | `~/.tart` | where tart keeps images and clones (about 35 GB per image) |
| `MACFACTORY_RUNS` | `~/Library/Logs/macfactory` | run logs and `gate-history.jsonl` |
| `MACFACTORY_GOLDEN` | `clean-mac-27.2` | image `run` clones when `--golden` is not given |

If `TART_HOME` is on an external disk that is not mounted, macfactory refuses
to run rather than fill your internal disk.

## The image family

```
Apple restore image (ipsw:latest)
  clean-mac-27.2                pristine: Setup Assistant done, no Command Line Tools, no Homebrew
    clean-mac-27.2-clt-iterm2   + Command Line Tools + iTerm2
      clean-mac-27.2-hammerspoon  + Hammerspoon 1.1.1 + Lua 5.4.7
      qa-<run> ...              one per test, deleted after the run
```

`images.lock` records how each image is built: the base from Apple's restore
image (or a pinned third-party digest), each derived image from its parent and
a `prepare/` script. `macfactory bootstrap NAME` builds whatever is missing on
the way to `NAME`, printing the plan and checking license acceptance before it
downloads anything. To pin a macOS version, replace `ipsw:latest` with the URL
of an Apple restore image.

The base image's admin account is `admin` / `admin`, with passwordless sudo,
auto-login, no sleep and no screen lock (`prepare/base.sh`), so tests can
script it and GUI tests have a desktop. Gatekeeper and SIP stay on. The simple
password is acceptable because clones live on tart's private NAT network inside
your Mac and are deleted after each run. Watch a `--keep` clone with
`open vnc://admin:admin@<ip>`.

Images are snapshots, not live layers: a newer base does not update the images
built from it; rebuild them. `--save-as` shuts the guest down from inside
(`sync; shutdown -h now`) before saving: `tart stop` alone cuts power before
macOS flushes its last writes, which once left an empty `iTerm.app` in a
prepared image.

Privacy grants (Accessibility, Input Monitoring) cannot be baked into an image
while SIP is on: the system TCC database is read-only even with Full Disk
Access. Tests that need them should report UNVERIFIABLE, not FAIL.

## Gating pushes in a project

`macfactory-gate` runs a project's clean-Mac test on the exact commits being
pushed (a `git archive` of each pushed tip, so uncommitted edits can't make a
red commit look green). A project opts in with tracked files:

- `ci/macfactory.conf`: `GOLDEN=` image, `TEST=` command (default `ci/macos-test.sh`), `TIMEOUT=`
- `.githooks/pre-push`: finds `macfactory-gate` (`$MACFACTORY_GATE`, `PATH`, or a
  `macfactory` checkout next to the project) and execs it
- `.githooks/pre-commit`: the project's quick host-side checks
- `ci/install-hooks.sh`: sets `core.hooksPath=.githooks`

PASS lets the push go; a failed test or a broken VM run blocks it. A machine
that cannot run the test (Intel, Linux, no tart, image disk not mounted, image
not built yet) prints `VM tests SKIPPED: <reason>` and how to fix it, and lets
the push go unless `MACFACTORY_REQUIRED=1`. `MACFACTORY_SKIP=1` skips on
purpose. Every outcome is one line in `$MACFACTORY_RUNS/gate-history.jsonl`.

Projects using it: [klonk](https://github.com/GiantRavens/klonk)
(`clean-mac-27.2-hammerspoon`), retro-terminals (`clean-mac-27.2-clt-iterm2`).

## Limits

Apple silicon only. Linux can't host these guests: Apple-silicon macOS needs
Apple's framework, and Linux KVM runs only Intel macOS, which ended with
macOS 26. GitHub's hosted macOS runners can run a project's headless tier but
not nested macOS VMs.

## License

MIT, for the scripts in this repository only; see [LICENSE](LICENSE). It grants
nothing in macOS, the Command Line Tools or any other Apple software, and nothing
in the third-party software the prepare scripts download (tart, iTerm2,
Hammerspoon, Lua). Each is under its own license, which you accept yourself.
