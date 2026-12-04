# Glass Flood

A glass theme for Spicetify that changes colour with your music: the playing song's cover glows behind clear glass, and every playlist, album and artist page takes on its cover's colour.

[![The options menu switching looks, then the colours changing with the next song](demo.webp)](demo.mp4)

The options menu in use, then a song change. Click it for the full-quality video.

![Glass Flood with a cool blue cover playing](preview-blue.png)

![The same page with a warm orange cover playing](preview-warm.png)

- The playing song's cover, blurred, sits behind the whole app and fades when the song changes.
- The sidebar, main view, right panel and player bar are clear glass over it.
- Playlist, album, artist and Liked Songs pages fill with their own colour from top to bottom, fading into the song backdrop.
- Play buttons and highlights take the cover's accent colour.
- Right-click menus are frosted glass.
- An optional visualizer flashes the backdrop on bass hits and sends liquid ripples through it on snares and smaller hits.

## It stays smooth

Most glass themes lag because every panel blurs whatever is behind it on every frame. Glass Flood doesn't do that:

- The cover is blurred once per song into a 96px canvas and stretched. The panels are plain see-through colour, which costs nothing to draw.
- The only live blur is on right-click menus, which are small and only exist while open.
- The script runs when the song or the page changes. Nothing runs while you scroll, hover or drag.

On a 317-song playlist at 120 Hz, scroll frame times and hover response measured the same with Glass Flood as with a plain theme.

## Options

The droplet button in the top bar opens a small menu. Choices are remembered.

- **Presets**: Classic, Cinematic, Calm and Glassy set the look in one click (they leave the visualizer as it is).
- **Page colour**: Flood (the page colour runs top to bottom), Top fade (only behind the header, fading out as you scroll) or Off (plain glass over the song backdrop).
- **Backdrop**: Still, Drift (a slow sway), Float (a slow loop) or Flow, which moves the blurred cover like liquid. Flow draws a tiny canvas at most 30 times a second. All motion stops while music is paused or the window is hidden.
- **Glass**: Clear, or Liquid, which adds a polished rim and a light reflection.
- **Visualizer**: Off, Glow (a flash of light from the middle of the screen on bass hits and kicks), Ripple (a liquid ripple through the backdrop on snares, hats and smaller hits) or Both. **Punch** sets how strong they are. The delay of Bluetooth headphones is measured and allowed for automatically; **Sync** nudges the effects later or earlier if they still feel off.
- **Tint**, **Speed**, **Blur**, **Brightness**: how dark the glass is, how fast the backdrop moves, and how soft and bright the cover behind everything is.

### How the visualizer hears the music

Spotify plays audio outside the page, so no theme can listen to it directly. Glass Flood loads Spotify's own analysis of each song (once per song, only while the visualizer is on), which lists every hit with its exact time, how sharply it lands and how bright it sounds. Bass-heavy hits that have just arrived are bass; the rest are ripples. The light is drawn from the playback position, so it stays in sync through seeks and skips. Podcasts and local files have no analysis, so they play without effects.

The analysis only marks about two kicks in three, so some bass hits get no flash. On a Mac, Glass Flood Live fixes that.

### Glass Flood Live (macOS, optional)

A small background helper that listens to the sound Spotify is playing and tells the theme the instant a bass hit or a smaller hit lands. With it running, every hit flashes, on any song, podcast or local file, and the song analysis isn't used.

```sh
./live/install.sh
```

Then restart Spotify, play something with the visualizer on, and allow audio recording when macOS asks. `./live/uninstall.sh` removes it. It needs macOS 14.4 or later and Apple's command line tools (`xcode-select --install`).

What it does and doesn't do:

- It taps Spotify's audio only: never the microphone, never other apps. Nothing is saved or sent anywhere; each 5 ms of sound becomes at most "a hit happened, this strong".
- It only listens while the theme is connected, which is only while music plays with the visualizer on. macOS shows its audio-recording indicator during that time.
- Hits go out on a socket bound to your own Mac (`127.0.0.1:47873`), and only Spotify's page is allowed to connect.

It uses the same small canvas as Flow, at up to 60 frames a second and only while music plays; scroll and frame times measured the same with it on. Flashes are capped at three a second, and the visualizer stays off when the system asks for reduced motion.

Playlist, album, artist, show and library pages also lose the strip that slides over the header while scrolling, for a cleaner top.

## Install

**Marketplace:** open the Themes tab, sort by recently updated (or scroll down, since new themes have few stars) and install Glass Flood.

**Manually (macOS / Linux):**

```bash
git clone https://github.com/Biilow/spicetify-glass-flood.git
cd spicetify-glass-flood
./install.sh
```

**Manually (Windows):** in PowerShell,

```powershell
git clone https://github.com/Biilow/spicetify-glass-flood.git
cd spicetify-glass-flood
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

Or download the repo as a ZIP, unzip it, and run the last line inside the folder.

**Keep it after Spotify updates:** Spotify updates wipe Spicetify, themes included. [Spicetify Updater](https://github.com/Biilow/spicetify-updater) puts it back automatically, checks Spotify still works, and rolls back if it doesn't. It runs on macOS, and on Windows as a [beta](https://github.com/Biilow/spicetify-updater#windows-beta).

## Compatibility

Tested on Spotify 1.3.10 with Spicetify 2.46.7, alongside the Spicy Lyrics extension. It hooks onto Spotify's ids, test ids and readable class names rather than the hashed ones, so it should survive most Spotify updates. If something looks wrong after an update, open an issue with a screenshot.

## Uninstall

Pick another theme in Marketplace, or run:

```bash
spicetify config current_theme "" color_scheme ""
spicetify apply
```

## Credits

The Drift and Float motion, the presets and the cleaner page top are ideas borrowed from [Luminous](https://github.com/streetraceing/luminous) (MIT). The Flow backdrop is inspired by the dynamic background in [Spicy Lyrics](https://github.com/Spikerko/spicy-lyrics); its code is not used.

## License

MIT
