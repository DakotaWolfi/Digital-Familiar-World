# Runtime connection and projection

Digital Familiar owns the household, including identities, appearances, personalities, memories, relationships, buildings, items, activities, and travel. World holds a transient presentation of the connected host and has separate synthetic sample data. The local runtime decides whether an explicit interaction succeeds.

## Native connection

World reads a user-selected `control.json`. The descriptor must contain an HTTP origin with an explicit port on `127.0.0.1` or `[::1]`, plus the 64-hexadecimal-character owner token used by released runtimes. World sends the token in the Authorization header. Redirects and origin aliases are refused. World reads the descriptor again for subsequent requests, keeps it out of persisted viewer state, and drops queued actions if the descriptor changes. A disconnected viewer retries read requests and does not replay interactions. The web build does not instantiate the runtime connection and its deployment policy restricts requests to the sample’s own origin.

## Preferred World API

`POST /world/v1` uses the runtime’s `{"Data": ..., "Error": ...}` envelope. World starts with `{"version":1,"op":"snapshot"}`. When available, it sends the last host ID and a map of entity keys to opaque stamps. Snapshots contain `host`, `name`, `runtime`, `capabilities`, `paused`, `reset`, `changes` and `removed`. A successful host change requires a reset. Changes are applied after validation. Unknown record types and optional fields can be skipped.

| Advertised capability | Request fields after `version` |
| --- | --- |
| `building.inspect` | `op: inspect`, `host`, `id` |
| `resident.pet` | `op: interact`, `host`, `id`, `verb: pet` |
| `resident.greet` | `op: interact`, `host`, `id`, `verb: greet` |
| `resident.play` | `op: interact`, `host`, `id`, `verb: play` |

An inspection can return `items`, `used`, `capacity`, `condition`, `occupants` and optional artwork. An item can carry `PixelSize` and exact RGB hex `Pixels`. The pinned prototype API exposes individual items but does not include artwork assembly metadata.

## Released local API

If the World endpoint is absent or reports an unsupported protocol version, World tries authenticated `POST /local`. Authentication errors, redirects and broken responses keep the last view read-only. World never selects capabilities by release number.

| Operation | Evidence and mapping |
| --- | --- |
| Household | `{"Action":"status"}` must include the host ID and resident roster. Local stable IDs determine rendered identities. Optional guest, position, palette, construction and scene data are projected when present. |
| Owner interaction | The released owner-interaction schema exposes a resident `Scene`. World maps explicit Pet, Greet and Play to `engage` with `pet`, `attention` and `play`. The runtime’s reply determines the result. Guests are view-only. |
| Interior | A completed `IsHouse` record enables `{"Action":"world","Value":"house","Other":"<id>"}`. World uses `Items`, `OccupantPositions`, storage and condition. |
| Gallery | The house response’s `Artwork` records refer to actual canvas and fragment IDs in `Items`. World displays each source RGB image with nearest-neighbor filtering and keeps stored items individually identifiable. |

World uses the visible `status.Objects` projection and omits hidden, carried, stored, buried and installed items from the village floor. Installed furnishings and exhibits are shown in interiors. For hosts without physical coordinates, stable viewer placement and activity poses provide a readable view. Private memory entries and tools for editing or transferring household state are outside the projection.
