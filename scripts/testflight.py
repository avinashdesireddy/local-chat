#!/usr/bin/env python3
"""Prepare credentials and verify App Store Connect and signed builds."""
import base64
import json
import os
import plistlib
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path


def fail(message):
    print("::error::" + message)
    sys.exit(1)


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def token(key_path):
    now = int(time.time())
    header = {"alg": "ES256", "kid": os.environ["APP_STORE_CONNECT_KEY_ID"], "typ": "JWT"}
    payload = {
        "iss": os.environ["APP_STORE_CONNECT_ISSUER_ID"],
        "iat": now,
        "exp": now + 600,
        "aud": "appstoreconnect-v1",
    }
    signing_input = (
        b64url(json.dumps(header, separators=(",", ":")).encode())
        + "."
        + b64url(json.dumps(payload, separators=(",", ":")).encode())
    )
    der = subprocess.check_output(
        ["openssl", "dgst", "-sha256", "-sign", str(key_path)],
        input=signing_input.encode(),
    )
    # Convert the DER ECDSA signature to the fixed-size JWT representation.
    if len(der) < 8 or der[0] != 0x30:
        fail("Unexpected signature from the App Store Connect private key.")
    offset = 2
    parts = []
    for _ in range(2):
        if der[offset] != 0x02:
            fail("Unexpected signature from the App Store Connect private key.")
        length = der[offset + 1]
        value = int.from_bytes(der[offset + 2 : offset + 2 + length], "big")
        parts.append(value.to_bytes(32, "big"))
        offset += 2 + length
    return signing_input + "." + b64url(b"".join(parts))


def request(key_path, path, params=None, body=None):
    url = "https://api.appstoreconnect.apple.com/v1/" + path
    if params:
        url += "?" + urllib.parse.urlencode(params)
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(
        url,
        data=data,
        headers={
            "Authorization": "Bearer " + token(key_path),
            "Content-Type": "application/json",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=30) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        detail = error.read().decode("utf-8", errors="replace")
        fail("App Store Connect returned HTTP {}: {}".format(error.code, detail))


def preflight():
    required = [
        "APP_STORE_CONNECT_KEY_ID",
        "APP_STORE_CONNECT_ISSUER_ID",
        "APP_STORE_CONNECT_PRIVATE_KEY",
        "APPLE_TEAM_ID",
    ]
    missing = [name for name in required if not os.environ.get(name, "").strip()]
    configured = not missing
    if missing:
        message = "TestFlight setup is incomplete. Missing: " + ", ".join(missing)
        if len(missing) != len(required) or os.environ.get("GITHUB_EVENT_NAME") == "workflow_dispatch":
            fail(message + ". See docs/TESTFLIGHT.md.")
        print("::warning::" + message + ". Building without uploading. See docs/TESTFLIGHT.md.")
    else:
        directory = Path(os.environ["RUNNER_TEMP"]) / "testflight-credentials"
        directory.mkdir(mode=0o700, parents=True, exist_ok=True)
        key_path = directory / "AuthKey.p8"
        key = os.environ["APP_STORE_CONNECT_PRIVATE_KEY"].strip().replace("\\n", "\n") + "\n"
        fd = os.open(str(key_path), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as handle:
            handle.write(key)

        bundle = os.environ["IOS_BUNDLE_ID"]
        apps = request(key_path, "apps", {"filter[bundleId]": bundle})["data"]
        if not any(app["attributes"]["bundleId"] == bundle for app in apps):
            bundles = request(key_path, "bundleIds", {"filter[identifier]": bundle})["data"]
            existing = [b for b in bundles if b["attributes"]["identifier"] == bundle]
            if not existing:
                request(
                    key_path,
                    "bundleIds",
                    body={
                        "data": {
                            "type": "bundleIds",
                            "attributes": {
                                "identifier": bundle,
                                "name": "LocalChat " + os.environ["APPLE_TEAM_ID"],
                                "platform": "IOS",
                            },
                        }
                    },
                )
                print("Registered bundle ID " + bundle)
            fail(
                "Create the iOS app in App Store Connect (Apps > + > New App) with bundle ID "
                + bundle
                + ", then rerun this workflow. See docs/TESTFLIGHT.md."
            )
        print("Found App Store Connect app for " + bundle)

    with open(os.environ["GITHUB_ENV"], "a") as handle:
        handle.write("UPLOAD_TO_TESTFLIGHT={}\n".format("true" if configured else "false"))


def export_options(path):
    options = {
        "method": "app-store-connect",
        "destination": "export",
        "signingStyle": "automatic",
        "teamID": os.environ["APPLE_TEAM_ID"],
        "manageAppVersionAndBuildNumber": False,
        "testFlightInternalTestingOnly": True,
        "uploadSymbols": True,
    }
    with open(path, "wb") as handle:
        plistlib.dump(options, handle)


def verify(ipa):
    with tempfile.TemporaryDirectory() as directory:
        with zipfile.ZipFile(ipa) as archive:
            archive.extractall(directory)
        apps = list((Path(directory) / "Payload").glob("*.app"))
        if len(apps) != 1:
            fail("Expected one app in the exported IPA.")
        app = apps[0]
        with open(app / "Info.plist", "rb") as handle:
            info = plistlib.load(handle)
        if info.get("CFBundleIdentifier") != os.environ["IOS_BUNDLE_ID"]:
            fail("The exported app has an unexpected bundle identifier.")
        if info.get("CFBundleVersion") != os.environ["BUILD_NUMBER"]:
            fail("The exported app has an unexpected build number.")

        signed = subprocess.check_output(
            ["codesign", "-d", "--entitlements", "-", "--xml", str(app)],
            stderr=subprocess.PIPE,
        )
        entitlements = plistlib.loads(signed) if signed else {}
        profile_data = subprocess.check_output(
            ["security", "cms", "-D", "-i", str(app / "embedded.mobileprovision")],
            stderr=subprocess.PIPE,
        )
        profile = plistlib.loads(profile_data)
        memory = "com.apple.developer.kernel.increased-memory-limit"
        if not entitlements.get(memory) or not profile.get("Entitlements", {}).get(memory):
            fail(
                "The signed app is missing Increased Memory Limit. Enable Increased Memory Limit "
                "for this bundle ID at https://developer.apple.com/account/resources/identifiers/list, "
                "then rerun the workflow."
            )
        print("Verified signed app, build number, and Increased Memory Limit entitlement.")


def build_number():
    # Apple allows up to four digits in the first component and two in each subsequent one.
    # Ten-second units keep the value increasing across workflow runs and reruns.
    units = (int(time.time()) - 1767225600) // 10
    first, rest = divmod(units, 10000)
    second, third = divmod(rest, 100)
    print("{}.{}.{}".format(first, second, third))


if __name__ == "__main__":
    command = sys.argv[1] if len(sys.argv) > 1 else ""
    if command == "preflight":
        preflight()
    elif command == "export-options":
        export_options(sys.argv[2])
    elif command == "verify":
        verify(sys.argv[2])
    elif command == "build-number":
        build_number()
    else:
        sys.exit("Usage: testflight.py preflight|export-options|verify|build-number")
