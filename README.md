# macvm: disposable clean Macs for QA

Run a command in a Mac that has never seen it, then throw that Mac away. For
testing installers and setup scripts the way a new user meets them: no
Homebrew, no Command Line Tools, fresh font registry, fresh app settings.
Pin: notebook #315.

```bash
export TART_HOME=/Volumes/mjolnir-notebook/vms/tart   # macvm defaults to this
macvm list
macvm run --repo ~/Desktop/notebook/code/retro-terminals -- ./install.sh --no-fonts
macvm run --gatekeeper on --repo . -- 'tools/retro-preflight --json'
macvm run --keep --repo . -- true    # leave the VM up to inspect it
macvm clean                           # delete leftover qa-* clones
```

## How it works

Built on [tart](https://tart.run) (`brew install openai/tools/tart`; the project
moved from cirruslabs to openai in 2026, same repo). tart drives Apple's
Virtualization framework, so this runs **only on an Apple-silicon Mac**.

A run prints its plan first, then: APFS-clones the golden image (instant),
boots it headless, waits for an IP and SSH, optionally turns Gatekeeper back
on, copies the repo in by tar over SSH (no `.git`, venvs or caches), runs the
command in it, streams the output, and deletes the clone. Logs per run in
`/Volumes/mjolnir-notebook/vms/runs/<id>/`: `plan.json`, `events.jsonl`,
`vm.log`, `command.log`, `result.json`. Exit status is the command's, or 2 if
the VM never got far enough to run it.

## The golden image

`clean-mac-27.2`, pulled from `ghcr.io/cirruslabs/macos-golden-gate-vanilla:27.2`,
which Cirrus Labs builds with Packer from Apple's own 27.2 restore image
(template: `cirruslabs/macos-image-templates`, `vanilla-golden-gate.pkr.hcl`).
Pull a newer one with `tart clone ghcr.io/cirruslabs/macos-golden-gate-vanilla:<ver> clean-mac-<ver>`
and pass `--golden clean-mac-<ver>` (or set `MACVM_GOLDEN`).

**How it differs from a Mac straight out of Setup Assistant:** user
`admin` / password `admin`, auto-login, passwordless `sudo`, SSH and Screen
Sharing on, timezone GMT, no sleep, no screen lock, Safari automation enabled,
and **Gatekeeper off**. Use `--gatekeeper on` for faithful installer tests:
macOS 27's Gatekeeper kills quarantined downloaded binaries, and an image with
it off would hide that. It has no Homebrew and no Command Line Tools, so
`python3` is only Apple's stub that offers to install them, exactly as on a
new Mac.

The simple password is acceptable because clones live on tart's private NAT
network inside this Mac and are deleted after each run. Watch or poke at a
`--keep` clone with `open vnc://admin:admin@<ip>`.

## Image family

Each image is a frozen starting point; every clone inherits everything in it,
and whatever a test changes dies with its clone.

```
ghcr.io/cirruslabs/macos-golden-gate-vanilla:27.2   tart's download cache
  clean-mac-27.2                pristine: no Command Line Tools, no Homebrew
    clean-mac-27.2-clt-iterm2   + Command Line Tools + iTerm2 3.7.9
      clean-mac-27.2-hammerspoon  + Hammerspoon 1.1.1 + lua 5.4.7 (klonk)
      qa-<run> ...              one per test, deleted after the run
```

Derived images are built by scripts in `prepare/`, so they can be rebuilt on a
newer base with one command:

```bash
macvm run --golden clean-mac-27.2 --save-as clean-mac-27.2-clt-iterm2 \
  --timeout 2400 --repo prepare -- ./clt-iterm2.sh
```

They are snapshots, not live layers: pulling a newer vanilla image does not
update them. `--save-as` shuts the guest down from inside (`sync; shutdown -h
now`) before saving. `tart stop` alone cuts power before macOS flushes its
last writes; the first prepared image lost iTerm2 that way (an empty
`iTerm.app`), while the Command Line Tools, installed two minutes earlier,
survived.

## Gating commits and pushes in a project

`macvm-gate` runs a project's clean-Mac test on the exact commits being
pushed (a `git archive` of each pushed tip, so uncommitted edits can't make a
red commit look green). A project opts in with three tracked files:

- `ci/macvm.conf`: `GOLDEN=` image, `TEST=` command (default `ci/macos-test.sh`), `TIMEOUT=`
- `.githooks/pre-push`: finds `macvm-gate` (`$MACVM_GATE`, `PATH`, or `../macvm/`) and execs it
- `.githooks/pre-commit`: the project's quick host-side checks

`ci/install-hooks.sh` in the project sets `core.hooksPath=.githooks`. Results:
PASS lets the push go, a failed test or a broken VM run blocks it, and a machine
that cannot run macOS VMs at all (Intel, Linux, no tart, `TART_HOME` missing)
prints `VM tests SKIPPED: <reason>` and lets it go unless `MACVM_REQUIRED=1`.
Every outcome is one line in `$TART_HOME/../runs/gate-history.jsonl`.
Wired in so far: klonk (`clean-mac-27.2-hammerspoon`), retro-terminals
(`clean-mac-27.2-clt-iterm2`).

Privacy grants (Accessibility, Input Monitoring) cannot be baked into an image
while SIP is on: the system TCC database is read-only even with Full Disk
Access. Tests that need them should report UNVERIFIABLE, not FAIL.

## Rebuilding on another Mac

`images.lock` records where every golden image came from: the vanilla base
by registry digest, each derived image by its parent and `prepare/` script.
On any Apple-silicon Mac with tart installed:

```bash
export TART_HOME=/path/to/vms/tart        # needs about 50 GiB per image on disk
tart clone ghcr.io/cirruslabs/macos-golden-gate-vanilla@sha256:<digest from images.lock> clean-mac-27.2
./macvm run --golden clean-mac-27.2 --save-as clean-mac-27.2-clt-iterm2 \
  --timeout 2400 --repo prepare -- ./clt-iterm2.sh
```

Pulling by digest, not by the `:27.2` tag, matters: Cirrus Labs re-pushes
tags, so the tag can name a different image next month. When you move to a
newer base on purpose, update the digest in `images.lock` in the same commit.

## Storage and limits

VMs live on the mjolnir-notebook NVMe (APFS, so clones are copy-on-write); the
internal disk is too full for them. Plug the NVMe in first; macvm refuses to
run without it. Apple's licence allows two macOS VMs running at once per Mac.
Linux can't host these guests (Apple-silicon macOS needs Apple's framework; Linux
KVM runs only Intel macOS, which ended at 26), but futhark can orchestrate runs
over SSH and could host a private registry for golden images (`tart push`).
