# rbx.sera.win

A minimal archive website for browsing Roblox-related files. The site uses a single HTML file and loads its archive data from `__data/list.json`.

## Files

```text
.
├── index.html
└── __data/
    └── list.json
```

## `list.json`

The JSON file can be an array of entries:

```json
[
  {
    "name": "example.rbxm",
    "url": "/archive/example.rbxm",
    "type": "rbxm",
    "date": "2026-12-13"
  }
]
```

It can also be an object containing the entries under `files`, `items`, `models`, `entries`, or `assets`.

Each entry supports:

- `name`: displayed filename
- `url`: download link (HTTP and HTTPS URLs are supported)
- `type`: displayed file type; defaults to the filename extension
- `date`: optional date displayed beside the filename

Entries may also be plain strings, in which case the string is used as both the filename and URL.

## Run locally

Serve the directory with any static HTTP server, then open the local address in a browser. For example:

```sh
python -m http.server 8080
```

Open <http://localhost:8080>.

No build step, dependencies, or external JavaScript libraries are required.
