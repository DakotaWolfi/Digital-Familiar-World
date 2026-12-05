#!/usr/bin/env python3
"""Exercise Godot against an unchanged runtime built from a tag or pinned commit."""
import argparse
import json
from pathlib import Path
import subprocess
import tempfile
import time
import urllib.request

PROJECT = Path(__file__).resolve().parents[1]
PROFILES = ("roster", "living", "construction", "interior", "artwork", "modern")
TILE = "".join(f"{i:02x}{255-i:02x}80" for i in range(64))
PAINT = "3921ff" * 255 + "ff8040"
PRIVATE_MEMORY = "Only Maple should know this."


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


class LocalRuntime:
    def __init__(self, path, binary):
        self.path = path
        self.descriptor = self.path / "control.json"
        self.command = [str(binary), "--dir", str(path), "serve", "--listen", "127.0.0.1:0",
                        "--admin", "127.0.0.1:0", "--name", "Maplebank", "--role", "desktop"]
        self.process = None

    def start(self):
        self.descriptor.unlink(missing_ok=True)
        self.process = subprocess.Popen(self.command, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        until(lambda: self.descriptor.exists() and self.ready(), self.process, "runtime control endpoint")

    def ready(self):
        try:
            self.api("status")
            return True
        except (OSError, ValueError):
            return False

    def stop(self):
        if self.process is None:
            return
        if self.process.poll() is None:
            self.process.terminate()
            try:
                self.process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                self.process.kill()
                self.process.wait()
        self.process.stderr.close()
        self.process = None

    def api(self, action, **data):
        ep = json.loads(self.descriptor.read_bytes())
        req = urllib.request.Request(ep["URL"] + "/local", data=json.dumps(dict(Action=action, **data)).encode(),
                                     headers={"Authorization": "Bearer " + ep["Token"], "Content-Type": "application/json"})
        with urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect).open(req, timeout=3) as reply:
            result = json.load(reply)
        if result.get("Error"):
            raise RuntimeError(result["Error"])
        return result.get("Data")


def until(predicate, process, description, timeout=20):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if predicate():
            return
        if process.poll() is not None:
            break
        time.sleep(0.06)
    raise RuntimeError(f"Did not reach {description}")


def prepare(host, profile, resident):
    if profile in ("roster", "living"):
        return []
    host.api("world", Value="settings", Text=json.dumps({
        "Limit": 48, "Discovery": 0, "Carry": 1, "Storage": 16, "Paused": True
    }))
    den = host.api("world", Value="build", Name="den", ID=resident, X=340, Y=390)["ID"]
    if profile == "construction":
        return []
    gallery = host.api("world", Value="build", Name="community gallery", ID=resident, X=720, Y=400)["ID"] if profile == "artwork" else None
    host.stop()
    state_file = host.path / "host.json"
    state = json.loads(state_file.read_bytes())
    for building in filter(None, (den, gallery)):
        state["Projects"][building].update(Finished=int(time.time()), Stage=3)
    if gallery:
        objects = state.setdefault("Objects", {})
        fragments = []
        for i in range(4):
            ident = f"{i+1:032x}"
            objects[ident] = dict(ID=ident, Kind="pixel", State="stored", House=gallery, Owner=resident,
                                  Pixels=TILE, PixelSize=8, Pinned=True)
            fragments.append(ident)
        painting = f"{5:032x}"
        objects[painting] = dict(ID=painting, Kind="painting", State="stored", House=gallery, Owner=resident,
                                 Pixels=PAINT, PixelSize=16, CraftedBy="Maple")
        state["Artworks"] = {
            "fixture-mosaic": dict(ID="fixture-mosaic", House=gallery, Name="Four tiles", Owner=resident,
                                   Fragments=fragments, Columns=2, Rows=2, Exhibition=True),
            "fixture-paint": dict(ID="fixture-paint", House=gallery, Name="Morning blue", Owner=resident,
                                  Painting=painting, Exhibition=True),
        }
    state_file.write_text(json.dumps(state), encoding="utf-8")
    host.start()
    for kind in ("cushion", "crystal"):
        item = host.api("world", Value="place", Name=kind, X=330, Y=420)["ID"]
        host.api("world", Value="house-store", Other=den, Target=item, ID=resident)
        if kind == "cushion":
            host.api("world", Value="house-install", Other=den, Target=item, ID=resident, X=550, Y=350)
    return list(filter(None, (den, gallery)))


def run(args):
    with tempfile.TemporaryDirectory(prefix="familiar-world-smoke-") as directory:
        root = Path(directory)
        host = LocalRuntime(root / "household", args.binary.resolve())
        try:
            host.start()
            resident = host.api("create", Name="Maple", Value="fox")["ID"]
            host.api("remember", ID=resident, Value="private", Text=PRIVATE_MEMORY)
            houses = prepare(host, args.profile, resident)
            old_items = {hid: host.api("world", Value="house", Other=hid)["Items"] for hid in houses}
            old_resident = host.api("get", ID=resident)
            old_host = host.api("status")["Host"]["ID"]
            markers = root / "markers"
            markers.mkdir()
            command = [args.godot, "--headless", "--path", str(PROJECT),
                       "--script", "res://tests/smoke.gd", "--", f"--endpoint={host.descriptor}",
                       f"--markers={markers}", f"--profile={args.profile}"]
            with (root / "godot.log").open("w+", encoding="utf-8") as log:
                process = subprocess.Popen(command, stdout=log, stderr=subprocess.STDOUT)
                try:
                    until(lambda: (markers / "running").exists(), process, "live viewer checks")
                    host.stop()
                    until(lambda: (markers / "offline").exists(), process, "read-only snapshot")
                    host.start()
                    until(lambda: (markers / "reconnected").exists(), process, "reconnected viewer")
                    if process.wait(timeout=8) != 0:
                        raise RuntimeError("Godot reported a failed assertion")
                finally:
                    if process.poll() is None:
                        process.terminate()
                        process.wait(timeout=5)
                    log.seek(0)
                    output = log.read()
                    print(output, end="")
                assert "ERROR:" not in output and PRIVATE_MEMORY not in output
            check = host.api("get", ID=resident)
            for key in ("ID", "Epoch", "Home", "Appearance", "Personality", "Relationships"):
                assert check.get(key) == old_resident.get(key), f"{key} changed during restart"
            old_memories = old_resident["Memories"]
            assert check["Memories"][:len(old_memories)] == old_memories
            new_pets = [m for m in check["Memories"][len(old_memories):] if m["Kind"] == "pet"]
            assert len(new_pets) == (0 if args.profile == "roster" else 1)
            assert all(m["Visibility"] == "private" for m in new_pets)
            for hid, before in old_items.items():
                assert host.api("world", Value="house", Other=hid)["Items"] == before
            status = host.api("status")
            assert status["Host"]["ID"] == old_host and status["Current"] == 1
            print(f"{args.profile}: preserved host, resident identity, private memory, inventory and artwork through reconnect.")
        except Exception:
            if host.process is not None and host.process.poll() is not None:
                print(host.process.stderr.read().decode(errors="replace"))
            raise
        finally:
            host.stop()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", required=True, type=Path)
    parser.add_argument("--profile", choices=PROFILES, required=True)
    parser.add_argument("--godot", default="godot")
    run(parser.parse_args())
