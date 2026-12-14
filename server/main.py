"""TED Speaking AI server.

Adapted from the open-source Discute project (Apache-2.0):
Whisper STT + Kokoro TTS + Groq LLM coaching, exposed as a small
FastAPI service for the Flutter app.

Fixes vs. the original Discute scripts:
- Whisper/Kokoro models are loaded once (not per request).
- Kokoro output concatenates *all* generated chunks (the original
  returned only the first chunk, truncating long text).
- TTS speed/voice are request parameters.
- Groq key is read from the server environment only.
- Without a Groq key, conversation generation falls back to seeded
  templates and coaching to heuristic feedback (never fake scores).
"""

import hashlib
import io
import json
import os
import random
import re
import tempfile
import threading
from difflib import SequenceMatcher
from typing import Optional

from fastapi import FastAPI, File, Form, HTTPException, UploadFile
from fastapi.responses import Response
from pydantic import BaseModel, Field

app = FastAPI(title="TED Speaking AI Server")

VOICES = {
    "af_heart",
    "af_bella",
    "am_fenrir",
    "bf_emma",
    "bm_fable",
}
DEFAULT_VOICE = "af_heart"

CACHE_DIR = os.path.join(os.path.dirname(__file__), "cache", "tts")
os.makedirs(CACHE_DIR, exist_ok=True)

_tts_lock = threading.Lock()
_whisper_lock = threading.Lock()
_kokoro_pipeline = None
_whisper_model = None


def _groq_api_key() -> Optional[str]:
    return os.environ.get("GROQ_API_KEY") or None


# --------------------------------------------------------------------------
# Health
# --------------------------------------------------------------------------


@app.get("/health")
def health():
    return {
        "status": "ok",
        "ttsReady": _module_available("kokoro"),
        "whisperReady": _module_available("whisper"),
        "groqConfigured": _groq_api_key() is not None,
        "voices": sorted(VOICES),
    }


def _module_available(name: str) -> bool:
    try:
        __import__(name)
        return True
    except Exception:
        return False


# --------------------------------------------------------------------------
# TTS (Kokoro, cached on disk by content hash)
# --------------------------------------------------------------------------


class TtsRequest(BaseModel):
    text: str = Field(min_length=1, max_length=4000)
    voice: str = DEFAULT_VOICE
    speed: float = Field(default=1.0, ge=0.5, le=2.0)


def _get_kokoro_pipeline():
    global _kokoro_pipeline
    if _kokoro_pipeline is None:
        from kokoro import KPipeline

        _kokoro_pipeline = KPipeline(lang_code="a")
    return _kokoro_pipeline


@app.post("/tts")
def text_to_speech(req: TtsRequest):
    if req.voice not in VOICES:
        raise HTTPException(status_code=400, detail=f"Unknown voice: {req.voice}")
    cache_key = hashlib.sha256(
        f"{req.voice}|{req.speed:.2f}|{req.text}".encode()
    ).hexdigest()
    cache_path = os.path.join(CACHE_DIR, f"{cache_key}.wav")
    if os.path.exists(cache_path):
        with open(cache_path, "rb") as f:
            return Response(f.read(), media_type="audio/wav", headers={"X-Cache": "hit"})

    try:
        import torch

        pipeline = _get_kokoro_pipeline()
    except Exception as e:
        raise HTTPException(status_code=503, detail=f"TTS engine unavailable: {e}")

    text = req.text.replace("\n", " ")
    with _tts_lock:
        chunks = []
        for _, _, audio in pipeline(text, voice=req.voice, speed=req.speed, split_pattern=r"\n+"):
            chunks.append(audio)
        if not chunks:
            raise HTTPException(status_code=503, detail="TTS produced no audio")
        waveform = torch.cat(chunks, dim=0) if len(chunks) > 1 else chunks[0]
        # torchaudio.save now requires torchcodec; soundfile writes WAV
        # directly and is already a server dependency.
        import soundfile as sf

        buffer = io.BytesIO()
        sf.write(buffer, waveform.detach().cpu().numpy(), 24000, format="WAV")
        data = buffer.getvalue()

    with open(cache_path, "wb") as f:
        f.write(data)
    return Response(data, media_type="audio/wav", headers={"X-Cache": "miss"})


# --------------------------------------------------------------------------
# Speech analysis (Whisper + expected-text similarity + optional Groq coach)
# --------------------------------------------------------------------------


