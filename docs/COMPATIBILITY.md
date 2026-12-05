# Compatibility matrix

The viewer version and runtime version are independent. The tests below use unmodified Go sources from released tags, plus a pinned implementation of the World API. Each test opens a disposable runtime, renders the household, stops the host, verifies the read-only view, and reconnects. Features in other releases depend on the same response capabilities. This table distinguishes executed fixtures from API-family expectations.

| Runtime | API used | Verified behavior on Linux x64 |
| --- | --- | --- |
| v0.1.0 | Local status | Existing identities and activity in the roster. Housing and owner-action controls unavailable. |
| v0.2.0 | Local status and engage | Living scene and real petting. Old runtime lacks construction and interiors. |
| v0.3.0 | Local status and engage | Construction progress and rendered site. No interior action for that release. |
| v0.4.3 | Local status, engage and house | Completed house, one installed furnishing, separate stored item, and owner interaction. |
| v0.4.14 | Local status, engage and house | Private home, communal gallery, installed furniture, inspected artwork and original RGB bytes for all source images. |
| [Prototype World API commit](https://github.com/DakotaWolfi/Digital-Familiar/commit/d006675e631c5578a09d11f5176de4470cb6d925) | World v1 | Negotiation preference, incremental activity, owner interaction, and installed versus stored inventory. |
| Other published releases from v0.1.0 through v0.4.14 | Advertised World v1 or the released local API | The viewer supports the detected fields. These releases were inspected as API families and have no individual run result in this matrix. |

All tested histories retained fixture identity, private memory, inventory and host identity across reconnect. The interaction fixtures recorded one deliberate private pet memory. The protocol fixture also tests denied authentication, redirects, absent and unknown capabilities, unknown fields, invalid snapshots and a changed host.

## Presentation limits

- Early runtimes may omit species, palettes, positions, houses or individual interactions. With no species field, a supported appearance name selects a model. Other appearance descriptions use the default silhouette. The viewer uses stable placement when the host never reports a position.
- Nine species share modular geometry and pose animations. The viewer interpolates reported motion. It shows the connected host and visible guests, with no globe, peer inventory browser, or travel controls.
- Interior inspection shows building possessions and available exhibits. A canvas or mosaic needs its source item records and RGB data. Private memories, relationship history, portable inventory editing, and custody management stay in Digital Familiar.
- Live connection is implemented in native apps. The Web build only shows the standalone sample.

| Build target | Verification |
| --- | --- |
| Linux x64 | Standalone export built and launched headlessly locally. Live fixtures used the Linux Godot executable. |
| Windows x64 | PE x64 export built locally. The standard hosted Windows job launches the packaged executable. Physical Windows validation is not part of this test. |
| Web | Single-threaded Compatibility export booted in Chromium with WebGL 2 and the Vercel headers. The browser test exercises sample input and checks request locality. |
| Linux ARM64 | The official template produced an ARM64 ELF export. Runtime execution on an ARM64 device is unverified. |
| Android | Godot 4.7.2 supplies an Android template. Android needs a separate touch and signing pass, and the Digital Familiar app’s private credentials live in its own sandbox. No Android APK is included. |
