# macfactory

macfactory builds fresh macOS virtual machine images and uses them to test
software installation as a step in your build and test pipeline.

Every Mac a developer uses every day has quietly gathered the things their
software depends on: Homebrew, Apple's Command Line Tools, fonts, settings,
permissions granted months ago and long forgotten. An installer that works on
such a Mac can still fail on the first Mac a new user unpacks, and the developer
may be the last person to find out. macfactory closes that gap in two parts.
First, it builds a small family of clean images, starting from Apple's own
restore image, and records how each one was made so it can be built again on
any Apple-silicon Mac. Second, for each test it makes a throwaway copy of one of
those images, installs and tests your software inside it, reports the result,
and deletes the copy, so every test begins just as clean as the first.

The pipeline step is a git pre-push hook. Before a push leaves your Mac,
macfactory tests the exact commits being pushed in a fresh machine, and a commit
that would break a fresh install is stopped there. It runs on your own Mac
rather than on a hosted CI service because macOS virtual machines need Apple
silicon, and the hosted macOS runners cannot run a virtual machine inside
themselves. A project's quick checks can still run on those hosted runners, and
klonk and retro-terminals do both. You can also run a single test by hand
whenever you like.

macOS and Mac are trademarks of Apple Inc. This project is not affiliated with,
sponsored by or endorsed by Apple.

## Getting started

