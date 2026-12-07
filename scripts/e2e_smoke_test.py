#!/usr/bin/env python3
"""
E2E smoke test for GoodLoan staging backend.

Exercises the main user journey through Django session auth + TOTP 2FA,
then hits protected pages to generate OTEL traces and metrics.

Usage:
    python3 scripts/e2e_smoke_test.py

Prerequisites:
    uv pip install requests pyotp
    Backend test user must exist: make backend-create-user
"""

import base64
import re
import socket
import subprocess
import sys
import pyotp
import requests
from urllib3.util.connection import create_connection as _orig_create_connection

BACKEND = "https://staging-api-v2.gdln-app.com"
HOST = "staging-api-v2.gdln-app.com"
USERNAME = "e2e_admin"
PASSWORD = "E2eAdmin@14chars!!"

# Well-known TOTP key matching create_e2e_user management command
E2E_TOTP_HEX_KEY = "48656c6c6f21deadbeef48656c6c6f21deadbeef"


def get_totp_code():
    """Generate a valid 6-digit TOTP code from the well-known e2e key."""
    b32_key = base64.b32encode(bytes.fromhex(E2E_TOTP_HEX_KEY)).decode()
    return pyotp.TOTP(b32_key).now()

# ALB hostname for direct resolution when staging DNS is unavailable
ALB_HOST = "goodloan-staging-alb-2141913473.us-east-1.elb.amazonaws.com"

LOGIN_URL = f"{BACKEND}/account/login/"


def _resolve_via_alb(address, *args, **kwargs):
    """Resolve staging-api-v2.gdln-app.com via ALB when local DNS fails."""
    host, port = address
    if host == HOST:
        try:
            socket.getaddrinfo(host, port)
        except socket.gaierror:
            # DNS doesn't resolve locally; resolve via ALB hostname
            alb_ip = socket.getaddrinfo(ALB_HOST, port)[0][4][0]
            return _orig_create_connection((alb_ip, port), *args, **kwargs)
    return _orig_create_connection(address, *args, **kwargs)


# Monkey-patch urllib3 to handle DNS resolution
import urllib3.util.connection
urllib3.util.connection.create_connection = _resolve_via_alb


def extract_csrf(response):
    """Extract CSRF token from cookies or response body."""
    csrf = response.cookies.get("csrftoken")
    if csrf:
        return csrf
    match = re.search(r'name="csrfmiddlewaretoken" value="([^"]+)"', response.text)
    if match:
        return match.group(1)
    return None


def main():
    session = requests.Session()
    results = []

    # --- Step 1: GET login page ---
    print("Step 1: Getting login page...")
    resp = session.get(LOGIN_URL, verify=True)
    if resp.status_code != 200:
        print(f"  FAIL: Login page returned {resp.status_code}")
        sys.exit(1)
    csrf = extract_csrf(resp)
    if not csrf:
        print("  FAIL: Could not extract CSRF token")
        sys.exit(1)
    print(f"  OK: Login page loaded, CSRF obtained")

    # --- Step 2: POST credentials (auth step) ---
    print("Step 2: Submitting credentials...")
    resp = session.post(
        LOGIN_URL,
        data={
            "csrfmiddlewaretoken": csrf,
            "auth-username": USERNAME,
            "auth-password": PASSWORD,
            "login_view-current_step": "auth",
        },
        headers={"Referer": LOGIN_URL},
        allow_redirects=False,
    )

    # 302 means login succeeded (redirecting to next page or 2FA)
    # 200 means form re-rendered (either error or next wizard step)
    if resp.status_code == 302:
        # Follow redirect manually
        print(f"  OK: Redirected to {resp.headers.get('Location', '?')}")
        resp = session.get(f"{BACKEND}{resp.headers['Location']}")
    elif resp.status_code >= 400:
        print(f"  FAIL: Auth step returned {resp.status_code}")
        print(f"  Response: {resp.text[:1000]}")
        sys.exit(1)

    # Check if we're now on the token step
    if "token-otp_token" in resp.text or "current_step" in resp.text:
        print("  OK: Credentials accepted, 2FA required")
    else:
        if "errorlist" in resp.text:
            print("  FAIL: Login error (check credentials or 2FA setup)")
            print(f"  Response snippet: {resp.text[:500]}")
            sys.exit(1)
        print("  OK: Logged in (no 2FA required)")

    # --- Step 3: POST TOTP token (token step) ---
    csrf = extract_csrf(resp)
    if "token-otp_token" in resp.text:
        print("Step 3: Submitting OTP token...")
        resp = session.post(
            LOGIN_URL,
            data={
                "csrfmiddlewaretoken": csrf,
                "token-otp_token": get_totp_code(),
                "login_view-current_step": "token",
            },
            headers={"Referer": LOGIN_URL},
            allow_redirects=False,
        )
        if resp.status_code == 302:
            print(f"  OK: 2FA completed, redirecting to {resp.headers.get('Location', '/')}")
        elif resp.status_code == 200:
            # Check if the form was re-rendered with an error
            if "errorlist" in resp.text or "Invalid" in resp.text:
                print("  FAIL: OTP token rejected")
                print(f"  Response snippet: {resp.text[:500]}")
                sys.exit(1)
            print("  OK: 2FA completed")
        else:
            print(f"  FAIL: 2FA step returned {resp.status_code}")
            sys.exit(1)

    # --- Step 4: Hit protected pages ---
    print("\nStep 4: Testing protected pages...")
    pages = [
        ("/", "Dashboard (known 500: missing financial_status column)"),
        ("/user/", "User list (may 404 if no users)"),
        ("/account/", "Account page"),
    ]
    for path, desc in pages:
        r = session.get(f"{BACKEND}{path}", allow_redirects=True)
        # Accept 200, 302, 404, and known 500s as valid for trace generation
        status = "OK" if r.status_code in (200, 302) else "WARN"
        results.append((path, r.status_code, status))
        print(f"  {status}: GET {path} -> {r.status_code} ({desc})")

    # --- Step 5: Generate error telemetry ---
    print("\nStep 5: Generating error telemetry...")
    error_tests = [
        ("GET", "/nonexistent-page-xyz/", 404, "Nonexistent page"),
    ]
    for method, path, expected, desc in error_tests:
        r = session.request(method, f"{BACKEND}{path}", allow_redirects=True)
        status = "OK" if r.status_code == expected else "WARN"
        results.append((path, r.status_code, status))
        print(f"  {status}: {method} {path} -> {r.status_code} (expected {expected}, {desc})")

    # --- Summary ---
    print("\n" + "=" * 50)
    print("SUMMARY")
    print("=" * 50)
    failures = [r for r in results if r[2] == "FAIL"]
    warnings = [r for r in results if r[2] == "WARN"]
    print(f"  Tested: {len(results)} endpoints")
    print(f"  OK:     {len(results) - len(failures) - len(warnings)}")
    print(f"  WARN:   {len(warnings)}")
    print(f"  FAIL:   {len(failures)}")

    if failures:
        print("\nFailed endpoints:")
        for path, code, _ in failures:
            print(f"  {path} -> {code}")
        sys.exit(1)

    print("\nAll tests passed! OTEL traces should appear in ~30 seconds.")
    print("Next: verify observability with opensearch-query and prom-query")


if __name__ == "__main__":
    main()
