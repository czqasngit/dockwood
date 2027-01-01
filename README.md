# Dockwood

**A tiny storybook forest that lives on your macOS Dock.**

Dockwood turns the edge of your screen into a small living world. Snow piles up on the Dock and on your windows, rain runs off in droplets, and trees blossom, turn gold and stand bare as the seasons change.

Nine little characters make their home there. They greet each other, throw snowballs, build snowmen, look after their puppy and kitten, and knock on an old oak door to visit your windows. Close a window and they float back down on parachutes.

- **Stays out of your way**: every click passes straight through, and it pauses in full screen
- **Nine kinds of weather**: spring, snow, rain, thunderstorm, autumn wind, cherry blossom, fog, sunshine and starry night
- **Drawn entirely in code**: no image files, just Swift, Core Animation and SpriteKit
- **Private**: reads window positions only, never their titles or contents

## Build and run

Requires macOS 14 or later and the Swift toolchain (Xcode or the Command Line Tools).

```sh
./build.sh
open build/AIScreen.app
```

The app and its command line tool are still called `AIScreen` / `aiscreen`, the project's working name.

## Using it

- Cloud icon in the menu bar: `Weather`, `Characters`, `Surprise Me`, `Play` (only what is possible right now) and `Settings`
- `⌃⌥⌘H`: hide or show everything
- Celebrate or be comforted when a build or test finishes: `bin/aiscreen run make test` (exit code is passed through), or `bin/aiscreen ok|fail|fireworks [text]`
- New Year countdown: starts by itself at 23:59:50 on 31 December
- Lock screen: turn on `Show on Lock Screen` under `Settings` (off by default; uses undocumented macOS interfaces)

## What happens there

- Weather: spring, snow, rain, thunderstorm, windy autumn, cherry blossom, fog, sunny, starry night (debug render: `AIScreen --weather out.png`)
- Weather changes by itself every 5 minutes; pick another interval or `Never` under `Weather > Change Automatically`. Only visible time counts, a manual choice restarts the wait, `None` stays none (check: `AIScreen --cycle`)
- Spring: snow melts, sprouts turn into grass, flowers and trailing vines on the Dock and on windows, faded flowers make room for new ones, chicks hatch, bees and swallows drop by, and the characters water, smell and blow dandelions (debug render: `AIScreen --spring out.png`)
- Trees: oaks, birches, cherries, willows, firs and shrubs of all sizes stand on the Dock behind the characters, and small ones on windows. They keep their place and branches while the seasons change their leaves: spring buds, blossom, apples in the sun, red and gold in autumn with falling leaves, bare and snow-covered in winter, fireflies at night. They turn see-through under the pointer. `Settings > Trees`: none, a few or many (debug render: `AIScreen --trees out.png`, also writes `out.png.kinds.png`)
- Weather on windows: snow, water and leaves gather on window tops and follow them; can be turned off under `Settings`
- Dressed for the weather: raincoats and rubber boots, puffer jackets and mittens, striped shirts and sunglasses, pajamas under the stars, a blossom behind the ear, lanterns in the fog
- Human habits: they slip in the rain and on snow, trip in the fog, get helped up, shiver, sneeze, wipe off sweat, get out of breath, yawn, fold their arms and look over when something happens (`Play > React to the Weather`)
- Visits: an old oak door in a stone arch rises from the ground, they knock, walk in, close it behind them and step out of another one on top of a window (debug render: `AIScreen --door out.png`). Up to five are away at a time, and a new window soon gets a visitor. They ride along when a window is dragged, and float back to the Dock on a parachute when it closes. Behind another window they are simply hidden and show up again when you switch back. Maximized windows have no room above them and are skipped
- Snow worker: comes by every few minutes to clear the Dock when the snow is deep, or call one under `Play`

## Debug renders

These write images or print numbers and then quit. `AIScreen` stands for `build/AIScreen.app/Contents/MacOS/AIScreen`.

- Debug storyboards: `AIScreen --play fight|build|shake|five|hug|bow|fetch|pet|petcat|tease|ok|fail|worker out.png`
- Debug 3D flakes and snow depth: `AIScreen --flakes out.png` (also writes `out.png.sky.png`)
- Debug motion and visits: `AIScreen --motion out.png`, `--landing out.png`, `--visit out.png`, `--stress` (numbers only), `-printMenu YES`
- Debug character sheet: `build/AIScreen.app/Contents/MacOS/AIScreen --sheet out.png`

## Source files

| File | Purpose |
|---|---|
| `WeatherScene.swift` | Full-screen rain and snow particles (SpriteKit) |
| `Ambience.swift` / `Foliage.swift` | Thunderstorm, fog, sunshine, starry night; leaves and petals |
| `Flake3D.swift` / `Snowflake.swift` | Solid, tumbling snow crystals |
| `DockSurface.swift` | Snow, water and droplets along the top of the Dock |
| `Elf.swift` | Character behaviour, skeleton and spring physics |
| `ElfRenderer.swift` | Vector drawing of the characters |
| `Look.swift` / `Critters.swift` / `MoreCritters.swift` | Colours and parts specific to each character |
| `Pet.swift` | Puppy and kitten behaviour, skeleton and drawing |
| `Director.swift` | Group choreography: greetings, snowball fights, snowmen, pets, celebrations |
| `SnowProps.swift` | Snowballs, snowman, rain cloud |
| `Fireworks.swift` | Fireworks and countdown banners |
| `FullScreen.swift` | Full-screen space detection |
| `WindowLedges.swift` | Snow, water and leaves on window tops (reads window positions only) |
| `Visits.swift` / `Door.swift` | Travelling between the Dock and windows, falling, chatting; the oak door |
| `Meadow.swift` / `Hatchling.swift` | Growing plants; egg and chick |
| `Grove.swift` / `TreeArt.swift` | Trees: planting, swaying, changing with the season; drawing them |
| `WeatherCycle.swift` | Automatic weather changes |
| `Moves.swift` / `Society.swift` | Weather moves, mishaps and habits; reactions to each other |
| `Wardrobe.swift` | Clothes and accessories for each weather |
| `Parachute.swift` | The parachute they come down on when a window closes |
| `LockScreen.swift` | Showing windows above the lock screen |
| `DockLocator.swift` | Finding the Dock |
| `AppController.swift` | Windows, menu, hotkey, power saving |

## License

[MIT](LICENSE)
