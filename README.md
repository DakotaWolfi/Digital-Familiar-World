# Digital Familiar World

**A Window Into Their World** is an independent 3D viewer for Digital Familiar. Version **0.1.0** includes Thistlebrook, a playable sample village with Fern, Moss, and Tansy, or you can open a household already running on your own computer.

[Village overview](docs/thistlebrook.webp) · [Furnished cottage](docs/cottage-interior.webp) · [Tansy the fox](docs/meet-tansy.webp) · [Compatibility](docs/COMPATIBILITY.md)

## Play the sample

Open the standalone app, or import `project.godot` in Godot 4.7.2 and press **F5**. The project is at the repository root.

```sh
godot --headless --editor --path . --import --quit
godot --path .
```

| Control | Action |
| --- | --- |
| Right drag | Orbit and tilt |
| Middle drag | Pan |
| Scroll | Zoom |
| Click a familiar, building, or sidebar entry | Select it |
| `F` | Focus the selection |
| `V` | Switch between spectator and avatar |
| `WASD` or arrow keys | Walk with the avatar or pan in spectator mode |
| `Q` and `E` | Rotate the camera |
| `Esc` | Close the avatar editor or leave the interior |

Use **Visit interior** on a completed building to see its room. **Avatar studio** lets you set the viewer avatar’s name, species, colors, markings, and collar. The avatar belongs to the viewer session. **Balanced** and **Low power** reduce rendering work.

## Open your household in the native viewer

1. Start your existing [Digital Familiar runtime](https://github.com/DakotaWolfi/Digital-Familiar).
2. In World, choose **Connect runtime** and select that host’s private `control.json`. Look in `$XDG_CONFIG_HOME/DigitalFamiliar` or `~/.config/DigitalFamiliar` on Linux, `%LOCALAPPDATA%\DigitalFamiliar` on Windows, or the directory passed to the runtime with `--dir`.
3. The viewer shows the connected host and its available features. If the connection drops, the last coherent view stays visible and read-only while the viewer reconnects.

You can also launch a native package with `-- --endpoint=/absolute/path/to/control.json`. Keep that file private. The viewer connects only to a numeric loopback address. It uses the runtime’s capabilities rather than requiring matching version numbers. Housing, portraits, interactions, and artwork depend on the host’s API. Use the existing Digital Familiar application to manage travel, assignments, memories, and possessions.

The browser export runs the sample world. It can be hosted on a static HTTPS site such as Vercel. Use the native viewer for a live household.

## Build and verify

```sh
bash scripts/export-native.sh
bash scripts/export-web.sh
python3 -m http.server --bind 127.0.0.1 --directory build/web 8000
```

Open `http://127.0.0.1:8000` for the Web export. The native script packages Windows x64, Linux x64 and an experimental Linux ARM64 build in `build/distribution`. The scripts download Godot 4.7.2 and the matching templates with pinned asset checksums. If you already have that version, set `GODOT_BIN` to its executable. The [verification guide](docs/RECOVERY.md) covers the test fixtures, CI artifacts and Vercel settings.

## Credits

Thistlebrook’s models, village, furnished room, companions, icon, shaders, and animations come from the original Digital Familiar prototype by DakotaWolfi and the Digital Familiar contributors. See the [MIT license](LICENSE) and [original prototype history](https://github.com/DakotaWolfi/Digital-Familiar/tree/feature/window-into-the-world-v050). Packaged builds include Godot’s license and third-party notices. The linked images show the original synthetic sample. The verification artifacts contain captures from this version.