def _get_whisper_model():
    global _whisper_model
    if _whisper_model is None:
        import whisper

        _whisper_model = whisper.load_model("base.en")
    return _whisper_model


def _normalize_words(text: str) -> list[str]:
    return re.findall(r"[a-z0-9']+", text.lower())


def _similarity_score(expected: str, heard: str) -> float:
    exp_words = _normalize_words(expected)
    heard_words = _normalize_words(heard)
    if not exp_words:
        return 0.0
    if not heard_words:
        return 0.0
    ratio = SequenceMatcher(None, exp_words, heard_words).ratio()
    return round(max(0.0, min(1.0, ratio)) * 100)


def _fluency_score(word_count: int, duration_seconds: float) -> float:
    if duration_seconds <= 0 or word_count < 3:
        return 55.0
    wpm = word_count / (duration_seconds / 60.0)
    # Comfortable speaking pace is roughly 110–170 wpm.
    deviation = 0 if 110 <= wpm <= 170 else min(abs(wpm - 110), abs(wpm - 170))
    return round(max(30.0, 100.0 - deviation * 0.5))


def _cefr_band(pronunciation: float, fluency: float) -> str:
    avg = (pronunciation + fluency) / 2
    if avg >= 85:
        return "B2"
    if avg >= 70:
        return "B1"
    if avg >= 50:
        return "A2"
    return "A1"


def _word_corrections(expected: str, heard: str) -> list[dict]:
    exp_words = _normalize_words(expected)
    heard_words = _normalize_words(heard)
    matcher = SequenceMatcher(None, exp_words, heard_words)
    corrections = []
    for tag, i1, i2, j1, j2 in matcher.get_opcodes():
        if tag == "equal" or len(corrections) >= 5:
            continue
        exp_phrase = " ".join(exp_words[i1:i2])
        heard_phrase = " ".join(heard_words[j1:j2])
        if tag == "replace" and exp_phrase and heard_phrase:
            corrections.append({
                "original": heard_phrase,
                "correction": exp_phrase,
                "explanation": "Say the expected phrase here.",
            })
        elif tag == "insert" and exp_phrase:
            corrections.append({
                "original": "",
                "correction": exp_phrase,
                "explanation": "This part was missing.",
            })
        elif tag == "delete" and heard_phrase:
            corrections.append({
                "original": heard_phrase,
                "correction": "",
                "explanation": "This part was not in the text.",
            })
    return corrections


async def _groq_coach(expected: str, heard: str, cefr: str) -> Optional[dict]:
    api_key = _groq_api_key()
    if not api_key:
        return None
    import httpx

    prompt = (
        "You are an English speaking coach for an intermediate (B1/B2) learner. "
        "Compare the expected text with what the learner said. Reply with JSON only: "
        '{"cefr": "B1", "feedback": "one concise paragraph", '
        '"corrections": [{"original": "...", "correction": "...", "explanation": "..."}]}\n'
        f"Expected: {expected}\nHeard: {heard}\nHeuristic CEFR: {cefr}"
    )
    try:
        async with httpx.AsyncClient(timeout=30) as client:
            resp = await client.post(
                "https://api.groq.com/openai/v1/chat/completions",
                headers={"Authorization": f"Bearer {api_key}"},
                json={
                    "model": os.environ.get("GROQ_MODEL", "gemma2-9b-it"),
                    "messages": [{"role": "user", "content": prompt}],
                    "temperature": 0.3,
                },
            )
            resp.raise_for_status()
            content = resp.json()["choices"][0]["message"]["content"]
            return json.loads(_extract_json(content))
    except Exception:
        return None


def _extract_json(content: str) -> str:
    content = content.strip()
    if content.startswith("```"):
        content = content.strip("`")
        if content.startswith("json"):
            content = content[4:]
    start = content.find("{")
    end = content.rfind("}")
    if start >= 0 and end > start:
        return content[start : end + 1]
    return content


