# Diagrams

A flowchart:

```mermaid
flowchart LR
    A[Open file] --> B{Markdown?}
    B -- yes --> C[Render]
    B -- no --> D[Show as text]
    C --> E((Done))
    D --> E
```

A sequence diagram:

```mermaid
sequenceDiagram
    participant Finder
    participant App as previewPlus
    Finder->>App: open notes.md
    App->>App: render Markdown
    Note right of App: diagrams load only when needed
    App-->>Finder: window shows
```

A broken diagram keeps its source:

```mermaid
flowchart LR
    A --> 
```

Labels cannot run script:

```mermaid
flowchart LR
    X["<img src=x onerror=alert(1)>click me"] --> Y["<script>alert(2)</script>"]
    click X "javascript:alert(3)"
```

Ordinary code stays code:

```js
console.log('not a diagram');
```

More diagram types:

```mermaid
stateDiagram-v2
    [*] --> Closed
    Closed --> Open: double-click
    Open --> Closed: close window
    Open --> Open: file changes
```

```mermaid
classDiagram
    class Renderer {
      +makeView(file)
      +reload(fileURL)
    }
    Renderer <|-- MarkdownRenderer
```

```mermaid
pie title Files opened
    "Markdown" : 80
    "Text" : 20
```

```mermaid
gantt
    dateFormat YYYY-MM-DD
    title Milestones
    section Build
    Rendering :done, m1, 2026-12-01, 3d
    Default app :m2, after m1, 2d
```
