# yuugo's Repo

Tweaks by yuugo for jailbroken Apple TVs and iOS devices. The repo is served from GitHub Pages at
**https://yyuuggoo.github.io/repo/**. The landing page there lists the packages and has a copy button.

## Add the repo

In PurePKG, open Browse, choose Add Repo, and paste:

```
https://yyuuggoo.github.io/repo/
```

Or open `purepkg://addrepo/https://yyuuggoo.github.io/repo/` on a device that has PurePKG.

Packages in the repo:

- **Screen Saver Clock** (`com.yuugo.screensaverclock`): a configurable clock on the tvOS screensaver, with a settings app.

Tested on tvOS 26.6.1, Apple TV HD, palera1n (rootful) with ElleKit. Rootless is not tested.

---

# Developer notes

This repository is both the tweak workspace and the APT repo. `docs/` is what GitHub Pages serves.

Jailbreak tweak workspace built on [Theos](https://theos.dev).

**Primary target: Apple TV HD on palera1n, rootful.** The iOS tweak is also built as a sample.

Sample tweaks:

- `tweaks/HelloTV`: tvOS 12.4 SDK, `%ctor` log in PineBoard. Rootful by default. Architecture `appletvos-arm64`.
- `tweaks/HelloiOS`: iOS 16.5 SDK, hooks SpringBoard `applicationDidFinishLaunching:`. Rootless by default.

## Setup

Requires Theos at `~/theos` (or set `THEOS`), the patched SDKs in `$THEOS/sdks`, Xcode, GNU make 4
(Homebrew `make`), `dpkg-deb`, and `ldid`.

```sh
. ./env.sh          # works from bash or zsh; sets THEOS, puts gnu make and .venv/bin on PATH
```

## Install to the Apple TV HD (palera1n, rootful)

The Apple TV is reached over the network over SSH. Replace the placeholder with the Apple TV's IP address:

```sh
THEOS_DEVICE_IP=<apple-tv-ip> make -C tweaks/HelloTV package install
```

Use SSH key authentication. Do not put device passwords in the Makefiles, scripts or this README.
Theos prompts for the password if key auth is not set up.

## Build

```sh
scripts/build.sh all                       # every tweak under tweaks/
scripts/build.sh HelloTV                   # one tweak
scripts/build.sh HelloiOS THEOS_PACKAGE_SCHEME=   # extra make args are passed through
```

Packages are written to `tweaks/<Name>/packages/`. The script stops at the first failing tweak.

## New tweak

```sh
scripts/new-tweak.sh tvos MyTV    com.yuugo.me com.apple.PineBoard
scripts/new-tweak.sh ios  MyTweak com.yuugo.me                  # filter defaults to com.apple.springboard
```

This copies the matching sample into `tweaks/<Name>`, excluding build output, and renames and
substitutes the name, package id (`<prefix>.<lowercase name>`) and filter. It refuses to overwrite
an existing directory. Edit the `Maintainer`/`Author` lines in `control` before publishing.

## Rootless vs rootful

- Rootful (`/` prefix): `THEOS_PACKAGE_SCHEME=` (empty). This is the default for tvOS (`HelloTV`) and the
  target for the Apple TV HD on palera1n. tvOS packages use `Architecture: appletvos-arm64`.
- Rootless (`/var/jb` prefix, `iphoneos-arm64` packages): `THEOS_PACKAGE_SCHEME=rootless`. This is the
  default for `HelloiOS`.

Each tweak sets its default in its `Makefile` with `?=`, so the environment or the command line can
override it. Run `make clean` (or `scripts/build.sh`, which cleans) when switching schemes.

## Installing to an iOS device over SSH

For iOS devices, set the connection in the environment, not in files:

```sh
THEOS_DEVICE_IP=<device-ip> THEOS_DEVICE_PORT=22 make -C tweaks/HelloiOS install
```

For a device reached over USB, forward its SSH port with `iproxy` in a separate terminal:

```sh
iproxy 2222 22
THEOS_DEVICE_IP=127.0.0.1 THEOS_DEVICE_PORT=2222 make -C tweaks/HelloiOS install
```

## Viewing logs

Both samples log with `NSLog` (`[HelloTV] loaded in ...`, `[HelloiOS] loaded`). On the device these go to
the system log. Read them from a Mac with Console.app (select the device, search for `HelloTV` or
`HelloiOS`), or with `idevicesyslog` from libimobiledevice if you have it installed.

## Frida

Frida is pinned in `requirements.txt` (`frida==17.32.1`, `frida-tools==14.13.2`) and lives in `.venv/`.

Recreate the venv:

```sh
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
```

`env.sh` puts `.venv/bin` first on `PATH`, so `frida` resolves to 17.32.1 after sourcing it. The device
needs a `frida-server` of the same version (17.32.1). The global Frida 16.3.3 is left in place for
objection.

Basic commands:

```sh
frida-ls-devices                       # list devices
frida-ps -Uai                          # list USB apps and processes
frida -U -n SpringBoard -l script.js   # attach to SpringBoard and load a script
```

### Apple TV (over SSH)

`frida-server` listens only on the Apple TV itself, so open a tunnel and leave it running:

```sh
ssh -N -L 127.0.0.1:27142:127.0.0.1:27042 root@<apple-tv-ip>
```

Then, in a second terminal:

```sh
frida-ps -H 127.0.0.1:27142
frida -H 127.0.0.1:27142 -n PineBoard -l script.js
```

Keep the Mac and Apple TV on the same Frida version. To remove it from the Apple TV:
`ssh root@<apple-tv-ip> dpkg -r re.frida.server`.

Frida 17 removed the bundled ObjC bridge from the core runtime, so custom bindings must load it
themselves. The `frida` CLI REPL still provides it.

## ScreenSaverClock (clock overlay + settings app)

`tweaks/ScreenSaverClock` is one package (0.2.0) with two parts:

- The tweak (`Tweak.x`, `Shared/`): overlays a clock on the tvOS screensaver in PineBoard.
  Position (9 presets), fine offset, font, weight, size, time and date formats, colour, opacity,
  shadow and burn-in drift are all configurable. Default is top right.
- The settings app `Screen Saver Clock` (`App/`, bundle id `com.yuugo.screensaverclock.settings`):
  installed to `/Applications/ScreenSaverClockSettings.app`. Left pane: settings. Right pane: a live
  preview on a 1920x1080 canvas, with the area of Apple's description text marked.

Settings live in `/var/mobile/Library/Preferences/com.yuugo.screensaverclock.plist`. The app writes
it directly and atomically (no `NSUserDefaults`), then posts the Darwin notification
`com.yuugo.screensaverclock.changed`, and the tweak updates visible clocks live. "Show screen saver
now" posts `com.yuugo.screensaverclock.preview`.

Build and test:

```sh
tweaks/ScreenSaverClock/tests/run_tests.sh          # Foundation unit tests on the Mac
scripts/build.sh ScreenSaverClock                    # the .deb (tweak + app)
python3 tweaks/ScreenSaverClock/scripts/make_app_artwork.py tweaks/ScreenSaverClock/App/Assets.xcassets   # regenerate artwork
```

Icon: `actool` cannot compile the tvOS asset catalog on a Mac without the tvOS simulator runtime. In that
case `scripts/build_app_assets.sh` prints a WARNING and ships flat fallback icons (`App/Fallback`) instead
of the layered `Assets.car`. Set `SSC_REQUIRE_ACTOOL=1` to make that a build error.

Entitlements (`App/Entitlements.plist`), needed only because the app writes a plist outside its own container:

- `platform-application`: marks the app as a system (platform) application, installed in `/Applications`.
- `com.apple.private.security.no-sandbox`: not confined by the app sandbox, so it can write
  `/var/mobile/Library/Preferences`.
- `com.apple.private.security.no-container`: not given a private data container, so its files are not
  redirected.

Maintainer scripts (`layout/DEBIAN/`): `postinst` runs `uicache -p` on the app, `prerm` and `postrm` run
`uicache -u`, all guarded with `|| true`. Removing the package keeps the user's settings file.

Not yet verified on a device: the screensaver overlay, the preview request (it needs the manager's
activation path to have run once), the layered icon, and the install/removal scripts.

## Publish a tweak

`scripts/publish.sh <tweak>` builds the tweak, copies its `.deb` into `docs/debs/`, copies its depiction
files into `docs/depictions/<package>/`, and regenerates the index. It never commits or pushes.

A tweak that can be published needs:

- `control` with a `Package` id under your own prefix (`com.yuugo.*`). `com.example.*` is refused.
- `repo/details.md` (depiction text), `repo/icon.png` (512x512), and `screenshot.png` at the tweak root.
  Optional: `repo/changelog.md`.
- A version bump for every release. A version already in `docs/debs/` with different contents is refused.
  Rebuilding the same source is accepted.

The build uses `SSC_REQUIRE_ACTOOL=1`, so a tweak with a missing layered icon fails instead of shipping the flat
fallback. `scripts/update-repo.sh` regenerates the index on its own. It signs `Release` only when
`REPO_GPG_KEY` is set. Without it the repo is unsigned and stale signatures are removed.

After publishing, review and push with the git commands `publish.sh` prints.

## Layout

```
env.sh                 sourced environment (THEOS, PATH, .venv)
requirements.txt       pinned Frida versions
scripts/build.sh       build one or all tweaks
scripts/new-tweak.sh   scaffold a tweak from a sample
scripts/publish.sh     build a tweak and add it to the repo in docs/
scripts/update-repo.sh regenerate Packages, Release, index.html and depiction pages
scripts/repo_index.py  repo generator (stdlib Python plus dpkg-scanpackages)
docs/                  the APT repo served by GitHub Pages (debs/, depictions/, index.html)
tweaks/HelloTV/        tvOS sample (Apple TV HD, palera1n rootful)
tweaks/HelloiOS/       iOS sample
```
