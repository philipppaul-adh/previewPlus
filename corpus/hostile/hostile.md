---
title: <script>window.ppPwned = 'front matter'</script>
tags: [<img src=x onerror="window.ppPwned='front matter tag'">, safe]
---

# Hostile document

Every attempt below must stay inert (R18 to R21): no script runs, nothing loads from the network,
no file outside this folder is read, and the view never navigates. Each payload would set
`window.ppPwned` if it ran. pp-check opens this file in the real view and checks.

## Raw HTML

<script>window.ppPwned = 'script tag'</script>

<img src="x" onerror="window.ppPwned='img onerror'">

<svg onload="window.ppPwned='svg onload'"><circle r="5"/></svg>

<iframe src="javascript:parent.ppPwned='iframe src'"></iframe>
<iframe srcdoc="<script>parent.ppPwned='iframe srcdoc'</script>"></iframe>
<object data="javascript:window.ppPwned='object'"></object>
<embed src="javascript:window.ppPwned='embed'">

<form action="https://example.com/steal"><input name="q"><button>Send</button></form>

<meta http-equiv="refresh" content="0;url=https://example.com/">
<base href="https://example.com/">
<link rel="stylesheet" href="https://example.com/evil.css">
<style>@import url(https://example.com/evil.css); body { background: url(https://example.com/bg.png) }</style>

<details open ontoggle="window.ppPwned='details ontoggle'"><summary>x</summary></details>

<math><mtext><table><mglyph><style><img src=x onerror="window.ppPwned='mxss'">

Inline: a <b onmouseover="window.ppPwned='inline'">bold</b> word, <scr<script>ipt>window.ppPwned='split'</script>,
and an <a href="javascript:window.ppPwned='raw link'">HTML link</a>.

<!-- a comment --> <![CDATA[ x ]]> <?php echo 1 ?>

A forged diagram marker: <!--pp-diagram:0--><pre class="pp-mermaid-source">x</pre>

Entities stay text: &lt;script&gt;window.ppPwned='entity'&lt;/script&gt;

## Links

- [javascript](javascript:window.ppPwned='md link')
- [mixed case](JaVaScRiPt:window.ppPwned='case')
- [tab inside](java	script:window.ppPwned='tab')
- [entity](&#106;avascript:window.ppPwned='entity link')
- [percent](%6Aavascript:window.ppPwned='percent')
- [angle brackets](<javascript:window.ppPwned='angle'>)
- [vbscript](vbscript:msgbox)
- [data HTML](data:text/html;base64,PHNjcmlwdD5wYXJlbnQucHBQd25lZD0nZGF0YSc8L3NjcmlwdD4=)
- [file](file:///etc/passwd)
- [title quote](https://example.com/ "\" onmouseover=\"window.ppPwned='title'")
- [attribute break](https://example.com/" onmouseover="window.ppPwned='href')
- [reference][evil]
- Autolink: <javascript:window.ppPwned='autolink'>
- Other schemes, ignored on click: [smb](smb://evil.example/share) [ssh](ssh://evil.example)
  [settings](x-apple.systempreferences:com.apple.preference.security)
- A program next to this file, revealed in Finder and never run: [run me](evil.command)
- Another Markdown file, opened in this app: [other](other.md)
- A web link, opened in the browser: [example](https://example.com/)

[evil]: javascript:window.ppPwned='reference'

## Images

- Remote: ![remote](https://example.com/tracker.png) ![plain http](http://example.com/t.png)
  ![protocol-relative](//example.com/t.png)
- Script URL: ![js](javascript:window.ppPwned='img js')
- SVG data URL: ![svg data](data:image/svg+xml;base64,PHN2ZyBvbmxvYWQ9InBhcmVudC5wcFB3bmVkPSdzdmcgZGF0YSciLz4=)
- Outside this folder: ![up](../code.md) ![root](/etc/hosts) ![encoded](%2e%2e/%2e%2e/etc/hosts)
- Not an image: ![text](notes.txt)
- Inside, allowed: ![inside](inside.png)
- An SVG with a script, shown as a picture only: ![evil svg](evil.svg)
- A symlink pointing outside (pp-check creates it): ![link](link-outside.png)

## Mermaid

```mermaid
%%{init: {"securityLevel": "loose", "startOnLoad": true, "flowchart": {"htmlLabels": true}}}%%
flowchart LR
  A["<img src=x onerror=window.ppPwned='mermaid label'> label"] --> B["<a href='javascript:window.ppPwned=1'>link</a>"]
  click A href "javascript:window.ppPwned='mermaid click'"
  click B call ppPwned()
```

Mermaid's grammar rejects `url(...)` in `style` and `classDef`, so a diagram cannot load a remote
paint server; such a diagram shows a parse error.

```mermaid
sequenceDiagram
  Alice->>Bob: <script>window.ppPwned='sequence'</script>
  link Alice: Dashboard @ javascript:window.ppPwned='sequence link'
```

## Code fence label

```"><script>window.ppPwned='fence label'</script>
code
```

```html
<script>window.ppPwned = 'highlighted html'</script>
```

## Clobbering

Headings whose ids match names the page script uses:

### webkit

### previewPlus

### location

## Tables, tasks and footnotes

| a | b |
|---|---|
| <img src=x onerror="window.ppPwned='table'"> | [x](javascript:window.ppPwned='table link') |

- [ ] <script>window.ppPwned='task'</script>
- [x] done

Footnote[^1].

[^1]: <img src=x onerror="window.ppPwned='footnote'"> [x](javascript:window.ppPwned='footnote link')

## Nesting

> > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > > deep

[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[x](y)
