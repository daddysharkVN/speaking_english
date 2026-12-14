# TED Speaking AI Server

FastAPI backend adapted from the open-source [Discute](https://github.com/5uru/Discute)
project (Apache-2.0): Whisper speech-to-text, Kokoro text-to-speech, and
optional Groq LLM coaching/dialogue generation.

## Run (development, same machine / LAN)

```bash
cd server
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
# CPU-only torch wheels are much smaller:
# .venv/bin/pip install --index-url https://download.pytorch.org/whl/cpu torch torchaudio

GROQ_API_KEY=gsk_... \            # optional: enables LLM dialogue + coaching
GROQ_MODEL=gemma2-9b-it \        # optional
.venv/bin/uvicorn main:app --host 0.0.0.0 --port 3000
```

Without `GROQ_API_KEY` the server still works: TTS/Whisper run locally and
conversation generation falls back to seeded templates (`source: "seed"`).
Speech analysis then uses transcript-vs-expected-text similarity — never
fabricated scores.

## Endpoints

| Method | Path | Description |
|---|---|---|
| GET | `/health` | Engine readiness (`ttsReady`, `whisperReady`, `groqConfigured`) |
| POST | `/tts` | `{text, voice, speed}` → `audio/wav` (cached on disk by hash) |
| POST | `/speech/analyze` | multipart `audio`, `expected_text`, `content_id`, `content_type`, `topic_key` → transcript, pronunciation/fluency scores, CEFR, feedback, corrections |
| POST | `/conversations/generate` | `{topic, level, seed}` → office dialogue JSON (Groq if configured, else seed) |

Voices: `af_heart`, `af_bella`, `am_fenrir`, `bf_emma`, `bm_fable`.

## Point the Flutter app at this server

```bash
# Android emulator (host machine is 10.0.2.2 from inside the emulator)
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000

# Physical phone on the same Wi-Fi: use this machine's LAN IP
flutter run --dart-define=API_BASE_URL=http://192.168.1.10:3000
```

## Tests (no engines required)

```bash
.venv/bin/python -m unittest test_server -v
```
