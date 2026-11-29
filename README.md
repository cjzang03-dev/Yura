# Yura 💜

**Your Ultra Reliable Assistant**: Hiro's personal AI companion that lives in her own little world on his laptop and phone.

She talks and listens, blinks and breathes, lights up in her mode's colour, and moves between her room, the garden and the café. Her world follows the real time, weather and season in Bhutan.

## Phase 1: what's included

- **Yura in her places:** her room, the garden (daytime; darkened at night), and the café (evenings)
- **Day and night** from real sunrise and sunset
- **Live weather** (free, no key): rain, thunderstorms, snow, fog and clouds show in her windows
- **Bhutan's seasons:** spring petals, summer fireflies, autumn leaves, winter frost
- **Animation:** blinking, breathing, lip movement while talking, a happy face when she laughs
- **Voice:** she speaks with a free American English voice, with her tone changing by mood. You talk by tapping her, pressing **Space**, or using the 🎤 button.
- **Personality:** kind, a little tsundere, medium roasts, calls you Hiro or Boss, talks about work only when you bring it up
- **Modes by colour:** 💜 normal, 💙 teacher, 💛 business, 💚 translator, 🧡 roast, grey do-not-disturb. You switch by just asking her.
- **She changes herself when you ask:** "talk slower", "make your voice deeper", "try another voice", "turn off captions", "don't talk out loud", "roast me with no mercy", "turn off the weather effects", "I'm in Paro now", "glow pink". A note in the chat shows each change.
- **Your personal rules:** "call me Chief", "no emojis", "keep answers short". She follows them always. See and delete them in Settings.
- **Wishlist:** when she can't do something, she adds it to her wishlist (Settings → Copy list) so it can be built later.
- **Floating orb** (Chrome/Edge on computers): the ⤢ button shrinks her into an always-on-top orb
- **Installable** on laptop and phone, and opens fast
- **Private:** your key, settings and chat stay on your device. Messages go only to the brain (Gemini).

Not yet (later phases): memory between chats, reminders, opening apps, image/video, wake word, Claude brain.

## Setup

1. **Get a free Gemini key:** go to https://aistudio.google.com/apikey → sign in with Google → **Create API key** → copy it.
2. **Open Yura:** https://cjzang03-dev.github.io/Yura/ in **Chrome**.
3. Tap ⚙️ **Settings** → paste the key into **Gemini API key**.
4. Allow the microphone when Chrome asks.
5. **Install her:**
   - Laptop: Chrome's address bar → install icon (⊕) → **Install**.
   - Android: Chrome menu ⋮ → **Add to Home screen** / **Install app**.

## Testing tricks

Add these to the address to preview things (remove them to go back to live):

| Example | What it does |
|---|---|
| `?weather=rain` | rain, storm, snow, fog, cloudy, clear |
| `?season=spring` | spring, summer, autumn, winter |
| `?time=night` | day or night |
| `?place=garden` | room, garden, cafe |
| `?mode=roast` | normal, teacher, business, translator, roast, dnd |

The same weather, season and time tests are in **Settings → Test weather, season and time**.

## Adding a new place

1. Save pictures as `assets/source/place_<name>_day.png` and/or `place_<name>_night.png` (16:9, empty center, no people or text).
2. Run `python3 tools/make_frames.py`.
3. Add the place in `js/places.js` (name, description, which times exist, window area).

## Files

```
index.html          the app page
css/style.css       look and layout
js/app.js           connects everything: chat, talking, settings
js/brain.js         the AI brain (Gemini now, swappable later)
js/persona.js       who Yura is: personality, rules, modes
js/voice.js         speaking and listening
js/avatar.js        blinking, mouth, happy face
js/scene.js         places, day/night, weather, seasons
js/places.js        list of Yura's places
js/orb.js           floating background orb
sw.js               offline + install support
assets/             Yura's frames, places, original pictures
tools/make_frames.py  builds the frames and place pictures from assets/source
```
