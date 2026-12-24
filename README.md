<p align="center"><img src="docs/icon.png" width="128" alt=""></p>
<h1 align="center">Stele</h1>
<p align="center"><b>Play Windows games on your Mac.</b><br>Free. One line to install, one button to play.</p>

<p align="center"><img src="docs/first-start.png" width="620" alt="Stele's first screen, with one big button: Install Steam"></p>

## Install

You need a Mac with an Apple chip (M1 or newer) and macOS 26 or newer.

**1.** Copy this line. The copy button is at its right end.

```bash
curl -fsSL https://github.com/sh1ftmaker/stele/releases/latest/download/install.sh | bash
```

**2.** Open Terminal: press **⌘ Space**, type **Terminal**, press **Return**.

**3.** Paste with **⌘ V** and press **Return**.

Stele downloads (about 280 MB), goes into your Applications folder and opens by itself.

<details>
<summary><b>Your Mac might ask you something on the way</b></summary>

- **"Possible malware, Paste blocked."** macOS can show this for anything pasted into Terminal, because scammers use the same
  trick. It's a good habit to check: the line should be exactly the one above, and [install.sh](install.sh) shows everything it does.
  If you're happy with it, choose **Paste Anyway**.
- **Rosetta.** Windows games need this free part from Apple. If your Mac doesn't have it yet, Apple asks you to agree to its
  terms: type **A** and press **Return**.

</details>

<details>
<summary><b>Why Terminal, and not a normal download?</b></summary>

macOS blocks downloaded apps whose maker doesn't pay for an Apple developer account, and Stele is a free hobby project without one.
Installing it through Terminal avoids a string of warnings and trips to System Settings. Apple hasn't checked Stele, so you're
trusting this project: all of its code is here for anyone to read.

</details>

## Your first game

1. Press **Install Steam**. It takes a minute or two.
2. Sign in to Steam, pick a game you own and click **Install**.
3. Go back to Stele. The game is there by itself. Press **Play**.

**Not on Steam?** Drag the game, its installer or its folder onto the Stele window.

## If something goes wrong

| What you see | What to do |
|---|---|
| A game looks wrong or won't open | Click **…** under the game and choose **Doesn't work? Try another way**. |
| Something is stuck | In the menu bar, choose **File > Stop Everything**. |
| Stele itself won't open | Install it again with the same line. Your games stay. |
| Still no luck | [Open an issue](https://github.com/sh1ftmaker/stele/issues) and say which game and which Mac. |

**Will my game work?** Many should, but not all will. Stele is new and has only been tried with a few games on one Mac. Online games
with strict anti-cheat usually refuse to run on a Mac, whatever you use.

## Update

Paste the install line again. Your games, saves and settings stay.

## Remove

```bash
curl -fsSL https://github.com/sh1ftmaker/stele/releases/latest/download/uninstall.sh | bash
```

Stele goes to the Trash. Your games and saves stay unless you say otherwise when it asks. They live in
`~/Library/Application Support/Stele`.

## Thanks to

Stele stands on [CodeWeavers' CrossOver 26.3.0 source code](https://media.codeweavers.com/pub/crossover/source/crossover-sources-26.3.0.tar.gz)
([all versions](https://www.codeweavers.com/crossover/source)), Wine, DXMT, DXVK, MoltenVK, GStreamer, Sikarugir's Mac builds and Apple's
Game Porting Toolkit. [THIRD-PARTY.md](THIRD-PARTY.md) lists every part with its license and source code. If you'd like support
and years of testing, [buy CrossOver](https://www.codeweavers.com/crossover): it funds the people behind most of this.

Stele isn't made or endorsed by CodeWeavers, Valve or Apple. Its own code is under the [MIT License](LICENSE). To build it
yourself, see [docs/BUILDING.md](docs/BUILDING.md).
