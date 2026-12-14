"""Lightweight server tests: no Kokoro/Whisper/Groq required."""

import unittest

from fastapi.testclient import TestClient

from main import app

client = TestClient(app)


class HealthTest(unittest.TestCase):
    def test_health(self):
        resp = client.get("/health")
        self.assertEqual(resp.status_code, 200)
        body = resp.json()
        self.assertEqual(body["status"], "ok")
        self.assertIn("af_heart", body["voices"])


class ConversationTest(unittest.TestCase):
    def test_seed_dialogue_shape(self):
        resp = client.post(
            "/conversations/generate",
            json={"topic": "Chip Design", "level": "B1", "seed": 42},
        )
        self.assertEqual(resp.status_code, 200)
        body = resp.json()
        self.assertEqual(body["topic"], "Chip Design")
        self.assertGreaterEqual(len(body["turns"]), 6)
        self.assertGreaterEqual(len(body["vocabulary"]), 1)
        for turn in body["turns"]:
            self.assertTrue(turn["speaker"])
            self.assertTrue(turn["text"])

    def test_seed_is_deterministic_and_varies(self):
        a = client.post("/conversations/generate", json={"topic": "Engineering", "seed": 1}).json()
        b = client.post("/conversations/generate", json={"topic": "Engineering", "seed": 1}).json()
        c = client.post("/conversations/generate", json={"topic": "Engineering", "seed": 2}).json()
        self.assertEqual(a["turns"], b["turns"])
        self.assertNotEqual(a["turns"], c["turns"])

    def test_unknown_topic_rejected(self):
        resp = client.post("/conversations/generate", json={"topic": "Cooking", "seed": 1})
        self.assertEqual(resp.status_code, 400)


class ValidationTest(unittest.TestCase):
    def test_tts_unknown_voice_rejected(self):
        resp = client.post("/tts", json={"text": "hello", "voice": "nope"})
        self.assertEqual(resp.status_code, 400)

    def test_analyze_requires_expected_text(self):
        resp = client.post(
            "/speech/analyze",
            files={"audio": ("a.m4a", b"fake", "audio/m4a")},
        )
        self.assertEqual(resp.status_code, 422)


if __name__ == "__main__":
    unittest.main()
