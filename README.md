# RaidFrames

One clean grid for party and raid in World of Warcraft 1.12.1, in place of the
party frames and the game's own group frames, set up for each place you play.

## Features

- **A setup per place:** Party, Raid, Battlegrounds (Warsong Gulch, Arathi
  Basin, Thorn Gorge), Alterac Valley and Arenas each have their own settings,
  sizes and spot on screen, and **Enable** turns the grid off in
  one place alone (say, Alterac Valley). The grid switches as you enter a
  place, and **Copy from** gives one place another's settings.
- **Click:** left-click targets (or casts the spell on your cursor), right-click
  opens the menu; hovering makes the member your mouseover.
- **Clean members:** a solid box in the class colour with the name on one line,
  without the realm a battleground adds, and the health under it (missing,
  percent or none). Nothing covers a name: the health number gives way when
  icons need its room. Bars glide to their value. Out of range the colour dims
  and the name stays readable; the dead, ghosts and the offline are dark and
  say so. A thin mana bar only on those who use mana (or on everyone, or on no
  one), and a raid mark in front of the name.
- **Dispel border:** a member's border lights up in the debuff's colour when you
  can remove it.
- **Attackers:** a red strip on a member an enemy in view attacks, or how many
  attack them: your target's target and every enemy nameplate's.
- **Your target** has a white outline; a dead member shows **Res** while
  someone casts a resurrection on them.
- **Heals on their way:** a light green stretch past a member's health while
  anyone casts a heal at them, as big as that healer's last heal with that
  spell (before the first, the spell's own numbers).
- **Ready check:** a tick, cross or question mark on each member while one
  runs, whoever started it; no answer in 30 seconds counts as not ready.
- **Auras by kind, not every buff,** in one row under the name. From the right:
  **crowd control**, large and with its time left (slows stay small), the
  **debuffs** (removable by you, by anyone, or all; the ones you can remove
  first) and a **big defensive** such as Shield Wall or Divine Shield. From the
  left: your **heals over time and shields**, and a small icon for one someone
  else cast. Your long buffs (Fortitude, Mark of the Wild, blessings) stay off
  the frames unless you switch them on; out of combat a faded icon marks a
  member **missing** one that at least half the group has.
- **Previews:** each place's sample members to set the look and the sizes by,
  with a handle to drag the grid to its spot there.

Everything is in AddOn Options: a page for each place, with its sizes on a
Layout page under it; `/fraid` or `/raidframes` opens the page of the place you
are in. Ctrl+Shift moves the grid.

The cross on the minimap: **click** to turn the grid on or off, show this place's preview, or start a ready check when you lead or assist a raid; **right-click** for the settings; **drag** to move it. The settings can hide it.

## Requirements

WoW 1.12.1 (build 5875) with **[ClassicAPI](https://github.com/brues-code/ClassicAPI)** and
**[NamPower](https://github.com/brues-code/nampower)** loaded (NamPower reports the heals being cast).
ClassicAPI gives the auras with their filters (crowd control, dispellable),
the spells' effects and the places; NamPower the heals on their way.

## Installation

Download `RaidFrames.zip` from the
[latest release](https://github.com/Fostercare5988/RaidFrames/releases/latest),
extract it into `Interface/AddOns` and enable it in the game's AddOns list. The
folder must contain `Interface/AddOns/RaidFrames/RaidFrames.toc`.
It replaces the party and raid frames of Tweaks before 1.0.0.
While the grid is on, the game's party frames and group frames are hidden and
stop updating; they come back when it is turned off.