@app.post("/speech/analyze")
async def analyze_speech(
    audio: UploadFile = File(...),
    expected_text: str = Form(...),
    content_id: str = Form(default=""),
    content_type: str = Form(default="ted"),
    topic_key: str = Form(default=""),
):
    try:
        model = _get_whisper_model()
    except Exception as e:
        raise HTTPException(status_code=503, detail=f"Whisper engine unavailable: {e}")

    suffix = os.path.splitext(audio.filename or "audio.m4a")[1] or ".m4a"
    with tempfile.NamedTemporaryFile(delete=False, suffix=suffix) as tmp:
        tmp.write(await audio.read())
        tmp_path = tmp.name
    try:
        with _whisper_lock:
            result = model.transcribe(tmp_path, fp16=False)
    finally:
        if os.path.exists(tmp_path):
            os.unlink(tmp_path)

    transcription = (result.get("text") or "").strip()
    segments = result.get("segments") or []
    duration = float(segments[-1]["end"]) if segments else 0.0
    word_count = len(_normalize_words(transcription))

    pronunciation = float(_similarity_score(expected_text, transcription))
    fluency = float(_fluency_score(word_count, duration))
    cefr = _cefr_band(pronunciation, fluency)
    corrections = _word_corrections(expected_text, transcription)

    coach = await _groq_coach(expected_text, transcription, cefr)
    if coach:
        cefr = coach.get("cefr") or cefr
        feedback = coach.get("feedback") or ""
        if isinstance(coach.get("corrections"), list) and coach["corrections"]:
            corrections = coach["corrections"][:5]
    else:
        feedback = (
            f"Match to the text: {int(pronunciation)}%. "
            + ("Good pacing — keep this rhythm." if fluency >= 70 else "Try to keep a steadier pace and finish every word.")
        )

    return {
        "transcription": transcription,
        "pronunciationScore": pronunciation,
        "fluencyScore": fluency,
        "pronunciation_score": pronunciation,
        "fluency_score": fluency,
        "cefr": cefr,
        "feedback": feedback,
        "corrections": corrections,
        "durationSeconds": duration,
        "contentId": content_id,
        "contentType": content_type,
        "topicKey": topic_key,
    }


# --------------------------------------------------------------------------
# Office conversation generation (Groq when configured, seeded otherwise)
# --------------------------------------------------------------------------

TOPICS = ["Engineering", "Chip Design", "AI Technology", "Computer Science"]

_SCENARIOS = {
    "Engineering": {
        "roles": ("Alex (Team Lead)", "Jordan (Software Engineer)"),
        "projects": ["the mobile app release", "the payment service migration", "the realtime sync feature"],
        "issues": ["a flaky integration test", "a memory leak in the background worker", "a slow database query"],
        "tools": ["the CI pipeline", "the staging environment", "the monitoring dashboard"],
        "vocab": [
            ("standup", "A short daily team meeting to share progress and blockers."),
            ("code review", "A colleague checks your code before it is merged."),
            ("rollback", "Undoing a deployment to restore the previous version."),
            ("blocker", "Something that stops you from finishing your work."),
            ("regression", "A change that breaks something that used to work."),
        ],
    },
    "Chip Design": {
        "roles": ("Priya (Design Lead)", "Marcus (RTL Engineer)"),
        "projects": ["the next-gen SoC tape-out", "the low-power SRAM redesign", "the AI accelerator block"],
        "issues": ["a timing violation at 2.5 GHz", "clock domain crossing metastability", "an area over-budget cell"],
        "tools": ["the STA report", "the synthesis flow", "the verification regression"],
        "vocab": [
            ("tape-out", "Sending the final chip design to fabrication."),
            ("timing closure", "Making sure every path meets its clock deadline."),
            ("metastability", "An unstable state when async signals are sampled."),
            ("pipeline", "Splitting work into stages that run in parallel."),
            ("utilization", "How much of the die area your design occupies."),
        ],
    },
    "AI Technology": {
        "roles": ("Sofia (ML Engineer)", "Daniel (Product Manager)"),
        "projects": ["the on-device summarization model", "the recommendation refresh", "the coding assistant pilot"],
        "issues": ["inference latency on mid-range phones", "hallucinated citations in the demo", "dataset drift after the holidays"],
        "tools": ["the evaluation harness", "the A/B test setup", "the model registry"],
        "vocab": [
            ("inference", "Running a trained model to get predictions."),
            ("fine-tuning", "Training a model further on your own data."),
            ("latency", "How long a request takes to return a result."),
            ("hallucination", "When a model confidently outputs wrong facts."),
            ("benchmark", "A standard test used to compare models."),
        ],
    },
    "Computer Science": {
        "roles": ("Emma (Senior Engineer)", "Liam (Engineer)"),
        "projects": ["the distributed cache layer", "the log pipeline redesign", "the search indexing job"],
        "issues": ["hot partitions in the cluster", "an O(n^2) deduplication loop", "stale reads after failover"],
        "tools": ["the load balancer", "the write-ahead log", "the profiler"],
        "vocab": [
            ("throughput", "How much work a system completes per second."),
            ("idempotency", "Running an operation twice has the same effect as once."),
            ("sharding", "Splitting data across multiple servers."),
            ("consistency", "Every reader sees the same latest data."),
            ("amortized", "Cost averaged over many operations."),
        ],
    },
}


