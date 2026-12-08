# Bao: a little 3D desktop companion for macOS

Bao is a chubby needle-felted teddy bear (rosy cheeks, bump eyebrows, round belly) who lives on your
desktop in a transparent, always-on-top window, and dresses for your local weather. The bear and its
fuzzy wool texture are generated in code: there are no model or image files.

## Run
```bash
./build.sh          # needs Xcode or the Command Line Tools (xcode-select --install)
open build/Bao.app
```
Bao appears near the bottom-right corner, with a 🌿 leaf icon in the menu bar.

## Play
- **Drag** Bao anywhere. Its little legs dangle while you carry it.
- **Drop it near a screen edge** and it grips the edge with its paws and peeks in from that side
  (upside down from the top edge, sideways from the left and right edges). Drag it away to stand it up again.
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
| Snow | Red felt beanie with pompom, falling snow |
| Thunderstorm | Umbrella, dark cloud, lightning that startles Bao |
| Night | Nightcap, moon, twinkling stars, sleepy "z"s (click to wake it) |

Weather comes from [Open-Meteo](https://open-meteo.com) (free, no API key). Location is your city
if you set one, otherwise an approximate location from your IP address. It refreshes every 15 minutes.

## Code
- `Character.swift`: the bear, built from SceneKit shapes, plus its animations, edge clinging and weather outfits
- `Felt.swift`: procedural felted-wool texture (fibre colour + normal map) and fuzzy rim light
- `CompanionView.swift`: drag, click and click-through handling
- `AppDelegate.swift`: the transparent window, menu bar menu and weather refresh
- `Weather.swift`: location and Open-Meteo lookup
