# Yura 💜

> **Phone app:** download the latest `yura.apk` from [Releases](https://github.com/cjzang03-dev/yura/releases/latest). It's built automatically from `app/` (Flutter) by GitHub Actions. The web version below still works in any browser.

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
- **Opens apps and sites:** YouTube, Maps, Google, Spotify, Instagram, TikTok… On the phone, links open the real apps. WhatsApp, SMS and email messages are written for you, and you tap Send. Calls open the dialer.
- **Memory:** she remembers lasting things about you (Settings → What Yura remembers). "What do you know about me?", "forget that".
- **Today tab:** your plan and reminders. "Plan my day", "remind me at 5 to call Mom". Reminders ring as notifications while she's running; the 📅 button adds them to Google Calendar so they ring even when she's closed.
- **Contacts:** for WhatsApp, SMS and calls (Settings → Contacts, or just tell her a number).
- **She speaks first:** a greeting with the weather and your plan, break reminders after 90 minutes, a night check-in.
- **Daily routine:** garden in the morning, her room by day, the café in the evening. Asking her to go somewhere wins for two hours.
- **PIN lock:** asked when she opens, before Settings, and before erasing her memory.
- **Run in background** (Settings → Background): keeps reminders and notifications going while she's minimized.
- **Two brains:** Gemini (free, the default) and Claude (paid, ready for later). If one runs out (limit or credits) and the other has a key, she switches by herself.
- **Private:** your keys, settings and chat stay on your device. Messages go only to the brain you choose.

Not yet: laptop helper (open programs, volume…), automatic sync, web search, lessons with progress, social media studio, stocks practice, Android app.

### Foundations already in place for later phases
- `js/abilities.js`: every action Yura can take. A new ability = one new entry; she learns it automatically.
- `js/db.js`: long-term storage on the device (memories, plans, reminders, lessons) for Phase 2.
- `js/crypto.js`: passphrase encryption (AES-256) so Phase 2 sync uploads only locked data.
- `js/brain.js`: Gemini + Claude with automatic switching.

## Switching to Claude later (paid)
1. Create a key at https://console.anthropic.com/settings/keys and add prepaid credits (set a spending limit there).
2. ⚙️ Settings → **Which brain: Claude** → open **Claude brain** → paste the key.
3. Model: **Opus 5.5** (smartest, default), **Sonnet 5.5** (cheaper) or **Haiku 5.5** (cheapest). Thinking effort **Low** keeps chat fast and cheap.
Keep the Gemini key too: if Claude runs out of credits she falls back to Gemini.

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
js/brain.js         the AI brains: Gemini (free) and Claude (paid), with switching
js/abilities.js     everything Yura can do; new abilities plug in here
js/db.js            long-term storage on the device
js/crypto.js        passphrase encryption for sync
js/life.js          memories, tasks, reminders (saved on the device)
js/links.js         opening apps, sites, WhatsApp, calls, email
js/routine.js       reminders ringing, daily routine, check-ins, notifications
js/lock.js          PIN lock
js/persona.js       who Yura is: personality, rules, modes
js/voice.js         speaking and listening
js/avatar.js        blinking, mouth, happy face
js/scene.js         places, day/night, weather, seasons
js/places.js        list of Yura's places
js/orb.js           floating background orb
sw.js               offline + install support
assets/             Yura's frames, places, original pictures
tools/make_frames.py  builds the frames and place pictures from assets/source
tools/build_preview.py  packs everything into one preview HTML file
```
