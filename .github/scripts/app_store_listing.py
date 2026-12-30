#!/usr/bin/env python3
"""Updates the App Store listing from the files in AppStore/. It never submits for review.

    app_store_listing.py check     validate the files, without contacting App Store Connect
    app_store_listing.py preview   also show what would change; changes nothing
    app_store_listing.py apply     make the changes

The version comes from MARKETING_VERSION in project.yml and must already exist in App Store Connect
in an editable state for `apply`. Screenshots come from AppStore/v<version>/; a device with no files
there keeps the screenshots it has.

Environment: BUNDLE_ID, ASC_KEY_ID, ASC_ISSUER_ID, and ASC_KEY_PATH (the .p8 file).
Needs only Python 3.9+ and openssl.
"""
import base64
import difflib
import hashlib
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

API = "https://api.appstoreconnect.apple.com"
EDITABLE_STATES = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}

# API field -> (file in AppStore/, longest length App Store Connect accepts)
VERSION_FIELDS = {
    "description": ("description.txt", 4000),
    "keywords": ("keywords.txt", 100),
    "promotionalText": ("promotional_text.txt", 170),
    "supportUrl": ("support_url.txt", 255),
}
APP_FIELDS = {
    "subtitle": ("subtitle.txt", 30),
    "privacyPolicyUrl": ("privacy_url.txt", 255),
}
RELEASE_NOTES_LIMIT = 4000

# File name prefix -> (API display type, accepted portrait sizes). The API has no separate type for
# 6.9" iPhones: they go in the 6.7" set.
SCREENSHOTS = {
    "iphone": ("APP_IPHONE_67", {(1320, 2868), (1290, 2796), (1260, 2736)}),
    "ipad": ("APP_IPAD_PRO_3GEN_129", {(2064, 2752), (2048, 2732)}),
}
MAX_SCREENSHOTS = 10


class ListingError(Exception):
    pass


# MARK: - Files

def read_version(root):
    match = re.search(r'^\s*MARKETING_VERSION:\s*"?([^"\s]+)', (root / "project.yml").read_text(), re.M)
    if not match:
        raise ListingError("No MARKETING_VERSION in project.yml")
    return match.group(1)


def release_notes(text, version):
    """The section starting "New in <version>:", up to the next version's section."""
    sections = re.split(r"^(?=New in \d[\d.]*:)", text, flags=re.M)
    for section in sections:
        if section.startswith(f"New in {version}:"):
            return section.strip()
    return None


def png_info(data):
    """(width, height, has_alpha) of a PNG."""
    if data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        return None
    return int.from_bytes(data[16:20], "big"), int.from_bytes(data[20:24], "big"), data[25] in (4, 6)


def load_files(root):
    """Everything to publish. Raises ListingError with every problem found."""
    folder, version, problems = root / "AppStore", read_version(root), []

    def read(fields):
        values = {}
        for field, (name, limit) in fields.items():
            path = folder / name
            text = path.read_text(encoding="utf-8").strip() if path.exists() else ""
            if not text:
                problems.append(f"AppStore/{name} is missing or empty")
            elif len(text) > limit:
                problems.append(f"AppStore/{name} is {len(text)} characters; the limit is {limit}")
            elif field.endswith("Url") and not re.fullmatch(r"https://\S+", text):
                problems.append(f"AppStore/{name} is not a single https:// address")
            values[field] = text
        return values

    version_text, app_text = read(VERSION_FIELDS), read(APP_FIELDS)

    notes_path = folder / "release_notes.txt"
    notes = release_notes(notes_path.read_text(encoding="utf-8"), version) if notes_path.exists() else None
    if not notes:
        problems.append(f'AppStore/release_notes.txt has no "New in {version}:" section')
    elif len(notes) > RELEASE_NOTES_LIMIT:
        problems.append(f"The {version} release notes are {len(notes)} characters; the limit is {RELEASE_NOTES_LIMIT}")
    version_text["whatsNew"] = notes or ""

    screenshots = {}
    for path in sorted((folder / f"v{version}").glob("*")):
        if path.name.startswith("."):
            continue
        kind = path.name.split("-")[0]
        name = path.relative_to(root)
        if kind not in SCREENSHOTS or path.suffix != ".png":
            problems.append(f"{name}: expected iphone-<NN>-<screen>.png or ipad-<NN>-<screen>.png")
            continue
        display_type, sizes = SCREENSHOTS[kind]
        data = path.read_bytes()
        info = png_info(data)
        if info is None:
            problems.append(f"{name} is not a PNG image")
        elif info[:2] not in sizes:
            problems.append(f"{name} is {info[0]}x{info[1]}, which App Store Connect doesn't accept for {kind}")
        screenshots.setdefault(display_type, []).append((path.name, data, hashlib.md5(data).hexdigest()))
    for display_type, files in screenshots.items():
        if len(files) > MAX_SCREENSHOTS:
            problems.append(f"{len(files)} screenshots for {display_type}; the limit is {MAX_SCREENSHOTS}")

    if problems:
        raise ListingError("\n".join(problems))
    return {"version": version, "version_text": version_text, "app_text": app_text, "screenshots": screenshots}


