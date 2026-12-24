# Slippi for Xbox (unofficial)

Play Super Smash Bros. Melee with [Slippi](https://slippi.gg) on an Xbox in Developer Mode.

> **This is an experimental fan port, not an official Slippi or Dolphin build.** Please don't ask
> either team for help with it. It is not affiliated with Project Slippi, the Dolphin Emulator
> Project, Nintendo or Microsoft.

## Does it work?

Tested on one Xbox Series X:

| | |
|---|---|
| Starting Melee and reaching the Slippi online menu, logged in | Works |
| Training match | Works at 60 FPS |
| **Online matches** | **Not tested yet** |
| 4-player matches, Xbox Series S, Xbox One | Not tested yet |

Until online play is proven, only play Direct matches with a friend who knows you are on a test build.

## Before you start

You need:

- An Xbox in [Developer Mode](https://learn.microsoft.com/windows/uwp/xbox-apps/devkit-activation)
- A Windows PC or a Mac on the same network
- Your own copy of Melee, NTSC 1.02, as an `.iso` file. No game files are included here.
- A Slippi account, logged in once with the [Slippi Launcher](https://slippi.gg) on that computer

On the Xbox, open Dev Home and select **Remote Access Settings**. Turn on **Xbox Device Portal** and
set a username and password. Dev Home then shows the address you need, such as
`https://192.168.1.50:11443`.

## The easy way: use the installer

1. Download **Slippi-for-Xbox-Installer.zip** from the [Releases](../../releases) page. If nothing is
   listed there yet, the first release isn't out.
2. Unpack it. On Windows, right-click it and choose **Extract All**.
3. Start it:
   - **Windows:** double-click **Install on Windows**. If a blue warning appears, choose **More info**,
     then **Run anyway**.
   - **Mac:** open Terminal, type `bash` and a space, drag **Install on Mac** into the window, and
     press Return.
4. Answer its questions. It installs the app, copies your Slippi login and copies Melee. Copying Melee
   can take several minutes.

You can run it again at any time. It skips an app version or disc image that is already there.

## The manual way

1. Download **DolphinSlippiXbox.msix** from the [Releases](../../releases) page, or
   [build it yourself](Building-Xbox.md).
2. Open the address from Dev Home in a browser on your computer. Your browser will warn you, because
   every Xbox makes its own certificate. Continue to the page and sign in.
3. Under **My games & apps**, choose **Add** and pick the `.msix`.
4. In **File explorer**, upload your Melee disc image to `DevelopmentFiles\Games\gc`. Create the folders
   if they aren't there.
5. Start **Dolphin Slippi** on the Xbox once and close it.
6. In **File explorer**, open this app's folder under `LocalAppData` and upload your Slippi `user.json`
   to `LocalState\User\Slippi`. You can find the file on your computer here:
   - **Windows:** `%APPDATA%\Slippi Launcher\netplay\User\Slippi`
   - **Mac:** `~/Library/Application Support/com.project-slippi.dolphin/netplay/User/Slippi`

**Treat `user.json` like a password.** Anyone who has it can play as you. Never post it or attach it to
an issue.

## Tips

**Air dodging and wavedashing need the trigger's click.** Xbox triggers have none, so the app clicks at
a set point. If that feels too deep, open the controller mapping screen and lower **Trigger threshold**
and **Trigger dead zone**. **A** raises a number and **Y** lowers it. You can also map a bumper to
**L** or **R**, which clicks at once.

**Slippi's settings have no screen yet.** They are in the `[Slippi]` section of `Dolphin.ini`, in the
app's `LocalState\User\Config` folder.

## Known gaps

- You can't log in to Slippi on the Xbox. The login has to come from a computer.
- There is no replay playback.
- Dolphin's tuned settings for most other games are left out. For those games, use
  [dolphin-uwp](https://github.com/danprice142/dolphin-uwp).
- Only the Xbox version has been built from this code. On a computer, use the
  [official Slippi](https://slippi.gg).

## About the code

This combines [danprice142/dolphin-uwp](https://github.com/danprice142/dolphin-uwp) at `4463b10` with
[project-slippi/dolphin](https://github.com/project-slippi/dolphin) at `accd20f`
(4.0.0-mainline-beta.21), plus small changes that make Slippi work inside an Xbox app. See
[Building-Xbox.md](Building-Xbox.md) to build it.

## Credits

- [Project Slippi](https://github.com/project-slippi) for rollback netplay and everything that makes
  Slippi what it is
- [danprice142](https://github.com/danprice142) and the dolphin-uwp contributors for Dolphin on Xbox
- The [Dolphin Emulator Project](https://dolphin-emu.org), whose original readme is in
  [Readme-Dolphin.md](Readme-Dolphin.md)

If you enjoy Slippi, please [support the people who make it](https://slippi.gg).

## Licence

Most of Dolphin's code is under the GPL, version 2 or later, and some bundled parts have other
licences. See [COPYING](COPYING) and [LICENSES](LICENSES). Slippi's Rust library is under the GPL,
version 2; its licence is in its own folder. If you share a built package, you must also offer the
exact source it was built from, including the Rust library.