You need a Mac with Apple silicon, because only Apple's own Virtualization
framework can run macOS as a guest, and it runs only there. macfactory uses
[tart](https://github.com/openai/tart) to talk to that framework.

```bash
brew install openai/tools/tart
git clone https://github.com/GiantRavens/macfactory && cd macfactory
./macfactory bootstrap --plan clean-mac-27.2   # show what would be done, and do nothing
./macfactory bootstrap clean-mac-27.2          # build the first image from Apple's restore image
./macfactory run --repo ~/code/myproject -- ./install.sh
./macfactory run --keep --repo . -- true       # leave the virtual machine running so you can look inside
./macfactory list                              # show your images and any leftover test machines
./macfactory clean                             # delete leftover test machines
```

The commands were once called `macvm` and `macvm-gate`, and those names still
work.

## Apple's software, and yours

macfactory contains no Apple software, and it does not hand out disk images.
You build every image yourself, on your own Mac, from software Apple gives you
directly. This keeps the arrangement honest for everyone: Apple's software
reaches you from Apple, under Apple's terms, and you accept those terms
yourself.

When you run `bootstrap`, it asks Apple's servers, through Apple's
Virtualization framework, for the newest version of macOS your Mac can run as a
guest. Then you go through Setup Assistant by hand, exactly as you would with a
new Mac, and you accept the macOS license there. That license allows you to run
additional copies of macOS in virtual machines on a Mac you own, within limits
it sets out. At the time of writing the limit is two, but you should read the
license that comes with your own version of macOS.

When Setup Assistant asks you to sign in with an Apple Account, skip that step.
An image that was signed in would carry your account into every copy made from
it, and into any image you ever shared.

Some images also need Apple's Command Line Tools, which are licensed under the
Xcode and Apple SDKs Agreement. macfactory will not install them until you set
`APPLE_LICENSE_ACCEPTED=1`, which is your statement that you have read that
agreement and accept it. It checks this before it downloads anything, so you
never find out halfway through a long build.

A finished image contains macOS, so keep it to yourself. Please do not push one
to a public registry or share it beyond the Macs you are licensed to use it on.

If you would rather not wait for the installation, `bootstrap --third-party`
downloads a ready-made base image that Cirrus Labs publishes instead. It is
faster and needs no hands, but it is their build, offered under their terms,
and it differs from a new Mac in a few ways. Gatekeeper is turned off in it, so
use `run --gatekeeper on` when you want a faithful test, and it has Screen
Sharing and Safari automation turned on.

The other programs the build scripts install, iTerm2, Hammerspoon and Lua, are
downloaded from their own official sites at build time, pinned to a version and,
where possible, checked against a known SHA-256 checksum. tart is published
under the Fair Source License (FSL-1.1-ALv2), and macfactory only calls it.

## What happens during a run

A run begins by printing its plan, so you can see what is about to happen before
anything does. Then it makes a copy of the image you chose. Because Macs use the
APFS file system, this copy takes almost no time and almost no disk space: the
copy shares the original's data until something in it changes. macfactory starts
the copy without a window, waits until it can reach it over SSH, and, if you
asked, turns Gatekeeper on. It then copies your project inside, leaving out
`.git`, virtual environments and caches, runs your command there, and shows you
the output as it arrives. When the command finishes, the copy is deleted.

Each run keeps a record in `$MACFACTORY_RUNS/<id>/`: the plan, a log of each
step, the virtual machine's console, your command's output, and the result. The
exit status is your command's own, or 2 if the virtual machine never got far
enough to run it.

An SSH session starts with a smaller `PATH` than Terminal does, so macfactory
runs Apple's `path_helper` first. Your command then finds programs in
`/usr/local/bin` just as it would in a new user's Terminal window.

## Settings

macfactory reads its settings from the environment first, and then from
`~/.config/macfactory/config`, a file of `KEY=value` lines.

| Setting | Default | What it controls |
|---|---|---|
| `TART_HOME` | `~/.tart` | where tart keeps images and test machines, about 35 GB for each image |
| `MACFACTORY_RUNS` | `~/Library/Logs/macfactory` | where run records and `gate-history.jsonl` are kept |
| `MACFACTORY_GOLDEN` | `clean-mac-27.2` | the image `run` uses when you do not name one with `--golden` |

If you keep `TART_HOME` on an external disk and that disk is not connected,
macfactory stops and tells you, rather than quietly filling your internal disk.

## The family of images

Each image begins as a copy of the one above it, with something added:

```
Apple restore image (ipsw:latest)
  clean-mac-27.2                Setup Assistant done; no Command Line Tools, no Homebrew
    clean-mac-27.2-clt-iterm2   adds the Command Line Tools and iTerm2
      clean-mac-27.2-hammerspoon  adds Hammerspoon 1.1.1 and Lua 5.4.7
      qa-<run> ...              one copy for each test, deleted when it ends
```

The file `images.lock` records how each image is made. The first comes from
Apple's restore image, or from a pinned third-party image if you choose that
route, and each of the others comes from its parent and a script in `prepare/`.
When you ask `bootstrap` for an image, it builds whatever is missing along the
way. If you want a particular version of macOS rather than the newest, replace
`ipsw:latest` with the web address of an Apple restore image.

The first image has one account, named `admin` with the password `admin`. It
can use `sudo` without a password, it logs in automatically, and it never
sleeps or locks its screen (`prepare/base.sh` does this), so that tests can
control it and tests with a graphical interface have a desktop to work on.
Gatekeeper and System Integrity Protection stay on, as they are on any new Mac.
So simple a password is safe here because these machines live on a private
network inside your own Mac and last only as long as one test. To watch a
machine you kept with `--keep`, open `vnc://admin:admin@<ip>`.

An image is a snapshot, not a live layer. When a newer base image arrives, the
images built from the old one do not change, so you rebuild them. When
macfactory saves a new image, it asks macOS inside the machine to shut itself
down first. Simply stopping the machine cuts the power before macOS has written
its last changes to disk, and that once left a saved image with an empty
`iTerm.app`.

Some permissions, such as Accessibility and Input Monitoring, cannot be built
into an image while System Integrity Protection is on, because the database that
records them cannot be changed even by an administrator. A test that needs one of
these permissions should report that it could not verify the feature, rather
than report a failure.

## Testing before every push

`macfactory-gate` runs a project's clean-Mac test on the exact commits you are
about to push. It tests a fresh export of each commit, so a change you have not
committed can never make a broken commit look as if it passed. A project takes
part by keeping a few files in its repository:

- `ci/macfactory.conf` names the image (`GOLDEN=`), the test command (`TEST=`,
  which defaults to `ci/macos-test.sh`) and a time limit (`TIMEOUT=`).
- `.githooks/pre-push` finds `macfactory-gate`, either through
  `$MACFACTORY_GATE`, on your `PATH`, or in a `macfactory` folder next to the
  project, and hands the push to it.
- `.githooks/pre-commit` runs the project's quick checks on your own Mac.
- `ci/install-hooks.sh` tells git to use those hooks.

If the test passes, the push goes ahead. If the test fails, or the virtual
machine breaks down, the push stops. Some machines cannot run the test at all,
because they are not Apple-silicon Macs, or tart is missing, or the image's disk
is not connected, or the image has not been built yet. On those machines
macfactory says plainly that the test was skipped, explains how to make it run,
and lets the push go ahead, unless you have set `MACFACTORY_REQUIRED=1`. Setting
`MACFACTORY_SKIP=1` skips the test on purpose. Every outcome is written as one
line in `$MACFACTORY_RUNS/gate-history.jsonl`, except when the disk that holds
`MACFACTORY_RUNS` is not connected: then the outcome is only printed.

A push made over ssh, from a scheduled job or by an agent often runs with a
`PATH` that leaves out Homebrew. When tart is not on the `PATH`, the gate also
looks in `/opt/homebrew/bin` and `/usr/local/bin`, says which tart it used, and
runs the test with it.

[klonk](https://github.com/GiantRavens/klonk) uses this gate with
`clean-mac-27.2-hammerspoon`, and retro-terminals uses it with
`clean-mac-27.2-clt-iterm2`.

## Limits

macfactory needs a Mac with Apple silicon. Linux cannot host these machines,
because macOS for Apple silicon runs only under Apple's own framework, and the
Linux virtual machines that once ran macOS ran the Intel version, which ended
with macOS 26. GitHub's hosted macOS runners can run a project's quick checks,
but they cannot run a macOS virtual machine inside themselves.

## License

The scripts in this repository are released under the MIT License; see
[LICENSE](LICENSE). That license covers these scripts and nothing else. It
grants no rights in macOS, in the Command Line Tools or in any other Apple
software, nor in the other programs the build scripts download, such as tart,
iTerm2, Hammerspoon and Lua. Each of those has its own license, which you accept
yourself.
