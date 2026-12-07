# previewKit

A small, fast toolkit for turning notes into pages. [![build](https://img.shields.io/badge/build-passing-green)](https://example.com/ci)

> **Note**
> This README exercises the features most GitHub READMEs use.

## Contents

- [Install](#install)
- [Usage](#usage)
- [Configuration options](#configuration-options)
- [FAQ](#faq)
- [Licence](#licence)

## Install

```sh
brew install previewkit
```

Or download a release from https://example.com/releases and unpack it. See www.example.com for docs.

## Usage

Run `previewkit build` in a folder of Markdown files. The output goes to `./site`. Files such as
config.md, notes.txt and build.sh stay plain text.

1. Write your notes.
2. Run the build.
3. Open `site/index.html`.

### Flags

| Flag | Default | Meaning |
|------|:-------:|---------|
| `--out` | `site` | Output folder |
| `--watch` | off | Rebuild on change |
| `--quiet` | off | Print errors only |

## Configuration options

Keys go in `previewkit.toml`. Unknown keys are ~~ignored~~ an error since v2.

## FAQ

**Does it need a network connection?** No.

**Can I report a bug?** Mail bugs@example.com or open an issue.

## Licence

MIT. See [LICENSE](LICENSE).
