# Bao: a little 3D desktop companion for macOS

Bao is a chubby mochi blob with a leaf sprout who lives on your desktop in a transparent,
always-on-top window, and dresses for your local weather.

## Run
```bash
./build.sh          # needs Xcode or the Command Line Tools (xcode-select --install)
open build/Bao.app
```
Bao appears near the bottom-right corner, with a 🌿 leaf icon in the menu bar.

## Play
- **Drag** Bao anywhere. Its little legs dangle while you carry it.
- **Click** to poke (squish, hearts). **Double-click** to make it spin.
- Bao's eyes follow your cursor. Hover to see the current weather.
- **Right-click** Bao or use the menu bar leaf for: live weather or previewing each mood, setting your city, size, hide, and quit.
- Clicks on the empty space around Bao go through to the apps underneath.

## Weather moods
| Weather | Bao |
|---|---|
| Sunny | Sunglasses, spinning sun |
| Cloudy / fog | A drifting cloud overhead |
| Rain | Holds a yellow umbrella in the rain |
| Snow | Red beanie with pompom, falling snow |
| Thunderstorm | Umbrella, dark cloud, lightning that startles Bao |
| Night | Nightcap, moon, twinkling stars, sleepy "z"s (click to wake it) |

Weather comes from [Open-Meteo](https://open-meteo.com) (free, no API key). Location is your city
if you set one, otherwise an approximate location from your IP address. It refreshes every 15 minutes.

## Code
- `Character.swift`: the character, built from SceneKit shapes, plus its animations and weather outfits
- `CompanionView.swift`: drag, click and click-through handling
- `AppDelegate.swift`: the transparent window, menu bar menu and weather refresh
- `Weather.swift`: location and Open-Meteo lookup
