# Third-party components

Every dependency is pinned to an exact version and must be maintained and licensed MIT, BSD or
Apache 2.0 (docs/intend.md §7.5).

## Shipped in the app bundle

None yet.

## Build-time only

| Package | Version | License | Purpose |
|---|---|---|---|
| esbuild | 0.28.2 | MIT | Bundles the web assets |
| typescript | 7.0.2 | Apache-2.0 | Type checking |

## Rejected

| Package | Reason |
|---|---|
| markdown-it-anchor | Unlicense, not on the allowed list; heading anchors are written in-house |
