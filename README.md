<div align="center">

# Autopsy

*Find out which addons, frames and events are eating your frame time*

![WoW](https://img.shields.io/badge/WoW-3.3.5a-148eff?style=flat-square)
![Interface](https://img.shields.io/badge/Interface-30300-555?style=flat-square)
![Lua](https://img.shields.io/badge/Lua-5.1-000080?style=flat-square&logo=lua)

[Features](#features) • [Installation](#installation) • [Usage](#usage) • [Reading the numbers](#reading-the-numbers) • [Development](#development)

</div>

Autopsy is a small in-game profiler for World of Warcraft: Wrath of the Lich King (3.3.5a). It measures CPU time per frame and memory churn over a fixed interval and shows the worst offenders in movable windows.

## Features

- **Addons**: CPU time per frame and memory churn for the 20 heaviest addons, sortable by either
- **UI scripts**: total script time, split between addons and the Blizzard UI and everything else
- **Frames and events**: the 10 most expensive frames and the 10 most expensive events, with calls per second
- **Fits your UI**: looks like a Blizzard tooltip, or takes on the ElvUI style when ElvUI is enabled
- **No dependencies**: a single Lua file

## Installation

1. Download the source archive of the [latest release](https://github.com/pepetrov0/Autopsy/releases/latest), or clone this repository.
2. Put the folder in `Interface/AddOns/`, and make sure it is named `Autopsy`.
3. Restart the game client and enable **Autopsy** in the AddOns list.

## Usage

To measure CPU time, turn on script profiling first:

```
/au profile
```

This reloads the UI. Then open the windows you need:

| Command | What it does |
| --- | --- |
| `/au addons` | Show or hide CPU and memory churn per addon |
| `/au scripts` | Show or hide total UI script time |
| `/au frames` | Show or hide the hottest frames and events |
| `/au all` | Open all three windows, or close them if all are open |
| `/au <seconds>` | Set the measuring interval, from 1 to 60 (default 5). Restarts open windows, or opens **Addons** if none is open |
| `/au profile` | Turn CPU profiling on or off (reloads the UI) |
| `/au` | Show the current settings and the command list |

`/autopsy` works the same as `/au`.

Drag a window to move it. Right-click the **Addons** window to switch sorting between CPU and memory.

> [!WARNING]
> Script profiling slows down every addon and stays on after you log out. Run `/au profile` again when you are done. Autopsy reminds you at login while it is on.

> [!NOTE]
> Without profiling, the **Addons** window still shows memory churn. The other two windows need profiling.

## Reading the numbers

Each window refreshes once per interval, and the values cover that interval only. The header shows the average frame time, and the **Addons** header adds the total for all addons.

| Column | Meaning |
| --- | --- |
| `ms/frame` | Average CPU time spent per rendered frame |
| `%frame` | Share of the total frame time |
| `KB/5s` | Memory allocated during the interval (the header follows your setting) |
| `calls/s` | How often the frame's scripts or the event ran per second |

Keep these limits in mind:

- An unnamed frame is listed as `Name (child)` after its nearest named parent, or as `(unnamed)` if it has none.
- Memory churn is sampled every second and only growth is counted, so memory allocated and freed between two samples is missed. Treat it as a lower bound.
- The game bills shared libraries (Ace3 and similar) to whichever addon loaded them.
- Only events that fire while the **Frames and events** window is open are listed.

## Development

The test runs outside the game against a stubbed WoW API. From the addon folder:

```bash
lua5.1 test.lua
```

It prints `ok` when everything passes.

## License

[MIT](LICENSE)
