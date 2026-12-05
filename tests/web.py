#!/usr/bin/env python3
"""Boot the exported sample under the deployment headers and capture rendered views."""
import argparse
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import io
import json
from pathlib import Path
from threading import Thread
from urllib.parse import urlsplit

from PIL import Image, ImageChops
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[1]
RULES = json.loads((ROOT / "vercel.json").read_text(encoding="utf-8"))["headers"]


class SampleHandler(SimpleHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def end_headers(self):
        for rule in RULES:
            if rule["source"] == "/(.*)" or self.path == rule["source"]:
                for header in rule["headers"]:
                    if header["key"] != "Content-Type":  # Python serves .wasm as application/wasm.
                        self.send_header(header["key"], header["value"])
        super().end_headers()


def capture(page):
    # The export fills the viewport. A page screenshot avoids waiting for a WebGL
    # canvas element to settle while the software renderer is resizing it.
    return Image.open(io.BytesIO(page.screenshot(timeout=90000))).convert("RGB")


def changed_frame(page, before, box, minimum):
    reference = before.crop(box)
    for _ in range(3):
        current = capture(page)
        delta = ImageChops.difference(reference, current.crop(box)).convert("L")
        if sum(delta.histogram()[42:]) >= minimum:
            return current
    raise AssertionError("The rendered view did not respond to the sample input")


def sample_request(url, has_auth, origin):
    # Chrome also reports engine-created blob resources. They stay in memory at the sample's origin.
    parsed = urlsplit(url.removeprefix("blob:"))
    expected = urlsplit(origin)
    return (
        not has_auth
        and (parsed.scheme, parsed.netloc) == (expected.scheme, expected.netloc)
        and parsed.path not in ("/local", "/world/v1")
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--site", type=Path, default=ROOT / "build" / "web")
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--chromium")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    handler = partial(SampleHandler, directory=args.site)
    with ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
        Thread(target=server.serve_forever, daemon=True).start()
        try:
            origin = f"http://127.0.0.1:{server.server_port}"
            with sync_playwright() as pw:
                browser = pw.chromium.launch(executable_path=args.chromium,
                                             args=["--no-sandbox", "--use-gl=angle", "--use-angle=swiftshader",
                                                   "--enable-unsafe-swiftshader"])
                page = browser.new_page(viewport={"width": 1440, "height": 900}, device_scale_factor=1)
                requests, errors = [], []
                page.on("request", lambda request: requests.append((request.url, "authorization" in request.headers)))
                page.on("pageerror", lambda error: errors.append(str(error)))
                page.on("console", lambda msg: errors.append(msg.text) if msg.type == "error" else None)
                page.goto(origin + "/", wait_until="load")
                page.wait_for_function("() => !document.getElementById('status') || "
                                       "getComputedStyle(document.getElementById('status-notice')).display !== 'none'",
                                       timeout=35000)
                assert page.locator("#status").count() == 0, page.locator("#status-notice").inner_text()
                assert not page.evaluate("crossOriginIsolated")
                drawing = capture(page)
                assert drawing.size == (1440, 900) and drawing.getcolors(maxcolors=512) is None
                drawing.save(args.output / "thistlebrook-browser.png")
                page.evaluate("document.getElementById('canvas').focus()")
                page.keyboard.press("v")
                # The spectator control switches its caption when the avatar enters.
                after = changed_frame(page, drawing, (1036, 828, 1131, 866), 35)
                after.save(args.output / "avatar-browser.png")
                page.keyboard.press("v")
                page.mouse.click(147, 528)  # Fern's Cottage in the fixed-size capture viewport.
                page.mouse.click(1130, 731)  # Visit interior in the selected house's inspector.
                area = (420, 220, 1000, 710)
                interior = changed_frame(page, drawing, area, int(580 * 490 * 0.30))
                interior.save(args.output / "cottage-browser.png")
                assert not errors, errors
                assert all(sample_request(url, has_auth, origin) for url, has_auth in requests), requests
                assert any(url == origin + "/index.wasm" for url, _ in requests)
                browser.close()
        finally:
            server.shutdown()
    print("WebGL sample rendered, keyboard input worked and only unauthenticated static requests were sent.")


if __name__ == "__main__":
    main()
