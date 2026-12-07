---
title: The Harbour Station Handbook
author: Field Team North
date: 2026-12-07
tags: [handbook, field work, showcase]
reviewers:
  - Mira Okafor
  - Jonas Lindqvist
published: true
draft: false
summary:
---

# The Harbour Station Handbook

This handbook shows every Markdown feature previewPlus renders, in one document. It describes a
made-up weather station on a harbour wall, so the examples read like a real handbook. The
properties table above is the file's YAML front matter (R10).

**Contents**

1. [Text](#text)
2. [Headings](#headings)
3. [Links](#links)
4. [Lists](#lists)
5. [Quotes](#quotes)
6. [Code](#code)
7. [Tables](#tables)
8. [Images](#images)
9. [Diagrams](#diagrams)
10. [Footnotes](#footnotes)
11. [Daily routine](#daily-routine)
12. [What stays text](#what-stays-text)

---

## Text

The station logs wind, rain and tide every ten minutes. Readings are **bold** when they break a
record, *italic* when an observer estimated them, and ***both*** when an estimate broke a record.
A reading withdrawn after review is ~~struck through~~. Sensor names such as `anemo-2` and
`tide_gauge.north` are inline code.

A line ending in a backslash\
breaks without starting a new paragraph. So does a line ending in two spaces  
like this one.

Backslashes keep Markdown characters literal: \*not italic\*, \`not code\`, \# not a heading,
and 2 \* 3 = 6.

Other scripts render in the same font stack: Wetterstation am Hafen, 港の気象観測所,
Μετεωρολογικός σταθμός, and symbols such as °C, ± 0.5 hPa, → and ✓. Emoji stay emoji: 🌊 ⛅ ⚓.

A word too long for the column wraps at its edge instead of widening the page:
Donaudampfschifffahrtsgesellschaftskapitänswitwenrentenversicherungsanstalt.

## Headings

Heading levels one to four appear in the table of contents sidebar; five and six do not.

### Level three

#### Level four

##### Level five

###### Level six

### Level three

The second "Level three" heading gets the id `level-three-1`, as on GitHub, so
[this link](#level-three-1) reaches it and [this one](#level-three) the first.

## Links

- An inline link: [the station's home page](https://example.com/harbour).
- A link with a title, shown on hover: [tide tables](https://example.com/tides "Tide tables for 2026").
- A reference link: [the Beaufort scale][beaufort], defined at the end of this list.
- An autolink in angle brackets: <https://example.com/autolink>.
- A bare address, linked as on GitHub: www.example.com and https://example.com/bare.
- An email address: station@example.com.
- A link inside this page: [back to Text](#text).
- Another Markdown file, opened in a new previewPlus window: [the sample README](readme.md).
- A local file that is not Markdown, revealed in Finder and never opened: [the header picture](images/showcase.svg).
- A footnote reference, shown as a small number[^calibration].

Web links carry a small arrow, so a reader knows they leave the app.

[beaufort]: https://en.wikipedia.org/wiki/Beaufort_scale "Beaufort wind force scale"

## Lists

Unordered, nested three levels:

- Instruments
  - Weather
    - Anemometer
    - Rain gauge
    - Barometer
  - Sea
    - Tide gauge
    - Wave buoy
- Shelter
  - Hut with heating
  - Spare parts box

Ordered, starting at 3:

3. Unlock the hut.
4. Read the barometer.
5. Write the reading in the log.

Mixed, with paragraphs inside items:

1. **Morning round**

   Check every instrument for salt and bird damage. Wipe the anemometer cups.

   - Note anything broken.
   - Photograph it.

2. **Evening round**

   Copy the paper log into the database before 20:00.

Tasks, nested:

- [x] Replace the rain gauge funnel
- [ ] Order spare cups for the anemometer
  - [x] Get three quotes
  - [ ] Ask finance to approve
- [ ] Paint the hut door

## Quotes

> The sea does not care about your schedule.
>
> — the station's first keeper

Quotes nest and hold other blocks:

> **Storm procedure**
>
> 1. Close the shutters.
> 2. Move the logbook inside.
>
> > If the tide gauge alarm sounds, leave the wall at once. Readings can wait.
>
> ```sh
> station-alarm --test
> ```

## Code

Fenced code with a language label is coloured; the label picks the language.

```swift
struct Reading: Codable {
    let sensor: String
    let value: Double
    let takenAt: Date

    // Force 10 starts at 24.5 m/s.
    var isStorm: Bool { value > 24.5 }
}
```

```python
from statistics import mean

def daily_mean(readings: list[float | None]) -> float:
    """Mean of one day's readings, ignoring gaps."""
    present = [r for r in readings if r is not None]
    return round(mean(present), 1)
```

```typescript
type Tide = { at: Date; height: number };

export function highestTide(tides: Tide[], now: Date) {
  const ahead = tides.filter((t) => t.at > now);
  return ahead.sort((a, b) => b.height - a.height)[0];
}
```

```json
{
  "station": "harbour-north",
  "sensors": ["anemo-2", "rain-1", "tide_gauge.north"],
  "interval_minutes": 10,
  "online": true
}
```

```yaml
station: harbour-north
alerts:
  wind_ms: 24.5
  tide_m: 3.2
```

```sql
SELECT sensor, max(value) AS peak
FROM readings
WHERE taken_at >= date('now', '-1 day')
GROUP BY sensor
ORDER BY peak DESC;
```

In a terminal session (`console`), lines starting with `$` are commands and the rest is output:

```console
$ station-status
anemo-2           ok    11.2 m/s
tide_gauge.north  ok     2.41 m
$ station-sync --since yesterday
synced 144 readings
```

```diff
 interval_minutes: 10
-alert_wind_ms: 20.0
+alert_wind_ms: 24.5
```

An unlabelled block and an unknown label stay plain:

```
2026-12-07T06:00Z  anemo-2  11.2
2026-12-07T06:10Z  anemo-2  12.0
```

```fortran
PROGRAM STATION
  PRINT *, 'Harbour North'
END PROGRAM STATION
```

An indented block:

    ./calibrate --sensor anemo-2 --reference 10.0

A long line scrolls inside its box instead of widening the page:

```bash
curl --silent --fail --retry 3 "https://example.com/api/v1/stations/harbour-north/readings?from=2026-12-01T00:00:00Z&to=2026-12-07T23:59:59Z&sensors=anemo-2,rain-1,tide_gauge.north&format=csv" > week.csv
```

Four backticks fence a block that itself contains three:

````markdown
```sh
station-status
```
````

## Tables

Columns align left, centre and right:

| Sensor | Status | Last reading | Unit |
|:--|:--:|--:|:--|
| `anemo-2` | ✓ | 11.2 | m/s |
| `rain-1` | ✓ | 0.4 | mm |
| `tide_gauge.north` | **check** | 2.41 | m |
| `baro-1` | ~~retired~~ | — | hPa |

A pipe inside a cell needs a backslash: `a \| b` shows as `a | b`.

| Expression | Meaning |
|---|---|
| `wind \| rain` | either alarm |

A wide table scrolls sideways in its own box:

| Time | Wind (m/s) | Gusts (m/s) | Direction | Rain (mm) | Tide (m) | Pressure (hPa) | Air (°C) | Water (°C) | Visibility (km) | Observer |
|---|--:|--:|:-:|--:|--:|--:|--:|--:|--:|---|
| 06:00 | 11.2 | 15.8 | WSW | 0.0 | 2.41 | 1003.2 | 4.1 | 7.9 | 18 | Mira Okafor |
| 12:00 | 14.6 | 21.3 | W | 1.2 | 0.88 | 999.7 | 5.6 | 8.0 | 9 | Jonas Lindqvist |
| 18:00 | 19.9 | 27.4 | NW | 4.8 | 3.05 | 994.1 | 3.2 | 7.8 | 4 | Mira Okafor |

A big table: few rows, many columns, long text in each cell. This is the station's fault log.

| Fault | Reported | Sensor | What the keeper saw | Likely cause | First action taken | Readings affected | Spare parts used | Supplier and order reference | Follow-up | Status | Notes for the next keeper |
|---|---|---|---|---|---|---|---|---|---|---|---|
| F-2026-031 | 2026-11-03 06:12 by Mira Okafor during the morning round | `anemo-2`, the cup anemometer on the mast at the end of the wall | The cups turned slowly in a steady force 6 and stopped twice for a few seconds; a grinding sound came from the bearing housing | Salt crust in the upper bearing after three weeks without rain to rinse the mast | Cleaned the housing with fresh water, greased both bearings, and compared ten minutes of readings against the handheld meter | All wind readings from 2026-10-28 to 2026-11-03, flagged as **estimated** in the database | One bearing grease cartridge (type MG-2), two O-rings from the spare parts box | Nordwind Instruments, order NW-88213, delivered 2026-11-06; see <https://example.com/orders/NW-88213> | Check the bearing again after the next storm and replace both bearings if the grinding returns | ~~Open~~ Closed on 2026-11-10 | The grease gun lives in the top drawer, not the toolbox; the toolbox one is empty and should be thrown away |
| F-2026-034 | 2026-11-14 12:05 by Jonas Lindqvist at the midday reading | `tide_gauge.north`, the float gauge in the well under the hut | The automatic reading was 0.4 m higher than the staff gauge painted on the wall, and the gap grew through the afternoon | Seaweed wrapped around the float wire, holding the float up as the tide fell | Pulled the float, cut the weed away, rinsed the well, and logged staff gauge readings by hand every hour until the evening | Tide readings from 2026-11-14 09:00 to 15:30; hand readings replace them in the [daily report](#daily-routine) | None | Not needed | Fit the mesh guard over the well inlet that has been waiting in the shed since the summer | Open | If the gap returns, check the wire before anything else; the electronics have never been the cause |
| F-2026-037 | 2026-11-29 18:40 by Mira Okafor at the evening reading | `rain-1`, the tipping-bucket gauge on the hut roof | No rain recorded during a squall that soaked the observer on the way to the hut | Funnel blocked by a feather and a leaf, so water ran over the rim instead of into the bucket | Cleared the funnel in the dark with the head torch, poured a measured litre through it, and counted the tips | Rain from 2026-11-29 15:00 to 18:40, marked as **missing** rather than zero | A new funnel, since the old one was bent while clearing it | Harbour Supplies, order HS-4471, collected from the shop on 2026-12-01 | Order a funnel cover with a coarse mesh so feathers stay out | Closed on 2026-12-01 | Pour the test litre slowly; pouring fast makes the bucket tip early and the count looks short |

## Images

A picture in the `images` folder next to this file:

![Hills under an evening sun](images/showcase.svg "The view from the hut")

A picture as a link (clicking it reveals the file in Finder):

[![Small copy of the header picture](images/showcase.svg)](images/showcase.svg)

Images from the web are never loaded (R19), and images outside the document's folder are refused
(R20). Each shows a placeholder instead:

![Station webcam](https://example.com/webcam.jpg)

![A file one folder up](../README.md)

## Diagrams

Mermaid diagrams draw in the theme colours and redraw when the appearance changes.

```mermaid
flowchart LR
    R[Reading] --> V{Valid?}
    V -- yes --> L[Log]
    V -- no --> C[Check sensor]
    C --> R
    L --> A{Over alert level?}
    A -- yes --> S((Sound alarm))
    A -- no --> D((Done))
```

```mermaid
sequenceDiagram
    participant G as Tide gauge
    participant S as Station PC
    participant K as Keeper
    G->>S: 3.25 m
    S->>S: compare with alert level
    S-->>K: alarm
    K->>S: acknowledge
    Note over S,K: logged with time and name
```

```mermaid
stateDiagram-v2
    [*] --> Calm
    Calm --> Windy: wind > 10 m/s
    Windy --> Storm: wind > 24.5 m/s
    Storm --> Windy: wind < 20 m/s
    Windy --> Calm: wind < 8 m/s
```

```mermaid
pie title Readings by sensor this week
    "anemo-2" : 1008
    "rain-1" : 1008
    "tide_gauge.north" : 1002
    "baro-1" : 431
```

```mermaid
gantt
    title Winter maintenance
    dateFormat YYYY-MM-DD
    section Instruments
    Replace funnel      :done,   a1, 2026-12-01, 2d
    New anemometer cups :active, a2, 2026-12-08, 3d
    section Hut
    Paint door          :        b1, 2026-12-15, 2d
```

## Footnotes

Calibration happens twice a year[^calibration], and every reading keeps its raw value[^raw].

[^calibration]: In March and September, against the reference anemometer at the airport.

[^raw]: The database stores the raw and the corrected value side by side.

    A footnote can hold more than one paragraph when the next one is indented.

## Daily routine

This section is long on purpose: scroll through it and the table of contents marks the section
you are reading.

### 06:00 — Morning round

Walk the wall from the hut to the beacon and back. Look at each instrument before you touch it:
salt crust on the anemometer cups slows them, and a bent funnel lets rain past the gauge. Write
down what you see before you clean anything, so the log shows the state the readings came from.
Then wipe the cups with fresh water, clear the funnel, and check that the tide gauge float moves
freely in its well.

On calm mornings the harbour is quiet enough to hear the anemometer bearings. A grinding sound
means the bearings need grease; note it and carry on, since greasing waits for the afternoon.

### 09:00 — Data check

Open the station PC and compare the last three hours with the paper log. Gaps longer than
twenty minutes need a reason in the log. Values that jump by more than a third between two
readings need a second look: a gull on the anemometer reads as a gust.

### 12:00 — Midday reading

Read every instrument by eye and write the values beside the automatic ones. The two should
agree within the tolerances in the table above. If they do not, trust neither: mark both and
check the sensor in the afternoon.

### 15:00 — Maintenance

Use the afternoon for the jobs on the task list. Greasing, painting and replacing parts all
happen now, never during the morning round, so the morning readings stay comparable from day
to day.

### 18:00 — Evening reading

Repeat the midday reading. In winter this happens in the dark: take the head torch from the
hook by the door, and do not walk the wall alone when the wind is above force 8.

### 20:00 — Hand-over

Copy the paper log into the database, sign the day's page, and leave a note for the next
keeper about anything unfinished. Lock the hut.

## What stays text

previewPlus never runs script from a document (R18), so raw HTML shows as written:
<kbd>⌘</kbd>, <b>not bold</b>, <span style="color: red">not red</span>.

<details>
<summary>Not a folding block</summary>
This stays plain text too.
</details>

A `javascript:` link is not a link: [click me](javascript:alert(1)).

---

*Last reviewed 7 December 2026. Back to the [top](#the-harbour-station-handbook).*