# MARK: - App Store Connect

def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def der_to_raw(der):
    """openssl writes an ECDSA signature as DER; a JWT needs the two 32-byte numbers side by side."""
    numbers, position = [], 2
    for _ in range(2):
        length = der[position + 1]
        numbers.append(int.from_bytes(der[position + 2:position + 2 + length], "big").to_bytes(32, "big"))
        position += 2 + length
    return b"".join(numbers)


class AppStoreConnect:
    def __init__(self, key_id, issuer_id, key_path, api=API):
        self.key_id, self.issuer_id, self.key_path, self.api = key_id, issuer_id, key_path, api
        self.token, self.token_expiry = None, 0

    def authorization(self):
        if time.time() > self.token_expiry - 60:
            self.token_expiry = int(time.time()) + 900
            header = {"alg": "ES256", "kid": self.key_id, "typ": "JWT"}
            claims = {"iss": self.issuer_id, "iat": int(time.time()), "exp": self.token_expiry, "aud": "appstoreconnect-v1"}
            unsigned = ".".join(b64url(json.dumps(part).encode()) for part in (header, claims))
            signed = subprocess.run(["openssl", "dgst", "-sha256", "-sign", self.key_path],
                                    input=unsigned.encode(), capture_output=True)
            if signed.returncode:
                raise ListingError("Couldn't sign in to App Store Connect: the API key isn't a valid .p8 file")
            self.token = f"{unsigned}.{b64url(der_to_raw(signed.stdout))}"
        return f"Bearer {self.token}"

    def request(self, method, path, body=None):
        url = path if path.startswith("http") else self.api + path
        # Only reads are retried: repeating a write that did go through could duplicate it.
        for attempt in range(4 if method == "GET" else 1):
            request = urllib.request.Request(
                url, method=method, data=json.dumps(body).encode() if body is not None else None,
                headers={"Authorization": self.authorization(), "Content-Type": "application/json"})
            try:
                with urllib.request.urlopen(request, timeout=60) as response:
                    data = response.read()
                    return json.loads(data) if data else {}
            except urllib.error.HTTPError as error:
                if method == "GET" and attempt < 3 and (error.code == 429 or error.code >= 500):
                    time.sleep(2 ** attempt)
                    continue
                raise ListingError(f"{method} {path} failed ({error.code}): {self.describe(error.read())}")
            except urllib.error.URLError as error:
                if method == "GET" and attempt < 3:
                    time.sleep(2 ** attempt)
                    continue
                raise ListingError(f"{method} {path} failed: {error.reason}")

    @staticmethod
    def describe(data):
        try:
            return "; ".join(e.get("detail") or e.get("title", "") for e in json.loads(data)["errors"])
        except (ValueError, KeyError):
            return data[:200].decode(errors="replace")

    def get_all(self, path):
        items = []
        while path:
            page = self.request("GET", path)
            items += page["data"]
            path = page.get("links", {}).get("next")
        return items

    def update(self, kind, item_id, attributes):
        self.request("PATCH", f"/v1/{kind}/{item_id}",
                     {"data": {"type": kind, "id": item_id, "attributes": attributes}})

    def create(self, kind, attributes, relationship, parent_kind, parent_id):
        return self.request("POST", f"/v1/{kind}", {"data": {
            "type": kind, "attributes": attributes,
            "relationships": {relationship: {"data": {"type": parent_kind, "id": parent_id}}}}})["data"]


def state_of(item):
    attributes = item["attributes"]
    return attributes.get("appVersionState") or attributes.get("state") or attributes.get("appStoreState")


def pick(items, locale, what):
    for item in items:
        if item["attributes"]["locale"] == locale:
            return item
    raise ListingError(f"App Store Connect has no {locale} {what}")


