# Code blocks

Fenced code in twenty languages (R9), plus the cases that must stay plain. Inline `code` is not
highlighted.

## Swift

```swift
import Foundation

/// A read-only document.
@MainActor
final class Viewer: NSObject {
    private let url: URL
    var zoom: Double = 1.0

    init(url: URL) { self.url = url }

    func load() async throws -> String {
        let data = try Data(contentsOf: url)
        guard let text = String(data: data, encoding: .utf8) else { throw CocoaError(.fileReadInapplicableStringEncoding) }
        return text // a comment
    }
}
```

## Python

```python
from dataclasses import dataclass


@dataclass
class Point:
    x: float
    y: float = 0.0

    def distance(self, other: "Point") -> float:
        """Euclidean distance."""
        return ((self.x - other.x) ** 2 + (self.y - other.y) ** 2) ** 0.5


print(f"{Point(3, 4).distance(Point(0, 0)):.1f}")  # 5.0
```

## JavaScript

```js
export async function fetchJSON(url, { retries = 3 } = {}) {
  for (let attempt = 1; attempt <= retries; attempt++) {
    const response = await fetch(url);
    if (response.ok) return response.json();
    console.warn(`attempt ${attempt} failed: ${response.status}`);
  }
  throw new Error('gave up');
}
```

## TypeScript

```ts
type Shape = { kind: 'circle'; radius: number } | { kind: 'square'; side: number };

export function area(shape: Shape): number {
  switch (shape.kind) {
    case 'circle': return Math.PI * shape.radius ** 2;
    case 'square': return shape.side ** 2;
  }
}
```

## Shell

```bash
#!/bin/bash
set -euo pipefail
for file in corpus/*.md; do
  echo "rendering ${file}"
  scripts/snapshot.sh "$file" > /dev/null || exit 1
done
```

```console
$ swift build --product pp-check
Building for debugging...
Build complete! (2.31s)
```

## JSON and YAML

```json
{
  "name": "previewplus-web",
  "private": true,
  "version": 1,
  "dependencies": { "markdown-it": "15.0.3", "highlight.js": "11.12.0" },
  "tags": ["viewer", null, false]
}
```

```yaml
name: build
on: [push]
jobs:
  test:
    runs-on: macos-15 # Apple silicon
    steps:
      - uses: actions/checkout@v4
      - run: scripts/test.sh
```

## Rust

```rust
use std::collections::HashMap;

fn word_counts(text: &str) -> HashMap<&str, usize> {
    let mut counts = HashMap::new();
    for word in text.split_whitespace() {
        *counts.entry(word).or_insert(0) += 1;
    }
    counts
}
```

## Go

```go
package main

import "fmt"

func main() {
	ch := make(chan int)
	go func() { ch <- 42 }()
	fmt.Println("answer:", <-ch)
}
```

## Java and Kotlin

```java
public final class Greeter {
    private final String name;

    public Greeter(String name) { this.name = name; }

    @Override
    public String toString() { return "Hello, " + name + "!"; }
}
```

```kotlin
data class User(val name: String, val age: Int)

fun main() {
    val users = listOf(User("Ada", 36), User("Linus", 28))
    println(users.filter { it.age > 30 }.map(User::name))
}
```

## C and C++

```c
#include <stdio.h>

int main(int argc, char **argv) {
    for (int i = 1; i < argc; i++) printf("%d: %s\n", i, argv[i]);
    return 0;
}
```

```cpp
#include <vector>
#include <algorithm>

template <typename T>
T largest(const std::vector<T>& values) {
    return *std::max_element(values.begin(), values.end());
}
```

## HTML and CSS

```html
<!DOCTYPE html>
<html lang="en">
<head>
  <style>body { margin: 0; }</style>
  <script>document.title = "Hello";</script>
</head>
<body class="page"><p>Hello, <em>world</em>.</p></body>
</html>
```

```css
:root { --accent: #7458e8; }

.markdown-body a:hover {
  color: var(--accent);
  text-decoration: underline 1px;
}
```

## SQL and Ruby

```sql
SELECT author, COUNT(*) AS posts
FROM articles
WHERE published_at >= DATE '2026-01-01'
GROUP BY author
ORDER BY posts DESC
LIMIT 10;
```

```ruby
class Stack
  def initialize = @items = []

  def push(item)
    @items.push(item)
    self
  end
end

puts Stack.new.push(1).inspect
```

## Diff

```diff
--- a/render.ts
+++ b/render.ts
@@ -1,4 +1,4 @@
 const md = new MarkdownIt({
-  html: true,
+  html: false,
   linkify: true,
 });
```

## Plain

No language label:

```
Plain text, no colours.
    Indentation is kept.
```

An unknown language:

```klingon
Qapla'! This block has a label no grammar knows, so it stays plain.
```

Indented code:

    indented code is plain too

A long line scrolls sideways in its block:

```js
const veryLongLine = 'Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor incididunt ut labore et dolore magna aliqua.';
```
