# Handoff: Litrex addon tutorial video

Context for an AI agent (e.g. Antigravity) continuing this work. Branch: `ccr-53189e2e-ivyq0u`.

## Goal
A professional, vertical (1080×1920) **Turkish** tutorial video showing how to add an
addon ("eklenti") to the Litrex Flutter app, with an ElevenLabs Turkish voiceover.

## Current state (done)
- `litrex_eklenti_ekleme_tr.mp4` – 41.2 s, 30 fps, H.264 + AAC. Music bed + UI SFX, **no voiceover yet**.
- Two methods are shown:
  1. **OLibrary one-tap (0–13.6 s):** on `olibrary.space` the user taps "🚀 Uygulamaya Ekle",
     then "EKLENTİYİ UYGULAMAYA EKLE" in the modal. This opens Litrex through
     `olib://addon?url=https://olibrary.space/tgaddons.json`. The "Yeni Eklenti Ekle" prompt
     appears, the user taps "Evet", and a toast confirms.
     Real code: `lib/main.dart` (`_handleDeepLink`, `_showAddonPromptDialog`) and `server_files/index.php`.
  2. **Manual via Settings (13.6–41.2 s):** Profil → Ayarlar (gear) → Eklentiler → green + →
     paste `https://olibrary.space/tgaddons.json` → Kaydet → toast → row turns "Bağlı".
     Real code: `lib/screen/SettingScreen.dart` (`_buildAddonWidget`, `_showAddonManagerDialog`, `_showAddonInputDialog`).
  UI strings come from `lib/language/LauguageTr.dart`.

## Files
- `addon_tutorial.html` – the whole animation (HTML/CSS/JS, deterministic `window.render(t)`).
  Open it in a browser for a live preview. With `?capture` it waits for frame-by-frame rendering.
  - `renderMethodA(t)`: OLibrary part. `renderManual(tm)`: Settings part, with `tm = t - OFF` and `OFF = 13.2`.
  - Camera zoom keys: `camA` / `cam`. Finger paths: `pathA` / `path`. Taps: `tapsA` / `taps`.
- `make_audio.py` – synthesises the music bed + SFX (numpy only), timed to the same timeline. Output is a 48 kHz stereo WAV.
- `voiceover_tr.md` – the 12 Turkish VO lines with start times.

## How to rebuild
```bash
# 1) frames (Playwright + Chromium), 1236 PNGs at 2x scale
node render2.js full ./frames      # loads addon_tutorial.html?capture, calls window.render(i/30)
# 2) audio
python3 make_audio.py sound.wav
# 3) mux
ffmpeg -framerate 30 -i frames/f%04d.png -i sound.wav -c:v libx264 -pix_fmt yuv420p -crf 18 \
  -preset slow -af "loudnorm=I=-18:TP=-1.5:LRA=11" -ar 48000 -c:a aac -b:a 192k -shortest \
  -movflags +faststart litrex_eklenti_ekleme_tr.mp4
```
`render2.js` (in this folder) does the following:
- opens a 540×960 viewport with deviceScaleFactor 2;
- awaits `window.__ready`;
- reads `window.DURATION`;
- for each frame, calls `window.render(t)` and saves a screenshot.

## Remaining work
1. **Voiceover.** ElevenLabs voice "Esra – Turkish, Warm & Energetic" (`ZhrIHPNLdQmOQi3cbKBI`), model `eleven_v4`.
   - Lines 1, 6–12 in `voiceover_tr.md` were already generated in the ElevenLabs flow
     "Litrex Eklenti Videosu – TR Seslendirme" (`foJF9zXuTpa7H0jRf67g`).
   - Lines 2–5 (OLibrary part) still need to be generated.
   - Download each line as an MP3, place each at its start time, and duck the music by about 8–10 dB under speech.
     Example: ffmpeg `adelay` per clip, then `amix`, then `sidechaincompress` against the music.
     Then re-mux with the existing video (`-c:v copy`).
2. Optional: Azerbaijani / English versions (swap the strings in `addon_tutorial.html` and re-render).
