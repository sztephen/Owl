<p align="center"><img src="https://cdn.jsdelivr.net/gh/sztephen/Owl@v1.1.2/Preview/Owl.png" alt="Owl app icon" width="96"></p>
<h1 align="center">Owl</h1>
<p align="center">Keep your MacBook awake from the menu bar, even with the lid closed.</p>
<p align="center">
  <strong><a href="https://github.com/sztephen/Owl/releases/download/v1.1.2/Owl-1.1.2-Apple-Silicon.zip">Download Owl for Apple silicon</a></strong> &nbsp; · &nbsp;
  <a href="https://github.com/sztephen/Owl/releases/tag/v1.1.2">Release notes</a> &nbsp; · &nbsp;
  <a href="LICENSE">Noncommercial license</a>
</p>

![Owl’s blue grid around the edges of a sample night sky wallpaper](https://cdn.jsdelivr.net/gh/sztephen/Owl@v1.1.2/Preview/BlueGrid.png)

As you close the lid, a blue grid fades in around the edges of your screen. It reminds you that Owl is on. The preview above shows the grid at full brightness.

## Get started

1. **Install Owl.** Unzip the [download](https://github.com/sztephen/Owl/releases/download/v1.1.2/Owl-1.1.2-Apple-Silicon.zip), drag **Owl.app** into **Applications**, and open it. Look for the owl in your menu bar. There’s no main window.
2. **Click the owl.** Approve the macOS prompt and wait for the icon to turn blue before closing the lid. You can toggle Owl again without another prompt while the approval stays active.
3. **Click again to turn it off.** Owl restores normal sleep. Turn it off before putting your Mac in a bag.

The download is for **Apple silicon Macs running macOS 13 or later**. This build is locally signed and has no Apple notarization, so macOS may block it. See [Apple’s app safety guide](https://support.apple.com/en-us/102445) or [build from source](#build-from-source).

## Choose how Owl works

**Right-click** or **Option-click** the owl to open the menu. Choose **Preview Blue Grid** to try the effect for three seconds without changing sleep settings.

<p align="center">
  <img src="https://cdn.jsdelivr.net/gh/sztephen/Owl@v1.1.2/Preview/Menu.png" alt="Owl menu with sleep modes, lid angle, grid preview and login options" width="325">
  &nbsp;&nbsp;
  <img src="https://cdn.jsdelivr.net/gh/sztephen/Owl@v1.1.2/Preview/Angles.png" alt="Grid starting angle menu with 65 degrees selected" width="83">
</p>

**Start Blue Grid At** defaults to **65°**. Choose a larger angle to see the grid earlier. Automatic fading needs a compatible lid-angle sensor. The grid leaves the center clear and lets clicks through.

| Icon | Meaning |
| --- | --- |
| <img src="https://cdn.jsdelivr.net/gh/sztephen/Owl@v1.1.2/Preview/Blue.png" width="22" alt="Blue owl"> Blue | Owl is keeping your Mac awake with the lid open or closed. The built-in screen may still go dark. |
| <img src="https://cdn.jsdelivr.net/gh/sztephen/Owl@v1.1.2/Preview/Purple.png" width="22" alt="Purple owl"> Purple | Open-lid mode keeps the screen awake without administrator approval. |
| <img src="https://cdn.jsdelivr.net/gh/sztephen/Owl@v1.1.2/Preview/Amber.png" width="22" alt="Amber owl"> Amber | Owl is waiting for approval, restoring sleep, or needs attention. Open the menu for details. |

## Using Owl safely

Keep your Mac on a [hard, ventilated surface](https://support.apple.com/en-us/102336). Owl stops its session at 15% battery while discharging, when macOS reports serious or critical heat, or when you switch users. Test closed-lid behavior on your Mac before relying on it for an important task.

<details>
<summary>Why does Owl ask for permission?</summary>

Closed-lid mode changes a system-wide sleep setting, which can also prevent manual sleep. Owl uses a [small helper](Sources/guard.pl) and never stores your password. While Owl is off, choose **End Approval** to dismiss the helper. Quitting Owl or switching users also ends approval.

The helper tries to restore sleep if Owl quits or stops responding. A power loss or forced stop of the helper can leave sleep disabled. Reopen Owl and choose **Restore Normal Sleep** if it appears. If needed, check `pmset -g` for `SleepDisabled 1`. Only if Owl left that setting on, an administrator can restore sleep with `sudo pmset -a disablesleep 0`.

</details>

## Build from source

With Apple’s Command Line Tools installed, run these commands in Terminal.

```sh
git clone https://github.com/sztephen/Owl.git
cd Owl
./build.sh
open Owl.app
```

To run the tests on a MacBook with a lid-angle sensor, use `./build.sh test`. The tests read the real sensor and simulate administrator approval and system-wide sleep changes.

## License

You can download, use, modify, and share Owl for noncommercial purposes under the [PolyForm Noncommercial License 1.0.0](LICENSE). Include the license or its URL when sharing copies. Commercial use requires separate permission.
