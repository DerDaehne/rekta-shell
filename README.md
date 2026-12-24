# rekta-shell

**A calm desktop for KDE Plasma 6, drawn strictly after [Rekta Design](https://rekta.design).**

rekta-shell takes the place of Plasma's panel and launcher with something quieter: a
Start that opens as a full-screen panorama of live tiles, a slim app bar, notifications
that rise from behind it and sink back, a side panel for sound and connections, and a
lock screen in the same language. Everything underneath stays KDE: KWin manages your
windows, Plasma's services keep running, and your apps and settings work as before.

It is for people who love what Plasma can do but want a desktop that steps out of the
way. Straight lines and plain words instead of chrome, large and very readable type,
colour only where something needs you, and motion that always shows where a thing
comes from and where it goes. The shell aims to be as fast and fluid as possible with
the smallest footprint it can manage: QML on [Quickshell](https://quickshell.org), a
few small KWin effects, no extra daemons.

rekta runs as a session of its own, next to Plasma. Pick it when you log in; Plasma
stays exactly as it was.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/start-dark.webp">
  <img src="docs/img/start-light.webp" alt="The Start: running windows, pinned live tiles and today's notifications side by side in one panorama">
</picture>

> **Beta.** rekta-shell is young and moves fast. It is good enough for a working day,
> but expect rough edges and read [Status](#status) before you switch.

## A look around

<table>
  <tr>
    <td width="50%">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/img/desktop-dark.webp">
        <img src="docs/img/desktop-light.webp" alt="A window on the desktop, a notification standing above the app bar, the playing track at the bar's leading end">
      </picture>
      <br>The app bar, with a notification just risen from behind it.
    </td>
    <td width="50%">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/img/all-apps-dark.webp">
        <img src="docs/img/all-apps-light.webp" alt="All apps as tiles, A to Z, in sections by letter">
      </picture>
      <br>All apps, A to Z. Type a letter to jump.
    </td>
  </tr>
  <tr>
    <td width="50%">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/img/search-dark.webp">
        <img src="docs/img/search-light.webp" alt="Search in the Start after typing one letter: matching apps as tiles, more apps, settings pages and commands as rows">
      </picture>
      <br>Start typing to search apps, windows, settings and commands.
    </td>
    <td width="50%">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/img/lock-dark.webp">
        <img src="docs/img/lock-light.webp" alt="The lock screen with a large clock, the password field, the count of new notifications and what is playing">
      </picture>
      <br>The lock screen.
    </td>
  </tr>
  <tr>
    <td width="50%">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/img/panel-dark.webp">
        <img src="docs/img/panel-light.webp" alt="The side panel with sound output and input, volume and mute, and a row for each app that plays">
      </picture>
      <br>The side panel: sound, with a row for each app that plays.
    </td>
    <td width="50%">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/img/notifications-dark.webp">
        <img src="docs/img/notifications-light.webp" alt="The notification centre listing five notifications by time">
      </picture>
      <br>The notification centre.
    </td>
  </tr>
</table>

Light or dark follows your system; these pictures follow your browser.

## What it does

The shell speaks German for now, in Rekta's lower case; the words in quotes below are
what you see on screen.

### The Start

- **Opens on Meta**, or with a swipe up from the bottom edge of a touch screen, or three
  fingers up on a touchpad. Your windows step back as the Start rises in,
  section after section from the front; it follows your finger when you swipe.
- **One panorama, scrolled sideways:** running windows, pinned apps, "heute" (what is
  playing and the newest notifications) and "zuletzt" (files you opened lately). A strip
  at the top shows where you are and takes you there.
- **Live tiles.** Pinned apps come in four sizes and show what is new: the count of
  unseen notifications, and on a wide tile the track a player is playing. News peeks in,
  the way Rekta's tiles tell it.
- **Pin, size and unpin** from a tile's menu (right click, long press or the Menu key), or
  in the settings app; every change can be undone.
- **"alle apps":** every app as a tile, A to Z, in sections by letter. Type a letter to
  jump there.
- **Search by typing.** Apps whose name matches become tiles, the best one wide; more
  matches, open windows, system settings pages and the shell's own commands follow as
  rows. A calculation shows its result; when nothing matches, the search offers to ask
  the web.

### The app bar

- A slim bar along the bottom edge with the clock and the date; a press shows the month,
  with week numbers.
- **Status words appear only when something differs** from the usual: muted, do not
  disturb, a microphone in use, a screen being shared. The last two stand in the error
  colour, because they concern your privacy.
- The bar's leading end shows what is playing. Volume, microphone, brightness and keyboard-layout
  keys turn the clock into a level for a moment.
- **"im hintergrund"** holds the apps that live in the tray, with their menus.

### Notifications

- A notification rises from behind the bar, waits, and goes back behind it into the
  count. Act on it, dismiss it, or reach it with Meta+Shift+N.
- The centre ("meldungen", Meta+N) lists them by time. Swipe one away or press its ×;
  "rückgängig" (undo) brings it back.
- Open notifications outlive a restart of the shell. They are kept in the session's runtime
  directory, in memory and readable by you alone: until your last session ends, or the next
  rekta session starts.
- **Do not disturb** for as long as you want, for an hour or until tomorrow; the bar
  counts down.
- Banners for states that need you, such as a disk running full.

### The side panel

- "steuerung" opens with Meta+A, a swipe in from the right edge, or three fingers left on
  a touchpad.
- Sound output and input with volume and mute, and a row for each app that plays.
- Wi-Fi networks and Bluetooth devices in place, with a sheet for a network's password.
- What is playing, with its controls, and a quick switch for dark mode; below them a tile
  for each area that opens its level: sound, network, Bluetooth, do not disturb (for how
  long), the battery with its state and the time left or until full, and the session (power profile, lock, session actions).

### Lock screen and session

- Rekta's own lock screen, shown by Plasma's screen locker in the rekta session only: a
  large clock, the count of new notifications, what is playing, and "benutzer wechseln"
  (switch user) beside unlock.
- Ctrl+Alt+Delete opens the session bar: lock, switch user, log out, restart, shut down.
  Logging out, restarting and shutting down wait five seconds, so you can still change
  your mind.

### Motion with meaning

- Every movement follows Rekta's motion rules: places turn in and out like pages, the
  Start rises in section by section, new rows arrive and old ones leave, tiles peek when their
  news changes, and virtual desktops turn like a turnstile.
- Small KWin effects carry the motion that belongs to the windows: they step back behind
  the Start, glide to their places when they are tiled, maximised or restored, turn with the desktops, and a held
  Meta key is noticed.
- Set KDE's animation speed to instant, and everything is immediate; other speeds do not change the shell's motion.

### Keyboard, touch and touchpad

- Everything works from the keyboard. Hold Meta, or press `?`, to see the key map.
- Meta+Tab or Alt+Tab, held, shows the windows you used last as live tiles side by side; Tab or the arrows move
  along, letting go brings the marked one to the front, Escape leaves everything as it was.
- Touch: swipe up from the bottom edge for the Start and draw it down to close it; swipe
  in from the right edge for the side panel; long-press for a tile's menu.
- Touchpad: three fingers up and down for the Start, left and right for the side panel.
- Controls carry names for screen readers, and a key that changes a level announces the
  new value.

### Make it yours

- "rekta einstellungen", the settings app: the theme (light, dark, dusk or black; light and
  dark switch Plasma's colour scheme like the panel's "dunkel", dusk shows its light or dark
  variant as that scheme is), more contrast, less transparency, the ground behind the windows
  (plain, the tile echo, the picture "sky", which brings the theme dusk and its accent, a
  muted rose or the sky's blue-grey, or a picture of your own, which Rekta's advice measures
  once as you choose it: a busy one or one that tints the glass gets a hint and stays), what
  Escape does in the search, the pinned apps and whether "zuletzt" shows.
- More contrast makes every text pair 7:1 and the glass opaque; less transparency turns
  the glass solid and blurs nothing behind it.
- Your system's configuration sets the defaults; each user's own settings file wins over
  them, and the shell follows changes while it runs.

### Actions over D-Bus

The shell lists what it can do on the session bus as `rekta.Actions1`: its own commands
(dark mode, do not disturb, the key map, mute, volume, the session actions) and the
desktop actions of installed apps, such as a browser's "new private window". `ListActions`
returns them with names and icons, `Invoke` runs one. Logging out, restarting, shutting
down and switching user only open the session bar, focused on that action; they never
act on their own.

```sh
busctl --user call rekta.Actions /rekta/Actions rekta.Actions1 ListActions
```

Beside its actions the shell offers its state as `rekta.State1` on the same object: the look,
do not disturb and its end, the surfaces that show, the one that holds the keyboard, the kind
of toast that stands and the count of unseen notifications. Only states, never content: no
notification text or sender, no window title, no app. `PropertiesChanged` names what changed;
`GetAll` reads it all at once.

```sh
busctl --user call rekta.Actions /rekta/Actions org.freedesktop.DBus.Properties GetAll s rekta.State1
```

## Try it

**For a first look, without installing anything** (Nix with flakes, inside a Wayland
desktop): run the shell in a KWin of its own, in a window on your desktop. It builds the
shell first, then starts with its own home directory and session bus and leaves your
desktop alone.

```sh
nix run github:DerDaehne/rekta-shell#nested -- --window
```

It is a look, not a session: none of your apps are there, the Start stands open while no
window is, and Meta stays with your own desktop. The app bar and the side panel answer
the pointer; the side panel shows your machine's real network and Bluetooth state but
changes nothing.

**On NixOS** with Plasma 6: add the flake, import `nixosModules.default` and set
`programs.rekta-shell.enable = true;`. Your display manager then offers "rekta" beside
"Plasma". See [Installation on NixOS](#installation-on-nixos).

**On Fedora** with Plasma 6.8: install the RPMs; Quickshell 0.3 comes with them. See
[Installation on Fedora](#installation-on-fedora).

## Status

rekta-shell is a beta: it is meant to carry a working day on Plasma 6.8, but it is
young. What to expect:

- **German only.** The shell's words are German, in Rekta's lower case; there are no
  translations yet.
- **Plasma 6.8 and Quickshell 0.3.** The KWin effects are built for one exact KWin
  release; the Fedora package pins it.
- **Not there yet:** a clipboard history, desktop widgets, icons on the desktop, and a Rekta login screen; your display manager's
  greeter stays as it is.
- **Density** is compact unless you choose otherwise: the shell does not detect touch
  screens yet, so on a touch device pick "bequem" (comfortable) in "rekta einstellungen"
  (place "aussehen", group "abstände").
- Things will change between versions, including settings.

Problems and ideas are welcome as
[issues](https://github.com/DerDaehne/rekta-shell/issues).

## Rekta Design

rekta-shell is one implementation of [Rekta Design](https://rekta.design), a platform-neutral
design language for apps, desktop-first, on the web and native: tiles, panoramas, words before icons,
straight edges and motion with meaning. Its specification and tokens live at
[github.com/DerDaehne/rekta-design](https://github.com/DerDaehne/rekta-design). The
shell takes every colour, size, duration and curve from Rekta's tokens at a pinned
release, and it differs on purpose only where an ADR says so.

## Installation on NixOS

On NixOS with Plasma 6, import the NixOS module and enable it. The display
manager then offers the session "rekta" beside "Plasma"; Plasma itself stays
as it is.

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    rekta-shell = {
      url = "github:DerDaehne/rekta-shell";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nixpkgs, rekta-shell, ... }:
    {
      nixosConfigurations.example = nixpkgs.lib.nixosSystem {
        modules = [
          ./configuration.nix
          rekta-shell.nixosModules.default
          {
            services.desktopManager.plasma6.enable = true;
            programs.rekta-shell.enable = true;
          }
        ];
      };
    };
}
```

The module builds the shell with your system's nixpkgs, so Quickshell shares
Qt with your Plasma. `homeManagerModules.default` offers the same
options per user and puts the `rekta-shell` and `rekta-settings` commands into the
user's profile. The session itself runs the NixOS module's package, so it takes the
NixOS module's options; the home-manager options only set the defaults of the commands
in the profile, such as `rekta-settings`, so set the same values there if you want the
settings app to show the same defaults. Importing the modules
changes nothing until a configuration sets `programs.rekta-shell.enable` (or, for the boot splash alone,
`programs.rekta-shell.plymouth.enable`), both off by default. Once enabled, `installFont` (default on) also installs the typeface
Figtree (SIL OFL 1.1; the font file Rekta Design pins lives in
`fonts/figtree/` with its licence, and the flake package `rekta-figtree` carries it); set it to
`false` when your configuration provides the typeface itself.

Without the modules, the flake provides `packages.<system>.rekta-shell` and
`overlays.default`. The package carries the session as well: register it with
`services.displayManager.sessionPackages` and `systemd.packages`. Use the
overlay, or set `inputs.rekta-shell.inputs.nixpkgs.follows = "nixpkgs"`, so the
shell is built against your own nixpkgs; `packages.<system>` alone uses this
flake's own nixpkgs pin.

Both modules offer the same options, all under `programs.rekta-shell`:

| Option | Values | Default |
| --- | --- | --- |
| `background` | `"rekta"` (Rekta's tile echo in a corner), `"sky"` (the picture of an evening sky, covering each screen), `"picture"` (the picture `backgroundPicture` names, covering each screen) or `"solid"` (the plain ground colour) | `"solid"` |
| `backgroundPicture` | the absolute path of a picture for the background `"picture"`, which then needs it; handed on as written, never copied into the store | none |
| `skyAccent` | `"rose"` (a muted rose) or `"himmel"` (the sky's cool blue-grey): the accent of the primary button, a selection and the focus ring while the background is `"sky"`; every other background keeps ink | `"rose"` |
| `theme` | `"dusk"` (the colours of an evening sky, light or dark as Plasma's colour scheme is) or `"system"` (Plasma's light or dark theme); the lock screen stays as it is | `"dusk"` with the background `"sky"`, else `"system"` |
| `contrast` | `"more"` (every text pair 7:1, opaque glass, framed status tiles) or `"normal"` | follow the system |
| `transparency` | `"reduce"` (glass turns solid, nothing behind it blurs) or `"normal"` | `"normal"` |
| `ground` | `"black"` (the dark theme on black for OLED screens, glass is the ground and the app bar does not blur; the lock screen stays dark) or `"normal"` | `"normal"` |
| `density` | `"comfortable"` or `"compact"` | compact |
| `searchEscape` | `"close"` (clear the search and close the Start) or `"back"` (clear it and go back) | `"close"` |
| `showRecent` | `false` hides "zuletzt" and reads nothing of what was opened | shown |
| `sounds` | `false` silences the shell: notifications, a refusal, the volume set in the side panel | on |
| `installFont` | `false` when your configuration provides Figtree itself | `true` |

The NixOS module alone also has `tiling.enable`, `tiling.wide`, `tiling.tall`, `tiling.gap` and `tiling.settings`, see
[Tiling](#tiling).

The module's options are the shell's defaults. Each user can set their own in
`~/.config/rekta-shell/settings.json`, which wins over them and takes effect
while the shell runs, for example `{ "version": 1, "background": "rekta" }`.
The settings app ("rekta einstellungen") writes that file; nothing in the Nix
configuration does.

How wide each tile of the side panel stands is a choice of the user alone and has no option:
`panelWide` in `settings.json` lists the areas whose tile is two units wide (`sound`, `network`,
`bluetooth`, `doNotDisturb`, `battery`, `session`); every other tile is one unit wide. The
settings app (place "steuerung") and the tile's own menu write it, and the open panel follows.

## Using rekta as a second session on NixOS

- **Switch sessions:** log out and pick "rekta" in the display manager's
  session list; to go back, log out and pick "Plasma". The display manager
  preselects the last session, so after a failed rekta login pick Plasma
  explicitly.
- **Update:** run `nix flake update rekta-shell` in your configuration, then
  build and switch as usual. The new shell starts with the next rekta login;
  inside a running rekta session, `systemctl --user restart rekta-shell` picks
  it up at once. KWin keeps the rekta effects it loaded until the next login;
  meanwhile the shell offers only what the running effects can do (the Start's
  "fenster" says "nach neuer anmeldung"), says so once per start in a toast
  whose "abmelden" opens the session bar, and names the older effect in its
  journal (`FadeBackEffect:`).
- **Go back to an earlier version:** revert the `flake.lock` change and switch
  again, or `nixos-rebuild switch --rollback`, or boot an earlier generation.
- **What both sessions share:** KDE's settings (`kwinrc`, `kdeglobals`,
  shortcuts) and the session restore, so windows open at logout reopen in the
  other session. The rekta session adds its own KWin defaults (its desktop
  switch, blur strength, no open animation) through a drop-in that only acts
  in rekta; your own `kwinrc` settings win over them,
  except the effects and the window switcher named below.
- **KWin effects the session fixes:** Rekta defines the motion of a window opening and closing
  (`glide`, `scale`, `fade`), minimising (`squash`, `magiclamp`), maximising and full screen (`maximize`,
  `fullscreen`), a workspace change (`slide`, `fadedesktop`), a program's popup (`fadingpopups`, `slidingpopups`) and
  the sign-in (`login`). In rekta these KWin effects stay off whatever your `kwinrc` says: the session's `kwinrc`
  marks their keys immutable (`[$i]`), so KConfig ignores yours, in rekta only, since Plasma never reads that file.
  System Settings still shows their switches and accepts a click, but the setting does not hold: after the next login the effect is off again.
  Every other value, such as blur strength and shortcuts, stays yours.
- **Window switcher:** in rekta KWin's window switcher is Rekta's recent stack, and the windows behind it are not
  highlighted; the session locks `[TabBox]` `LayoutName`, `ShowTabBox` and `HighlightWindows` the same way. Which keys
  call it up, and the alternative switcher, stay yours.
- **Your own KWin values:** put them in `~/.config/kwinrc`, which wins over
  the session's defaults and applies in Plasma too. On Fedora and anywhere
  else, edit it or run `kwriteconfig6 --file kwinrc --group <group> --key
  <key> <value>`; after a login, `qdbus6 org.kde.KWin /KWin supportInformation`
  lists what is loaded. On NixOS your own configuration writes the same file
  (home-manager, plasma-manager); the module has no option for single KWin
  values.
- **When the shell misbehaves:** `systemctl --user status rekta-shell` and
  `journalctl --user -u rekta-shell -b`; KWin logs with
  `journalctl --user -u plasma-kwin_wayland -b`. The shell restarts after
  every exit, at most three times a minute; after that the unit stays failed
  and the session runs on without it. Bring it back with
  `systemctl --user reset-failed rekta-shell && systemctl --user start rekta-shell`.
- **When the session does not come up at all:** switch to a text console
  (Ctrl+Alt+F3), log in, end the session with `loginctl terminate-session <id>`
  (see `loginctl list-sessions`) and pick Plasma in the display manager. Last
  resort: set `programs.rekta-shell.enable = false;` and switch, or roll back.

## Tiling

Tiling is a way of working, not a part of Rekta, so it is off until you ask for it. It then comes from the KWin script
[Krohnkite](https://codeberg.org/anametologin/Krohnkite) (MIT) and acts in the rekta session alone; the Plasma session
stays as it is. Programs' windows are tiled; dialogs, full-screen windows and the shell's own surfaces are not.

- **NixOS:** `programs.rekta-shell.tiling.enable = true;`. At every start Krohnkite then copies its icons to
  `~/.local/share/icons` with python3; the Fedora package installs them itself and leaves your home directory alone.
- **Fedora:** install the package `rekta-shell-tiling-krohnkite`: run `rekta-update --tiling` once, later runs keep it up to date.
  `sudo dnf remove rekta-shell-tiling-krohnkite` goes back.

Either takes effect at the next login. A `krohnkiteEnabled=true` in your own `~/.config/kwinrc` tiles Plasma too, as in
every session.

**How windows tile** follows each screen's format, also after it is turned or plugged in. Choose it in "rekta einstellungen"
under "fenster", for the rekta session alone and without logging out. The app writes these keys of
`~/.config/rekta-shell/settings.json`:

| Key | Values | Default |
| --- | --- | --- |
| `tiling` | `"on"`, `"off"` or `"system"` (whatever is set elsewhere); `"on"` needs Krohnkite installed | `"system"` |
| `tilingWide` | on a screen wider than high: `"left"` (one large on the left), `"columns"` (all side by side) or `"free"` (windows float) | `"left"` |
| `tilingTall` | on a screen higher than wide: `"top"` (one large at the top), `"halves"` (each window halves the space of the last) or `"free"` | `"top"` |
| `tilingGap` | `"none"`, `"narrow"` or `"wide"`, between the windows and around them | `"none"` |

Meta+U switches the format of the screen with the active window between its first two arrangements. It changes the same
key, so the choice stays after you log out; where windows float or do not tile it does nothing. System Settings lists it
under Shortcuts, rekta-shell, as "Switch the tiling arrangement".

**To switch tiling off in rekta only,** while Plasma keeps tiling by your own `kwinrc`, turn "fenster kacheln" off there, or put
`"tiling": "off"` into `settings.json`; `"on"` does the reverse. rekta never writes your `~/.config/kwinrc`: the choice goes into a file of its
own, `~/.local/state/rekta-shell/kwin/kwinrc`, which only the rekta session reads.

**Which value wins:** what you chose in `settings.json`, then `~/.config/kwinrc`, then the NixOS option
`tiling.settings`, then `tiling.wide`, `tiling.tall` and `tiling.gap`, then the defaults above. The layouts of all
screens are one key for KWin, so once you choose `tilingWide` or `tilingTall`, a `screenDefaultLayout` of your own no
longer counts for either. "wieder eigene werte" in the settings app brings your own values back; by hand, remove the keys
from `settings.json`.

**Krohnkite's own settings** are the keys of the group
`[Script-krohnkite]` in `kwinrc`, such as `screenGapBetween`, `screenGapLeft`, `screenGapRight`, `screenGapTop`,
`screenGapBottom` and `screenDefaultLayout` (a layout per output; `kscreen-doctor -o` lists the names of your outputs).
On NixOS they go into the module, and only the rekta session reads them:

```nix
programs.rekta-shell.tiling = {
  enable = true;
  tall = "halves";
  gap = "narrow";
  settings.screenGapTop = 0;
};
```

On Fedora, and for a single user anywhere, the same keys go into `~/.config/kwinrc`, which wins over the module:

```ini
[Script-krohnkite]
screenGapBetween=4
screenDefaultLayout=OUTPUT-1:columns,OUTPUT-2:tile
```

**Shortcuts.** Krohnkite brings its own, for example Meta+J and Meta+K for the next window below and above. A key
the session already uses stays with the session: Meta+L locks the screen, Meta+T opens KWin's tile editor and Meta+D
shows the desktop. Its keys for layouts, such as Meta+\ for the next one, hold for the current screen and desktop only
until the next change of a setting or the next login; Meta+U stays. Krohnkite's "Focus Right", "Select Layout - Tile" and "Decrease" ask for the same keys and do nothing
until you give them others in System Settings under Shortcuts, KWin.

## Installation on Fedora

Fedora is supported as an x86_64 RPM, built for Fedora 44 and 45. Requirements: a Fedora
release that ships Plasma 6.8 or newer (both do in their regular updates). Quickshell 0.3, which Fedora does not
package (it has 0.2), comes with every release as a `quickshell` RPM of its own, built against the Qt of Fedora's
regular updates. It replaces Fedora's `quickshell` 0.2 if that is installed, so other shells that use Quickshell 0.2
get 0.3.2 as well. If you enabled the Quickshell COPR before, switch it off with `sudo dnf copr disable errornointernet/quickshell`.

**With the script.** `rekta-update` installs every package (quickshell, rekta-shell, rekta-shell-backgrounds,
rekta-shell-fonts, rekta-shell-plymouth) of the newest release that was built for your Fedora
version, pre-releases included, and later updates them. `rekta-shell-tiling-krohnkite` comes only with `--tiling`, see [Tiling](#tiling). `rekta-shell-plymouth` is
optional too: `sudo dnf remove rekta-shell-plymouth`, and later updates leave it out. Download it from the
[latest release](https://github.com/DerDaehne/rekta-shell/releases) (it is a file of
every release), check it against that release's `SHA256SUMS` and run it:

```sh
curl -fLO https://github.com/DerDaehne/rekta-shell/releases/download/<tag>/rekta-update
curl -fLO https://github.com/DerDaehne/rekta-shell/releases/download/<tag>/SHA256SUMS
sha256sum -c --ignore-missing SHA256SUMS
sh rekta-update
```

The RPM installs the same script as `/usr/bin/rekta-update`, so an update is the one command `rekta-update`. It speaks German
on a German system and English everywhere else, and goes like this:

1. It asks GitHub for the newest release. If you have it already, it says so and downloads nothing.
2. Otherwise it tells you which version there is, which one you have, what is new and how much it will download.
3. It downloads the RPMs built for your Fedora version (44 or 45; for any other it names the built versions and changes
   nothing) and checks them against the release's `SHA256SUMS`. You see how far it is; Ctrl+C stops it and leaves nothing behind.
4. `dnf` takes over. It asks for your password and shows you a list, and nothing changes until you agree there. All RPMs go to
   `dnf` in one call, which also brings KWin, Qt and Plasma up to what the release needs.
5. It says which version you have now and how to use it right away.

When something goes wrong, it says what happened, whether anything was changed, and the command to go on with. If Fedora's KWin or
Qt is newer than the one the release was built against, nothing is changed or downgraded; a daily job rebuilds the newest release
for Fedora's regular KWin and Qt updates, so run it again a day later. A new KWin series, such as 6.9, needs a new release first, and it says so.

| Option | Does |
| --- | --- |
| `--check` | only says whether there is something new; downloads no package and changes nothing |
| `--tiling` | adds the package for [tiling](#tiling) |
| `--force` | installs the version again even when you have it |
| `--yes` | agrees with `dnf` in advance |
| `--plain` | no colour and no line that changes (`NO_COLOR` turns off only the colour) |
| `--json` | prints the result as one object |

**In a script.** When standard output is a pipe or a file, it holds only the result, one `name=value` per line; with `--json` the
same names stand in one object, where a version that is not there is `null`. Everything else goes to standard error:

```
installed=0.1.5^20261222.1433git082e33a-1.qt612.kwin6.8.4.fc45
available=0.1.5^20261224.1034git307e07b-1.qt612.kwin6.8.4.fc45
result=available
```

`result` is `current`, `newer` (yours is newer than the release), `available` (with `--check`), `installed`, `refused` (by `dnf`),
`unanswered`, `stopped` or `failed`. Without a terminal to answer `dnf` in, it installs only with `--yes`, and only where `sudo` needs no
password; it never waits. It ends with 0 when you are
up to date or it installed, 1 when it did not work, 2 for a wrong call or without a terminal for an answer, 100 when `--check` found
something new, and 130 after Ctrl+C.

When the release is newer than the installed package, it first downloads that release's own `rekta-update`, checks
it against the same `SHA256SUMS` and runs it instead (not when you start it as root: run it as yourself, it asks for `sudo` when it
needs it). It sends nothing about you or your machine, only plain requests to GitHub.

The RPMs are not signed, so neither `dnf` nor the script can verify who built them: the
check is the `SHA256SUMS` of the same release, fetched over HTTPS from GitHub. That
catches a damaged or swapped download, not a release that GitHub itself serves wrongly.

**By hand**, the same in steps:

1. Bring Plasma up to 6.8 with Fedora's regular updates. Do not enable `updates-testing`: it
   carries the next Qt, and Quickshell's RPM is built against the Qt of the regular updates:

   ```sh
   sudo dnf upgrade
   ```

2. Download the RPMs for your Fedora release and `SHA256SUMS` from the
   [GitHub release](https://github.com/DerDaehne/rekta-shell/releases) of the
   version you want (the file names carry the Fedora release: `fc44` or `fc45`),
   then check them and install them:

   ```sh
   sha256sum -c --ignore-missing SHA256SUMS
   sudo dnf install ./quickshell*.fc45.x86_64.rpm ./rekta-shell*.fc45.x86_64.rpm ./rekta-shell*.fc45.noarch.rpm
   ```

   (use `fc44` on Fedora 44). Leave `rekta-shell-tiling-krohnkite` out of the directory unless you want [tiling](#tiling): installing it switches it on. The RPMs are not signed, so `dnf` does not verify them; the checksum is the check.

   Until the first release is tagged, and to try the state of `main` between
   releases, download the workflow artifact of a build of `main` instead (it
   expires after 30 days). This needs the GitHub CLI, signed in once with
   `gh auth login`; it works from any directory:

   ```sh
   gh run list -R DerDaehne/rekta-shell -w rpm -b main -L 1 --json databaseId -q '.[0].databaseId'   # the run id
   gh run view <run-id> -R DerDaehne/rekta-shell              # lists the artifacts: rekta-shell-<version>-fc44-<sha7> and ...-fc45-<sha7>
   gh run download <run-id> -R DerDaehne/rekta-shell -n rekta-shell-<version>-fc45-<sha7>   # or fc44, whichever your Fedora is
   sudo dnf install ./quickshell*.fc45.x86_64.rpm ./rekta-shell*.fc45.x86_64.rpm ./rekta-shell*.fc45.noarch.rpm
   ```

   The artifact holds the RPMs and the source RPMs but no `SHA256SUMS`; it comes from the
   project's own build of that commit.

3. Log out and pick "rekta" in the login manager's session list: the gear icon
   in GDM, the session selector in the Plasma Login Manager or SDDM. To go back,
   log out and pick "Plasma". The login manager preselects the last session, so
   after a failed rekta login pick Plasma explicitly.

The package depends on the exact KWin version it was built against (for
example `kwin-libs = 6.8.2`): KWin loads the shell's two KWin effects only when
they were built for its own version, down to the patch release. When Fedora
publishes a newer KWin, `dnf upgrade` keeps KWin at the installed version
until a rekta-shell RPM built against the new KWin is installed. The `quickshell` RPM likewise uses Qt's private API and runs only on the Qt
minor it was built against (its requirement `Qt_6.N_PRIVATE_API` and its release, `qt612` for Qt 6.12, say which). After a Qt minor
that Fedora publishes later you need a release built against it; until then `rekta-update` changes
nothing and shows `dnf`'s reason.

### Defaults, update, removal

- **Defaults:** `/etc/rekta-shell/defaults.json` holds the system-wide defaults.
  It is a JSON object with the keys `background` (`"solid"`, `"rekta"`, `"sky"` or `"picture"`
  with `backgroundPicture`, a picture's path) and
  `density`, and ships as `{ "background": "solid" }`. A user's own
  `~/.config/rekta-shell/settings.json` wins over it. The shell reads the
  defaults at start, so a change takes effect after
  `systemctl --user restart rekta-shell` or the next login. A changed file is
  kept on updates (the new one arrives as `defaults.json.rpmnew`) and on
  removal (as `defaults.json.rpmsave`).
- **Update:** run `rekta-update`, or install the newer RPM by hand as above. `dnf upgrade` does
  not find a new rekta-shell by itself, since a release RPM brings no
  repository. The new shell starts with the next rekta login; inside a running
  rekta session, `systemctl --user restart rekta-shell` picks it up at once.
- **Remove:** `sudo dnf remove rekta-shell`. `dnf` also offers to remove
  packages that only rekta-shell pulled in, which on a system without Plasma
  includes Plasma itself; read the list before confirming. Your home directory
  is not touched.
- **Troubleshooting and the way back:** `systemctl --user status rekta-shell`
  and `journalctl --user -u rekta-shell -b` show what the shell does; the
  notes in "Using rekta as a second session on NixOS" about restarts apply
  unchanged. If the session does not come up at all, switch to a text console
  (Ctrl+Alt+F3), log in, end the session with `loginctl terminate-session <id>`
  (see `loginctl list-sessions`) and pick Plasma. Last resort:
  `sudo dnf remove rekta-shell`.

### Next to GNOME

rekta also runs on a Fedora Workstation with GNOME, next to it. The RPM then
pulls in the Plasma services the session needs (about 750 MiB on disk), and
`plasma-nm` and `bluedevil` as weak dependencies; they answer network passwords
and Bluetooth pairing in the rekta session, and `--setopt=install_weak_deps=False`
leaves them out. GNOME itself stays unchanged. What you notice when you switch:

- **Two password stores:** the rekta session uses KWallet, GNOME uses
  gnome-keyring. Passwords saved in one are not visible in the other.
- **Portals:** GNOME uses the GNOME portals, rekta the KDE ones, so file dialogs
  look different in each session.
- **Application lists:** rekta lists GNOME's apps as well. KDE apps that are
  marked KDE-only do not show up in GNOME. The Plasma welcome centre starts the
  first time you log in to rekta.
- **Network and Bluetooth:** NetworkManager and BlueZ are the same services in
  both sessions; only the agent that asks for passwords and pairing differs.
- **`xwaylandvideobridge` starts in GNOME:** a weak dependency of Plasma that
  autostarts in every desktop. It is invisible, and rekta does not need it:
  `sudo dnf remove xwaylandvideobridge`.
- **Leftovers:** the first session you start writes configuration (`kdeglobals`,
  `kwinrc` and more in `~/.config`) that the other session ignores.

## Typeface

Fedora has no package of Figtree, the typeface of Rekta Design, so rekta-shell ships it: the file
`fonts/figtree/Figtree[wght].ttf` (version 2.002, SIL OFL 1.1, byte for byte the one Rekta's `NOTICE` names)
and its `OFL.txt` are in the repository, the RPM `rekta-shell-fonts` (noarch) installs it under
`/usr/share/fonts/rekta-shell/`, and the flake package `rekta-figtree` is what `installFont` puts on
NixOS and in the Home Manager profile. A system install is what the lock screen and the splash need.
The shell sets all its text in Figtree with the set `ss02` (a serifed I, a tailed l and a slashed zero).

## Background images

rekta ships its background images as a separate data package in KDE's wallpaper format
(`share/wallpapers/rekta-<name>/`), so Plasma's picker finds them too: the flake package
`rekta-backgrounds` and the RPM `rekta-shell-backgrounds` (noarch). The first one is "sky", a
softly blurred evening sky (1920x1080, lossless WebP, 0.9 MB). The images were generated with
Claude and are CC0 ([backgrounds/LICENSE](backgrounds/LICENSE)). "sky" is also one of the shell's
grounds: the shell finds it on the XDG data path, where the enabled modules put the package and
the RPM requires it. WebP needs Qt's `qtimageformats`: the shell's wrappers bring it, and the RPM
requires it.

## Boot splash

rekta ships a boot splash for Plymouth, the part of the system that draws the screen while the device starts: the
themes `rekta` (dark) and `rekta-light`. The firmware's logo stays where the firmware drew it, the word "rekta"
stands at the bottom edge in the middle, and Rekta's large busy line runs between them from left to right. With the
firmware's logo shown, the ground is black in both themes; without one, it is the theme's own. The splash belongs to
the system, not to a session: it looks the same whether you pick rekta or Plasma afterwards, and the splash after
login stays what each session has. Nothing changes until you choose it; no install picks a theme for you.

**Encrypted disks: read this first.** The splash draws no passphrase field yet. On a machine that asks for a disk
passphrase at start, the screen then shows only the splash and looks like a hang, although the machine waits for your
passphrase: type it and press Enter, or press Escape to see Plymouth's own text with the prompt. Until a later version
draws the field itself, leave the splash off on such a machine. On NixOS the evaluation warns when the option is on and
`boot.initrd.luks.devices` is not empty; on Fedora nothing warns you, so check before you choose the theme.

**On NixOS** set `programs.rekta-shell.plymouth.enable = true;` and, for the light theme,
`programs.rekta-shell.plymouth.theme = "light";` (default `"dark"`). It needs neither the rekta session nor
`programs.rekta-shell.enable`, and it exists only in the NixOS module. It sets `boot.plymouth.enable`, `theme`,
`themePackages` and `font` as defaults (`lib.mkDefault`), so a `boot.plymouth` setting of your own wins. The font is
Rekta's Figtree Regular (`figtree-400.ttf`, SIL OFL 1.1); it serves only the text Plymouth draws itself.

**On Fedora** install the package and choose a theme yourself:

```sh
sudo dnf install rekta-shell-plymouth    # a first rekta-update installs it with the rest; it chooses nothing
plymouth-set-default-theme               # your theme now: note it
sudo plymouth-set-default-theme -R rekta # or rekta-light; -R rebuilds the initramfs
```

The package requires Plymouth's label plugin, which draws text. If the installed `rekta-shell-plymouth` does not yet pull it
in, `plymouthd` crashes while it loads the theme on a minimal system and the screen stays blank: install
`plymouth-plugin-label` (or `plymouth-system-theme`) before you run `-R rekta`, or update the package first.

**The way back.** On NixOS, drop the option (or set it to `false`) and rebuild. On Fedora, set the theme you noted
and rebuild the initramfs before you remove the package: `sudo plymouth-set-default-theme -R <your old theme>`
(`plymouth-set-default-theme --list` names the installed ones).

**Limits.**

- The logo is read from `/sys/firmware/acpi/bgrt/image`, a path Plymouth's script plugin does not document, and drawn
  by Plymouth's own rule (its middle at 38.2 % of the height). Laptop firmware with offsets of its own, desktop firmware
  that centres the logo vertically and rotated panels can therefore show it elsewhere, so it may jump when Plymouth
  takes over. On a screen with scale 2 Plymouth reports logical pixels: logo and word are drawn twice as large and soft.
- Without a logo file (virtual machines, some devices) only the ground, the word and the line show, in the same places.
  If a future Plymouth checks that path, the splash shows no logo, nothing else changes.
- The path goes up through the theme's directory to the root of the file system with twelve `../`: the directory must
  stay at most twelve levels deep (Fedora's has five, NixOS's seven). The `rekta-plymouth` and `nixos-module-plymouth`
  checks and the spec's `%check` keep it so.
- The line counts frames at 60 Hz, so under load it runs slower, never faster.
- Plymouth's own text (the password prompt of an encrypted disk, until the splash draws that itself) is set in
  Figtree Regular on NixOS and in the system's font on Fedora.
- A machine whose graphics driver loads only after the initrd has started (some proprietary drivers do) may show the
  splash late or not at all. Loading the driver's kernel modules in the initrd ("early KMS") helps. The theme sets
  nothing of the kind, as it is a setting of the device and its driver. NixOS: list the modules in
  `boot.initrd.kernelModules`. Fedora: name them with `add_drivers+=" … "` in a file in `/etc/dracut.conf.d/`, then run
  `sudo dracut -f`. Your driver's own documentation names the modules.

## A link for "problem melden"

The session bar (Ctrl+Alt+Delete) can offer "problem melden", which opens a web
page of your choice, such as your issue board, in the browser. It shows only
while `~/.config/rekta-shell/report.json` holds an `http` or `https` link:

```json
{ "url": "https://…" }
```

The shell follows the file while it runs; delete it and the action goes. Keep
the link in this file rather than in your Nix configuration, which would copy
it into the world-readable Nix store. The shell itself sends nothing: no logs,
no credentials.

## Building and developing

rekta-shell is a Nix flake around one CMake project: the QML shell and its library
`Rekta` (in `shell/`), a small D-Bus module in C++ (`plugins/dbus/`), the KWin effects
(`kwin/`), the lock screen package (`lockscreen/`) and the session files (`session/`).
Rekta Design is a flake input pinned to one release; `shell/Rekta/Tokens.qml` and the
icons are generated from it.

```sh
nix flake check          # build, lint (warnings fail), token drift, QML tests, modules, formatting
nix develop              # qs, qmllint, qmlformat, node, gitleaks, nixfmt, rekta-qmllint
nix build                # result/bin/rekta-shell
nix run .#nested         # the shell in a KWin of its own (headless; --window to watch), reloads on every change
nix run .#nested-shot -- shot.png   # a screenshot of that nested desktop
nix run .#vm             # a throwaway NixOS VM with Plasma 6 and the rekta session
nix run .#tokens         # regenerate the tokens and icons from the pinned Rekta Design
nix build .#contact-sheets -L       # the QML tests once more, keeping their pictures
```

The nested session starts from an empty environment with its own home, runtime
directory and session bus, so nothing in it reaches your desktop's settings or
services. Run the shell there, or in the VM, rather than in your own session.

## Contributing

This repository is public, so nothing private may enter it. Before every commit
run `scripts/scan-secrets.sh`: gitleaks over the history and the pending
changes, built-in checks (board references, English comments, no local home
paths, noreply commit identities) and a scan against your own private patterns.

Put those patterns into `.privacy-patterns` in the repository root — one
`grep -E` regex per line, for example your real name, private mail addresses,
host and device names. The file is gitignored; `.privacy-patterns.example`
shows the format. A hit names only the file, line or commit and a pattern
number, never the pattern itself. `scripts/scan-secrets.test.sh` tests the
scan.

## Licence

Code is MIT ([LICENSE](LICENSE)), documentation CC BY 4.0
([LICENSE-docs](LICENSE-docs)). Third-party material: [NOTICE](NOTICE).
The background images are CC0 ([backgrounds/LICENSE](backgrounds/LICENSE)).
