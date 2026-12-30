"""Tests for app_store_listing.py against a fake App Store Connect.

    python3 -m unittest discover .github/scripts
"""
import hashlib
import json
import subprocess
import tempfile
import threading
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from unittest import mock

import app_store_listing as listing

BUNDLE_ID = "com.example.app"


def png(width, height, extra=b""):
    return (b"\x89PNG\r\n\x1a\n" + b"\0\0\0\rIHDR" + width.to_bytes(4, "big") + height.to_bytes(4, "big")
            + b"\x08\x02\0\0\0" + extra)


def shot(shot_id, name, checksum, state="COMPLETE"):
    return {"id": shot_id, "attributes": {"fileName": name, "sourceFileChecksum": checksum,
                                          "assetDeliveryState": {"state": state, "errors": []}}}


class FakeStore:
    """Holds one editable 1.5 and one released 1.4, and serves the few endpoints the script uses."""

    def __init__(self):
        self.version = {"versionString": "1.5", "appVersionState": "PREPARE_FOR_SUBMISSION", "createdDate": "2026-12-01"}
        self.version_text = {"locale": "en-US", "description": "Old", "keywords": "old", "promotionalText": None,
                             "supportUrl": "https://old.example/s", "whatsNew": None}
        self.app_text = {"locale": "en-US", "subtitle": "Old", "privacyPolicyUrl": "https://old.example/p", "name": "App"}
        self.sets = {}      # set ID -> (display type, [shots])
        self.uploads = {}   # shot ID -> bytes
        self.writes, self.failures, self.next_id = [], [], 100
        store = self

        class Handler(BaseHTTPRequestHandler):
            def handle_any(self):
                body = self.rfile.read(int(self.headers.get("Content-Length") or 0))
                status, answer = store.answer(self.command, self.path.split("?")[0], body, self.headers)
                data = json.dumps(answer).encode() if answer is not None else b""
                self.send_response(status)
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)

            do_GET = do_POST = do_PATCH = do_DELETE = do_PUT = handle_any

            def log_message(self, *args):
                pass

        with mock.patch("socket.getfqdn", return_value="localhost"):  # Can take seconds to look up.
            self.server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.url = f"http://127.0.0.1:{self.server.server_port}"
        threading.Thread(target=self.server.serve_forever, args=(0.01,), daemon=True).start()

    def close(self):
        self.server.shutdown()
        self.server.server_close()

    def shots(self, display_type):
        return next((shots for kind, shots in self.sets.values() if kind == display_type), [])

    def answer(self, method, path, raw, headers):
        if self.failures and self.failures[0][:2] == (method, path):
            return self.failures.pop(0)[2], {"errors": [{"detail": "Try later"}]}
        if method == "PUT":  # The upload address Apple hands out must not receive our token.
            assert "Authorization" not in headers
            self.uploads[path.split("/")[2]] = self.uploads.get(path.split("/")[2], b"") + raw
            return 200, None
        assert headers["Authorization"].startswith("Bearer ")
        body = json.loads(raw) if raw else None
        if method != "GET":
            self.writes.append(f"{method} {path}")
        parts = path.split("/")[2:]
        if method == "GET":
            old = {"versionString": "1.4", "appVersionState": "READY_FOR_DISTRIBUTION", "createdDate": "2026-10-01"}
            versions = [{"id": "v4", "attributes": old}] + ([{"id": "v5", "attributes": self.version}] if self.version else [])
            editable = self.version and self.version["appVersionState"] == "PREPARE_FOR_SUBMISSION"
            infos = [{"id": "live", "attributes": {"state": "READY_FOR_DISTRIBUTION"}}]
            infos += [{"id": "draft", "attributes": {"state": "PREPARE_FOR_SUBMISSION"}}] if editable else []
            data = {
                "apps": [{"id": "app", "attributes": {"bundleId": BUNDLE_ID, "primaryLocale": "en-US"}}],
                "appStoreVersions": versions, "appInfos": infos,
                "appStoreVersionLocalizations": [{"id": "vt", "attributes": self.version_text}],
                "appInfoLocalizations": [{"id": "at", "attributes": self.app_text}],
                "appScreenshotSets": [{"id": i, "attributes": {"screenshotDisplayType": kind}} for i, (kind, _) in self.sets.items()],
                "appScreenshots": self.sets[parts[1]][1] if parts[-1] == "appScreenshots" else None,
            }[parts[-1]]
            return 200, {"data": data}
        if method == "DELETE":
            for _, shots in self.sets.values():
                shots[:] = [s for s in shots if s["id"] != parts[1]]
            return 204, None
        if method == "POST":
            self.next_id += 1
            new_id, attributes = str(self.next_id), body["data"]["attributes"]
            if parts == ["appScreenshotSets"]:
                self.sets[new_id] = (attributes["screenshotDisplayType"], [])
                return 201, {"data": {"id": new_id, "attributes": attributes}}
            size, half = attributes["fileSize"], attributes["fileSize"] // 2
            operations = [{"method": "PUT", "url": f"{self.url}/upload/{new_id}/{n}", "offset": start, "length": length,
                           "requestHeaders": [{"name": "Content-Type", "value": "image/png"}]}
                          for n, (start, length) in enumerate([(0, half), (half, size - half)])]
            set_id = body["data"]["relationships"]["appScreenshotSet"]["data"]["id"]
            self.sets[set_id][1].append(shot(new_id, attributes["fileName"], None, "AWAITING_UPLOAD"))
            return 201, {"data": {"id": new_id, "attributes": {"uploadOperations": operations}}}
        if parts[-1] == "appScreenshots" and parts[0] == "appScreenshotSets":
            order = [item["id"] for item in body["data"]]
            self.sets[parts[1]][1].sort(key=lambda s: order.index(s["id"]))
            return 204, None
        attributes = body["data"]["attributes"]
        if parts[0] == "appScreenshots":
            found = next(s for _, shots in self.sets.values() for s in shots if s["id"] == parts[1])
            assert attributes["sourceFileChecksum"] == hashlib.md5(self.uploads[parts[1]]).hexdigest()
            found["attributes"].update(sourceFileChecksum=attributes["sourceFileChecksum"],
                                       assetDeliveryState={"state": "COMPLETE"})
        else:
            (self.version_text if parts[0] == "appStoreVersionLocalizations" else self.app_text).update(attributes)
        return 200, {"data": {}}


class ListingTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.keys = tempfile.TemporaryDirectory()
        cls.key = f"{cls.keys.name}/key.p8"
        subprocess.run(["openssl", "ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", cls.key], check=True)

    @classmethod
    def tearDownClass(cls):
        cls.keys.cleanup()

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.write("project.yml", 'settings:\n  MARKETING_VERSION: "1.5"\n')
        self.write("AppStore/description.txt", "New description\n\nSecond paragraph\n")
        self.write("AppStore/keywords.txt", "a,b\n")
        self.write("AppStore/promotional_text.txt", "Promo\n")
        self.write("AppStore/support_url.txt", "https://new.example/s\n")
        self.write("AppStore/privacy_url.txt", "https://new.example/p\n")
        self.write("AppStore/subtitle.txt", "New subtitle\n")
        self.write("AppStore/release_notes.txt", "New in 1.4: old.\n\n- Old\n\nNew in 1.5: sync.\n\n- iCloud\n")
        for n in (1, 2, 3):
            self.write(f"AppStore/v1.5/iphone-0{n}-x.png", png(1320, 2868, bytes([n])))
        self.write("AppStore/v1.5/ipad-01-x.png", png(2064, 2752))
        self.store = FakeStore()
        self.addCleanup(self.store.close)
        sleep = mock.patch.object(listing.time, "sleep")
        sleep.start()
        self.addCleanup(sleep.stop)

    def write(self, name, content):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content if isinstance(content, bytes) else content.encode())

    def checksum(self, name):
        return hashlib.md5((self.root / "AppStore/v1.5" / name).read_bytes()).hexdigest()

    def run_mode(self, mode):
        asc = listing.AppStoreConnect("KEY", "ISSUER", self.key, self.store.url)
        return "\n".join(listing.run(mode, self.root, asc, BUNDLE_ID, interval=0))

    # Files

    def test_release_notes_picks_only_that_version(self):
        text = "New in 1.4: a.\n\n- x\n\nNew in 1.40: b.\n\n- y\n"
        self.assertEqual(listing.release_notes(text, "1.4"), "New in 1.4: a.\n\n- x")
        self.assertEqual(listing.release_notes(text, "1.40"), "New in 1.40: b.\n\n- y")
        self.assertIsNone(listing.release_notes(text, "1.5"))

    def test_reports_every_problem_in_the_files(self):
        self.write("AppStore/keywords.txt", "k" * 101)
        self.write("AppStore/subtitle.txt", "")
        self.write("AppStore/support_url.txt", "http://plain.example")
        self.write("AppStore/release_notes.txt", "New in 1.4: old.\n")
        self.write("AppStore/v1.5/iphone-01-x.png", png(100, 100))
        self.write("AppStore/v1.5/watch-01-x.png", png(1320, 2868))
        self.write("AppStore/v1.5/ipad-01-x.png", b"not a png")
        with self.assertRaises(listing.ListingError) as caught:
            self.run_mode("check")
        message = str(caught.exception)
        for part in ("keywords.txt is 101", "subtitle.txt is missing or empty", "support_url.txt is not", '"New in 1.5:"',
                     "iphone-01-x.png is 100x100", "watch-01-x.png: expected", "ipad-01-x.png is not a PNG"):
            self.assertIn(part, message)

    # App Store Connect

    def test_preview_changes_nothing(self):
        report = self.run_mode("preview")
        self.assertEqual(self.store.writes, [])
        for part in ("-Old", "+New description", "+New in 1.5: sync.", "+New subtitle", "0 now, 3 wanted, 3 to upload"):
            self.assertIn(part, report)

    def test_apply_updates_everything_then_has_nothing_left_to_do(self):
        report = self.run_mode("apply")
        self.assertIn("not been submitted", report)
        self.assertEqual(self.store.version_text["description"], "New description\n\nSecond paragraph")
        self.assertEqual(self.store.version_text["whatsNew"], "New in 1.5: sync.\n\n- iCloud")
        self.assertEqual(self.store.app_text["privacyPolicyUrl"], "https://new.example/p")
        self.assertEqual(self.store.app_text["name"], "App")
        self.assertEqual([s["attributes"]["fileName"] for s in self.store.shots("APP_IPHONE_67")],
                         ["iphone-01-x.png", "iphone-02-x.png", "iphone-03-x.png"])
        self.assertEqual(len(self.store.shots("APP_IPAD_PRO_3GEN_129")), 1)

        self.store.writes.clear()
        self.assertIn("already matches", self.run_mode("apply"))
        self.assertEqual(self.store.writes, [])

    def test_apply_keeps_matching_screenshots_and_replaces_the_rest(self):
        self.store.sets["s"] = ("APP_IPHONE_67", [
            shot("third", "iphone-03-x.png", self.checksum("iphone-03-x.png")),
            shot("old", "old.png", "0" * 32),
            shot("broken", "iphone-01-x.png", self.checksum("iphone-01-x.png"), "FAILED"),
        ])
        self.run_mode("apply")
        ids = [s["id"] for s in self.store.shots("APP_IPHONE_67")]
        self.assertEqual([s["attributes"]["fileName"] for s in self.store.shots("APP_IPHONE_67")],
                         ["iphone-01-x.png", "iphone-02-x.png", "iphone-03-x.png"])
        self.assertEqual(ids[2], "third")
        self.assertNotIn("old", ids)
        self.assertNotIn("broken", ids)

    def test_devices_without_files_keep_their_screenshots(self):
        (self.root / "AppStore/v1.5/ipad-01-x.png").unlink()
        self.store.sets = {"pad": ("APP_IPAD_PRO_3GEN_129", [shot("p", "pad.png", "1" * 32)]),
                           "old": ("APP_IPHONE_65", [shot("q", "phone.png", "2" * 32)])}
        report = self.run_mode("apply")
        self.assertIn("No ipad screenshots", report)
        self.assertIn("APP_IPHONE_65 also has 1", report)
        self.assertEqual([s["id"] for s in self.store.shots("APP_IPAD_PRO_3GEN_129")], ["p"])
        self.assertEqual([s["id"] for s in self.store.shots("APP_IPHONE_65")], ["q"])

    def test_apply_refuses_a_version_that_is_missing_or_locked(self):
        self.store.version = None
        with self.assertRaisesRegex(listing.ListingError, "doesn't exist .*Nothing was changed"):
            self.run_mode("apply")
        self.assertIn("Compared with 1.4", self.run_mode("preview"))

        self.store.version = {"versionString": "1.5", "appVersionState": "WAITING_FOR_REVIEW", "createdDate": "2026-12-01"}
        with self.assertRaisesRegex(listing.ListingError, "WAITING_FOR_REVIEW"):
            self.run_mode("apply")
        self.assertEqual(self.store.writes, [])

    def test_retries_reads_but_not_writes(self):
        self.store.failures = [("GET", "/v1/apps", 503), ("GET", "/v1/apps", 429)]
        self.run_mode("preview")
        self.assertEqual(self.store.failures, [])

        self.store.failures = [("PATCH", "/v1/appStoreVersionLocalizations/vt", 500)]
        with self.assertRaisesRegex(listing.ListingError, "Try later"):
            self.run_mode("apply")
        self.assertEqual(self.store.version_text["description"], "Old")


if __name__ == "__main__":
    unittest.main()