def _seed_dialogue(topic: str, level: str, seed: int) -> dict:
    data = _SCENARIOS[topic]
    rng = random.Random(seed)
    lead, engineer = data["roles"]
    project, issue, tool = (
        rng.choice(data["projects"]),
        rng.choice(data["issues"]),
        rng.choice(data["tools"]),
    )
    day = rng.choice(["Monday", "Tuesday", "Wednesday", "Thursday", "Friday"])
    script = [
        (lead, f"Morning, thanks for joining. Today I want to focus on {project} and where we stand."),
        (engineer, f"Sure. The main thing on my mind is {issue}, and it is starting to affect our schedule."),
        (lead, f"Let's dig into that. Have you checked {tool} yet to see how widespread the problem is?"),
        (engineer, "I have. The dashboards look fine in staging, but production behaves differently under load."),
        (lead, "That pattern usually points to a configuration gap. What would you need to reproduce it safely?"),
        (engineer, "A realistic traffic replay would help, plus two hours of uninterrupted focus this week."),
        (lead, f"Okay, I will protect your time on {day}. Update me after the replay, and we will decide together."),
        (engineer, "Perfect. I will post a short summary in the channel and flag any risk to the deadline early."),
    ]
    vocab = rng.sample(data["vocab"], k=min(4, len(data["vocab"])))
    return {
        "id": f"{hashlib.sha1(f'{topic}|{seed}'.encode()).hexdigest()[:12]}",
        "topic": topic,
        "title": f"{topic}: {project.title()}",
        "level": level,
        "turns": [
            {"speaker": speaker, "role": speaker.split("(")[-1].rstrip(")"), "text": text}
            for speaker, text in script
        ],
        "vocabulary": [{"term": t, "definition": d} for t, d in vocab],
        "source": "seed",
    }


class ConversationRequest(BaseModel):
    topic: str
    level: str = "B1"
    seed: int = 0


@app.post("/conversations/generate")
async def generate_conversation(req: ConversationRequest):
    if req.topic not in TOPICS:
        raise HTTPException(status_code=400, detail=f"Unknown topic: {req.topic}")
    seed_dialogue = _seed_dialogue(req.topic, req.level, req.seed)
    api_key = _groq_api_key()
    if not api_key:
        return seed_dialogue
    try:
        import httpx

        prompt = (
            "Create ONE short office English conversation script for an intermediate "
            f"(level {req.level}) learner about '{req.topic}'. Two speakers only. "
            "Reply with JSON only: "
            '{"title": "...", "turns": [{"speaker": "...", "role": "...", "text": "..."}], '
            '"vocabulary": [{"term": "...", "definition": "..."}]} '
            "Use 8-10 turns, natural workplace English, no markdown fences."
        )
        async with httpx.AsyncClient(timeout=30) as client:
            resp = await client.post(
                "https://api.groq.com/openai/v1/chat/completions",
                headers={"Authorization": f"Bearer {api_key}"},
                json={
                    "model": os.environ.get("GROQ_MODEL", "gemma2-9b-it"),
                    "messages": [{"role": "user", "content": prompt}],
                    "temperature": 0.8,
                },
            )
            resp.raise_for_status()
            content = resp.json()["choices"][0]["message"]["content"]
            parsed = json.loads(_extract_json(content))
            turns = parsed.get("turns") or []
            if len(turns) < 6:
                raise ValueError("too few turns")
            return {
                "id": seed_dialogue["id"],
                "topic": req.topic,
                "title": parsed.get("title") or seed_dialogue["title"],
                "level": req.level,
                "turns": turns,
                "vocabulary": parsed.get("vocabulary") or seed_dialogue["vocabulary"],
                "source": "groq",
            }
    except Exception:
        fallback = dict(seed_dialogue)
        fallback["source"] = "seed-fallback"
        return fallback
