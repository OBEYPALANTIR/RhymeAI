"""The eval harness and data generator send llama-server the app's exact
request: the inner prompt in the app's turn envelope, with no <bos>.

Run: python3 -m unittest discover -s finetune -p 'test_*.py'
"""

import json
import os
import sys
import threading
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

FINETUNE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if FINETUNE not in sys.path:
    sys.path.insert(0, FINETUNE)

from eval import cases, prompts, run_eval  # noqa: E402
from data import generate, teacher  # noqa: E402

GEMMA4_TEMPLATE = "{{ bos_token }}<|turn>{{ role }}\n{{ content }}<turn|>\n"
LEGACY_TEMPLATE = "{{ bos_token }}<start_of_turn>{{ role }}\n{{ content }}<end_of_turn>\n"


def app_request(user_prompt):
    """GGUFModelService.gemmaPrompt for a Gemma 4 model ("Writers Block/Writers
    Block/Services/GGUFModelService.swift" lines 476-478 and 490)."""
    return "<|turn>user\n" + user_prompt + "<turn|>\n<|turn>model\n"


def old_request(user_prompt):
    """What the harness and generator sent before (the legacy wrapper)."""
    return "<start_of_turn>user\n" + user_prompt + "\n<end_of_turn>\n<start_of_turn>model"


def sample_cases():
    """The first eval case of each task."""
    first = {}
    for case in cases.CASES:
        first.setdefault(case["task"], case)
    return list(first.values())