class Listing:
    """The listing as it is now, for the version being published (or the latest, if it doesn't exist)."""

    def __init__(self, asc, bundle_id, version):
        self.asc = asc
        apps = [a for a in asc.get_all(f"/v1/apps?filter[bundleId]={bundle_id}")
                if a["attributes"]["bundleId"] == bundle_id]
        if not apps:
            raise ListingError(f"This API key can't see an app with the bundle ID {bundle_id}")
        app_id, locale = apps[0]["id"], apps[0]["attributes"]["primaryLocale"]

        versions = asc.get_all(f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=50")
        if not versions:
            raise ListingError("The app has no versions in App Store Connect")
        found = next((v for v in versions if v["attributes"]["versionString"] == version), None)
        latest = max(versions, key=lambda v: v["attributes"]["createdDate"])
        self.exists = found is not None
        self.version = found or latest
        self.name, self.state = self.version["attributes"]["versionString"], state_of(self.version)
        self.is_initial_version = len(versions) == 1 and self.state in EDITABLE_STATES
        self.version_text = pick(asc.get_all(f"/v1/appStoreVersions/{self.version['id']}/appStoreVersionLocalizations"),
                                 locale, "listing")

        infos = asc.get_all(f"/v1/apps/{app_id}/appInfos")
        info = next((i for i in infos if state_of(i) in EDITABLE_STATES), None)
        self.info_editable = info is not None
        self.app_text = pick(asc.get_all(f"/v1/appInfos/{(info or infos[0])['id']}/appInfoLocalizations"),
                             locale, "app information")

        self.sets = {}
        for item in asc.get_all(f"/v1/appStoreVersionLocalizations/{self.version_text['id']}/appScreenshotSets"):
            self.sets[item["attributes"]["screenshotDisplayType"]] = (
                item["id"], asc.get_all(f"/v1/appScreenshotSets/{item['id']}/appScreenshots"))

    @property
    def blocker(self):
        """Why the listing can't be changed right now, or None."""
        if not self.exists:
            return "it doesn't exist in App Store Connect yet"
        if self.state not in EDITABLE_STATES:
            return f"it can't be edited while its state is {self.state}"
        if not self.info_editable:
            return "the app information can't be edited right now"
        return None


# MARK: - Comparing

def changed(current, wanted):
    def clean(text):
        return (text or "").replace("\r\n", "\n").strip()
    return {field: text for field, text in wanted.items() if clean(current["attributes"].get(field)) != text}


def checksums(shots):
    return [s["attributes"].get("sourceFileChecksum") for s in shots]


def screenshot_changes(listing, wanted):
    return {display_type: files for display_type, files in wanted.items()
            if checksums(listing.sets.get(display_type, (None, []))[1]) != [f[2] for f in files]}


def describe_changes(listing, files, text_changes, shot_changes):
    lines = []
    for current, changes in text_changes:
        for field, text in changes.items():
            old = (current["attributes"].get(field) or "").strip()
            lines += [f"### {field}", "```diff"]
            lines += [l for l in difflib.unified_diff(old.splitlines(), text.splitlines(), lineterm="", n=1)
                      if not l.startswith(("---", "+++", "@@"))]
            lines += ["```", ""]
    for display_type, wanted in shot_changes.items():
        now = listing.sets.get(display_type, (None, []))[1]
        have = set(checksums(now))
        lines += [f"### Screenshots: {display_type}",
                  f"{len(now)} now, {len(wanted)} wanted, {sum(f[2] not in have for f in wanted)} to upload", ""]
        lines += [f"{n}. {f[0]}" for n, f in enumerate(wanted, 1)] + [""]
    for prefix, (display_type, _) in SCREENSHOTS.items():
        if display_type not in files["screenshots"]:
            lines += [f"No {prefix} screenshots in AppStore/v{files['version']}/, so the current ones stay.", ""]
    managed = {display_type for display_type, _ in SCREENSHOTS.values()}
    for display_type, (_, shots) in listing.sets.items():
        if display_type not in managed and shots:
            lines += [f"{display_type} also has {len(shots)} screenshot(s). This script doesn't manage that size: "
                      "remove them in App Store Connect if they're out of date.", ""]
    return lines


# MARK: - Changing

def upload_screenshot(asc, set_id, name, data, checksum):
    shot = asc.create("appScreenshots", {"fileName": name, "fileSize": len(data)},
                      "appScreenshotSet", "appScreenshotSets", set_id)
    for part in shot["attributes"]["uploadOperations"]:
        chunk = data[part["offset"]:part["offset"] + part["length"]]
        headers = {h["name"]: h["value"] for h in part["requestHeaders"]}
        request = urllib.request.Request(part["url"], method=part["method"], data=chunk, headers=headers)
        try:
            urllib.request.urlopen(request, timeout=120).close()
        except urllib.error.URLError as error:
            raise ListingError(f"Uploading {name} failed: {error}")
    asc.update("appScreenshots", shot["id"], {"uploaded": True, "sourceFileChecksum": checksum})
    return shot["id"]


def wait_until_processed(asc, set_id, timeout=300, interval=5):
    deadline = time.time() + timeout
    while True:
        shots = asc.get_all(f"/v1/appScreenshotSets/{set_id}/appScreenshots")
        states = {s["attributes"]["fileName"]: (s["attributes"].get("assetDeliveryState") or {}) for s in shots}
        for name, state in states.items():
            if state.get("state") == "FAILED":
                reasons = "; ".join(e.get("description") or e.get("code", "") for e in state.get("errors") or [])
                raise ListingError(f"App Store Connect rejected {name}: {reasons}")
        if all(state.get("state") == "COMPLETE" for state in states.values()):
            return
        if time.time() > deadline:
            raise ListingError("App Store Connect is still processing the screenshots. Check them there, or run this again.")
        time.sleep(interval)


def apply_screenshots(asc, listing, display_type, files, interval=5):
    """Keeps the screenshots that already match, so a run that failed part-way can be repeated."""
    set_id, current = listing.sets.get(display_type, (None, []))
    if set_id is None:
        set_id = asc.create("appScreenshotSets", {"screenshotDisplayType": display_type}, "appStoreVersionLocalization",
                            "appStoreVersionLocalizations", listing.version_text["id"])["id"]
    wanted, kept = {f[2] for f in files}, {}
    for shot in current:
        checksum = shot["attributes"].get("sourceFileChecksum")
        state = (shot["attributes"].get("assetDeliveryState") or {}).get("state")
        if checksum in wanted and checksum not in kept and state == "COMPLETE":
            kept[checksum] = shot["id"]
        else:
            asc.request("DELETE", f"/v1/appScreenshots/{shot['id']}")
    order = [kept.get(checksum) or upload_screenshot(asc, set_id, name, data, checksum)
             for name, data, checksum in files]
    wait_until_processed(asc, set_id, interval=interval)
    asc.request("PATCH", f"/v1/appScreenshotSets/{set_id}/relationships/appScreenshots",
                {"data": [{"type": "appScreenshots", "id": shot_id} for shot_id in order]})


# MARK: - Running

def run(mode, root, asc=None, bundle_id=None, interval=5):
    """Returns the report as Markdown lines."""
    files = load_files(root)
    version = files["version"]
    count = sum(len(f) for f in files["screenshots"].values())
    report = [f"## App Store listing for {version}", "", f"The files are valid, with {count} screenshots.", ""]
    if mode == "check":
        return report

    listing = Listing(asc, bundle_id, version)
    wanted_version_text = {
        k: v for k, v in files["version_text"].items()
        if not (listing.is_initial_version and k == "whatsNew")
    }
    text_changes = [(listing.version_text, changed(listing.version_text, wanted_version_text)),
                    (listing.app_text, changed(listing.app_text, files["app_text"]))]
    shot_changes = screenshot_changes(listing, files["screenshots"])
    has_changes = any(c for _, c in text_changes) or bool(shot_changes)

    if listing.blocker:
        if mode == "apply":
            raise ListingError(f"Version {version} can't be updated: {listing.blocker}. Nothing was changed.")
        report += [f"**Version {version} can't be updated yet: {listing.blocker}.** "
                   f"Compared with {listing.name} ({listing.state}).", ""]
    if not has_changes:
        return report + ["App Store Connect already matches."]

    details = describe_changes(listing, files, text_changes, shot_changes)
    if mode == "preview":
        return report + ["Preview only: nothing was changed. These are the differences.", ""] + details

    for kind, (current, changes) in zip(("appStoreVersionLocalizations", "appInfoLocalizations"), text_changes):
        if changes:
            asc.update(kind, current["id"], changes)
    for display_type, wanted in shot_changes.items():
        apply_screenshots(asc, listing, display_type, wanted, interval)

    after = Listing(asc, bundle_id, version)
    left = [*changed(after.version_text, wanted_version_text), *changed(after.app_text, files["app_text"]),
            *screenshot_changes(after, files["screenshots"])]
    if left:
        raise ListingError(f"App Store Connect still differs after the update: {', '.join(left)}")
    return report + ["Updated and checked. It has not been submitted for review.", ""] + details


def main():
    if len(sys.argv) != 2 or sys.argv[1] not in ("check", "preview", "apply"):
        sys.exit(__doc__)
    mode, root = sys.argv[1], Path(__file__).resolve().parents[2]
    try:
        asc = None
        if mode != "check":
            missing = [n for n in ("BUNDLE_ID", "ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_PATH") if not os.environ.get(n)]
            if missing:
                raise ListingError(f"Not set: {', '.join(missing)}")
            asc = AppStoreConnect(os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"], os.environ["ASC_KEY_PATH"])
        report = "\n".join(run(mode, root, asc, os.environ.get("BUNDLE_ID")))
    except ListingError as error:
        for line in str(error).splitlines():
            print(f"::error::{line}" if os.environ.get("GITHUB_ACTIONS") else f"error: {line}")
        sys.exit(1)
    print(report)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
            summary.write(report + "\n")


if __name__ == "__main__":
    main()