class FakeLlamaServer:
    """Records requests; answers /props, /completion and /v1/chat/completions."""

    def __init__(self, chat_template=GEMMA4_TEMPLATE):
        self.requests = []
        recorded = self.requests

        class Handler(BaseHTTPRequestHandler):
            def do_GET(self):
                recorded.append(("GET", self.path, None))
                self.reply({"chat_template": chat_template, "bos_token": "<bos>"})

            def do_POST(self):
                body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
                recorded.append(("POST", self.path, body))
                if self.path == "/tokenize":
                    self.reply({"tokens": [1] * (len(body["content"].encode()) // 3 + 1)})
                elif self.path == "/completion":
                    self.reply({"content": "glow", "tokens_predicted": 1})
                else:
                    self.reply({"choices": [{"message": {"content": "glow"}}]})

            def reply(self, payload):
                data = json.dumps(payload).encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)

            def log_message(self, *args):
                pass

        self.server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.port = self.server.server_address[1]
        self.url = "http://127.0.0.1:%d" % self.port

    def __enter__(self):
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        return self

    def __exit__(self, *exc):
        self.server.shutdown()
        self.server.server_close()

    def last_post(self):
        return [r for r in self.requests if r[0] == "POST"][-1]


class RequestEnvelopeTests(unittest.TestCase):
    def test_preceding_windows_match_the_shared_fixture(self):
        path = os.path.join(os.path.dirname(__file__), "../../shared/fixtures/local-lyric-window-v1.json")
        with open(path, encoding="utf-8") as handle:
            fixture = json.load(handle)
        for case in fixture["cases"]:
            with self.subTest(case=case["name"]):
                self.assertEqual(case["expected"], prompts.local_lyrics_context(
                    fixture["songs"][case["song"]], case["useWholeSongContext"], case["cursorLine"]))

    def test_token_budget_keeps_task_and_target_in_the_formatted_request(self):
        case = dict(sample_cases()[0], theme="火" * 6000, lyrics="[Verse]\n" + "海" * 3000,
                    section=("VERSE", 1), use_whole_song_context=True)
        prepared = run_eval.prepare_case(case)
        with FakeLlamaServer() as server:
            fitted = run_eval.fitted_request(server.port, prepared, prompts.GEMMA4)
            counts = [body for _, path, body in server.requests if path == "/tokenize"]
        self.assertGreater(len(counts), 1)
        self.assertTrue(all(body["add_special"] and body["parse_special"] for body in counts))
        self.assertEqual(counts[-1]["content"], fitted)
        self.assertLessEqual(len(fitted.encode()) // 3 + 1, 2048 - 384)
        self.assertIn(case["target_rhyme_line"], fitted)
        self.assertIn("Rules:", fitted)
        self.assertNotIn("海", fitted)

    def test_eval_request_is_the_app_envelope_byte_for_byte(self):
        with FakeLlamaServer() as server:
            for case in sample_cases():
                prepared = run_eval.prepare_case(case)
                user_prompt = prepared["user_prompt"]
                self.assertFalse(any(m in user_prompt for m in prompts.TURN_MARKERS))
                text = run_eval.request_text(prepared, prompts.GEMMA4)
                max_tokens = run_eval.N_PREDICT[case["task"]]
                run_eval.completion(server.port, text, [prompts.GEMMA4.end_of_turn], max_tokens)
                _, path, body = server.last_post()
                self.assertEqual(path, "/completion")
                self.assertEqual(body["n_predict"], max_tokens)
                self.assertEqual(body["temperature"], 0.7)
                self.assertEqual(body["min_p"], 0.05)
                self.assertEqual(body["prompt"].encode("utf-8"),
                                 app_request(user_prompt).encode("utf-8"))
                self.assertEqual(body["stop"], ["<turn|>"])
                self.assertNotIn("<bos>", body["prompt"])

    def test_eval_legacy_option_reproduces_the_old_request(self):
        legacy = prompts.ENVELOPE_OPTIONS["legacy"]
        for case in sample_cases():
            prepared = run_eval.prepare_case(case)
            self.assertEqual(run_eval.request_text(prepared, legacy),
                             old_request(prepared["user_prompt"]))
        self.assertEqual(legacy.end_of_turn, "<end_of_turn>")  # the old STOP

    def test_teacher_completion_sends_the_app_envelope(self):
        user_prompt = run_eval.prepare_case(sample_cases()[0])["user_prompt"]
        with FakeLlamaServer() as server:
            client = teacher.TeacherClient(server.url, api="completion", retries=0)
            self.assertEqual(client.generate(user_prompt, seed=7), "glow")
            _, path, body = server.last_post()
        self.assertEqual(path, "/completion")
        self.assertEqual(body["prompt"].encode("utf-8"), app_request(user_prompt).encode("utf-8"))
        self.assertEqual((body["stop"], body["seed"]), (["<turn|>"], 7))

    def test_teacher_legacy_option_reproduces_the_old_request(self):
        user_prompt = run_eval.prepare_case(sample_cases()[0])["user_prompt"]
        with FakeLlamaServer(LEGACY_TEMPLATE) as server:
            client = teacher.TeacherClient(server.url, api="completion", retries=0,
                                           envelope=prompts.ENVELOPE_OPTIONS["legacy"])
            client.generate(user_prompt)
            _, _, body = server.last_post()
        self.assertEqual(body["prompt"], old_request(user_prompt))
        self.assertEqual(body["stop"], ["<end_of_turn>"])

    def test_teacher_chat_sends_the_inner_prompt_unwrapped(self):
        # /v1/chat/completions applies the GGUF's own template server-side;
        # wrapping here would double the turn markers.
        user_prompt = run_eval.prepare_case(sample_cases()[0])["user_prompt"]
        with FakeLlamaServer() as server:
            teacher.TeacherClient(server.url, api="chat", retries=0).generate(user_prompt)
            _, path, body = server.last_post()
        self.assertEqual(path, "/v1/chat/completions")
        self.assertEqual(body["messages"], [{"role": "user", "content": user_prompt}])

    def test_generator_queries_and_stores_the_inner_prompt(self):
        case = dict(sample_cases()[0])
        seen = []

        class Client:
            def generate(self, user_prompt, seed=None):
                seen.append(user_prompt)
                return ""

        record, reason = generate.generate_one(Client(), case, "1-0-0")
        self.assertEqual((record, reason), (None, "empty_output"))
        case["id"] = "1-0-0"
        self.assertEqual(seen, [run_eval.prepare_case(case)["user_prompt"]])

    def test_served_template_is_checked_against_the_envelope(self):
        with FakeLlamaServer(GEMMA4_TEMPLATE) as server:
            self.assertIsNone(run_eval.envelope_mismatch(server.url, prompts.GEMMA4))
            self.assertIn("gemma4 turn markers",
                          run_eval.envelope_mismatch(server.url, prompts.GEMMA_LEGACY))
        with FakeLlamaServer(LEGACY_TEMPLATE) as server:
            self.assertIsNone(run_eval.envelope_mismatch(server.url, prompts.GEMMA_LEGACY))
            self.assertIsNotNone(run_eval.envelope_mismatch(server.url, prompts.GEMMA4))
        closed = FakeLlamaServer()
        closed.server.server_close()
        self.assertIn("could not read", run_eval.envelope_mismatch(closed.url, prompts.GEMMA4))

    def test_rewrite_context_trailing_newline_stays_on_selected_line(self):
        lyrics = "[Verse]\nfirst line here\nsecond line here\n\n[Chorus]\nlater line"
        start = lyrics.index("first")
        self.assertEqual(
            prompts.local_rewrite_lyrics_context(lyrics, start, "first line here\n", False),
            "[Verse]\nfirst line here",
        )
        self.assertEqual(
            prompts.local_rewrite_lyrics_context(lyrics, start, "first line here\r\n", True),
            "[Verse]\nfirst line here",
        )

    def test_rewrite_prompt_trims_boundary_breaks_and_whitespace_for_line_count(self):
        for selection, expected in [
            ("First line\n", "Return exactly 1 line."),
            ("First line\r\n", "Return exactly 1 line."),
            ("   \nFirst line\n   ", "Return exactly 1 line."),
            ("\r\nFirst line\r\n\r\nSecond line\r\n", "Return exactly 3 lines."),
        ]:
            with self.subTest(selection=selection):
                prompt = prompts.build_rewrite_prompt(
                    action="REPHRASE",
                    lyrics=selection,
                    selection=selection,
                    current_section="VERSE",
                    selection_start=0,
                )
                self.assertIn(expected, prompt)


if __name__ == "__main__":
    unittest.main()
