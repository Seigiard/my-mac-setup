# Render kit for HTML pages

Reached from the HTML-page pointer in `~/.claude/CLAUDE.md` for any HTML page, and from the `explain-diff-html` skill, whose template is built on it. `render-kit/gallery.html` shows, in working markup, every element a page uses; assemble it to see the kit in both themes.

Write bare semantic HTML and let the kit style it. The kit is one base layer on CSS variables; page markup carries three classes: `language-x` on code, `mermaid` on a diagram, and `chip` on a category chip. Two libraries load from jsDelivr as scripts: speed-highlight 2.1.0 colours code, and Mermaid draws diagrams.

## Assembling a page

A draft carries three markers and `python3 ~/.claude/shared/render-kit/assemble.py <draft> -o <page>` replaces them with the kit's files, so the page carries the kit inside itself and works from disk, by mail, or on a host. The head replacement also adds exactly one `<meta name="kit-build" content="…">`: its value is the first 7 lowercase hexadecimal characters of the SHA-256 hash of the draft file's bytes. This stable build id is the annotation storage key and is included in the Markdown header sent with feedback:

- `<!-- kit: head -->` inside `<head>`, after `<title>`: `head.html`, with charset and viewport and the base layer: the colour tokens, the type, the page shell and every bare-element rule, each with the reason for it.
- `<!-- kit: components -->` right after it: `components.css` in a `<style>`: frames and the lightbox, code colours, the Mermaid block, the term bubble, the annotation layer, print rules.
- `<!-- kit: scripts -->` at the end of `<body>`: `scripts.html`: the highlighter loader, the Mermaid loader, the term upgrade, the contents fallback, the frame lightbox, the annotation layer.

An `<img src>` that names a local file, relative to the draft, becomes a data URI, so a draft keeps its frames as files and stays small enough to read and edit. Remote and `data:` sources and markup inside comments stay as written. A missing kit file or image stops the run with exit status 1. Give an `id` to each `h1`–`h4` heading whose text repeats another's: annotations name a heading without one by its position, and the run prints a warning naming that text.

A page's own rules, when it needs any, go in a `<style>` after the components marker and use the kit's variables (`--bg`, `--surface`, `--tint`, `--fg`, `--muted`, `--line`, `--accent`, `--good`, `--bad`, `--code-bg`, `--radius`) so both themes follow.

## Colour and type

`head.html` holds the tokens, each with its Harmony step (github.com/evilmartians/harmony 1.4.0, OKLCH, equal APCA contrast per step across hues) and its reason. Take a colour for a page's own rule from those variables, so both themes follow; the theme is `color-scheme`, set by the system and overridden by a host's `data-theme="light|dark"` on `html`. Type is the system fonts of modernfontstacks.com, so nothing downloads.

## Publishing

The assembled page carries the kit and every frame inside itself, so one built file is the whole report. Before publishing, render the assembled page in a browser and look at every section, at desktop width, in the light and the dark theme. A table that scrolls sideways at desktop width is a finding: fix it first. `playwright-cli` refuses `file:` URLs, so serve the page from `127.0.0.1` to open it there. Then publish it through the `agent-reports` skill; each iteration hands over the newest link.

## Receiving annotations

The annotation layer starts as one **Annotate** button at the lower right of an assembled page. When enabled, a full-height dock overlays the right edge without moving the page. A reader selects text, chooses Comment, Delete, or Replace in the popover, edits the mark as it is saved, can enter one page comment, then copies Markdown. Marks stay in that reader's browser under the page title and build.

When a reader pastes that Markdown, act on it without asking for page context:

1. Read the header: `# Annotations · <title> · build <build>`. The optional next line is a hint naming this section. If `<build>` differs from the current draft's `kit-build` — the first seven hexadecimal characters of the SHA-256 hash of the draft bytes — warn before changing the draft.
2. Each `## <section>` names the nearest preceding heading: its `id` when present, otherwise its text. When several `h1`–`h4` headings read that text, the name ends with ` #N`: the Nth of them from the top of the page, so `## Evidence #2` is the second heading that reads `Evidence`. Find quoted text from that heading through the next heading at the same or higher level. Search the section's plain text, with a space between adjacent blocks such as paragraphs, list items and table cells. A quote is exact text with whitespace collapsed; a quote that spans blocks has one `> ` line per block. If the same quote repeats in the section, `**after:** <preceding text>` selects the occurrence whose preceding text ends with that value.
3. Each quoted block ends with one action: `**comment:** <text>`, `**delete:** [reason]`, or `**replace:** <replacement>`. Text of one line follows the marker. Text of several lines starts on the next line as a fenced `text` block: the text is the fence content verbatim, blank lines, `> ` and `## ` lines included. In older pastes, unfenced text continues through the first blank line. Apply `delete` and `replace` literally. Use judgment for `comment`: make the useful change it asks for, or explain why no change is needed. `delete` may have no reason.
4. `## Page` holds one `**note:** <text>` entry. Its text continues to the end of the Markdown and may span several lines. For older pastes, accept several `**note:**` entries and use judgment for each note. `## Frame N` is reserved for a figure annotation: its quote is the figure caption. `## Diagram: <first source line>` is reserved for a diagram annotation: its quote is node text. The current controls do not create figure or diagram anchors, but accept these sections when pasted.
5. Reassemble the changed draft and publish the new page link. Reply with one line for each annotation: `applied`, `changed` and why, or `not applied` and why.

### When a project names a Claude Artifact as the host

Artifacts allow scripts from a few CDNs and block external stylesheets. The kit has none, so the same built file publishes as it is. The Artifact host wraps the file in its own skeleton, so a page may start at `<title>` without `<html>`, `<head>` or `<body>`; the head snippet's `<meta charset>` still matters when the same file is opened from disk. That host draws `pre.mermaid` itself, with Mermaid's default theme, which the page's CSS recolours.

## The vocabulary

| Element | Markup | Effect |
|---|---|---|
| `main`, `nav` | `<main lang="en">…</main>`; `<nav aria-label="Contents"><ul><li><a href="#…">…</a></li></ul></nav>` right after the `hgroup` | text on the left, the contents on the right, sticky, with the current section lit; on a phone or a window under 936 px a row of pills above the text. Hidden in print |
| `hgroup` | `<hgroup><h1>…</h1><p>meta</p></hgroup>` | the page title and its meta line, over a rule |
| `dl` | `<dl><dt>Label</dt><dd>…</dd></dl>`, inside an `<article>` when it needs a title band | two-column grid, labels in the accent colour, one column on phones |
| `article` | `<article><header>…</header>…<footer>…</footer></article>` | a soft-filled card; `header` and `footer` sit under and over a rule |
| `figure` | `<figure><img …><figcaption>… <small>source</small></figcaption></figure>`; two to compare sit in a bare `<div>` | a bare frame with a muted caption numbered by a CSS counter whose label follows the nearest `lang` ("Frame N.", `ru`: «Кадр N.»; another language adds its own `:lang()` rule in the page's `<style>`); a tall frame stops at three quarters of the screen height; a click opens the frame at natural size, and a click or Escape closes it |
| `span.chip` | `<span class="chip good">corroborates</span>`, `<span class="chip bad">contradicts</span>`, `<span class="chip new">new capability</span>` | names the category an item belongs to, from a set of names the author picks once for the page. In a card header or table cell it is a pill; beside an `h2`–`h4` heading it is small uppercase text. Put the explanation of a verdict in plain text beside the chip or in the next column, never inside it |
| `ins`, `del`, `mark`, `small` | `<ins>inserted text</ins>`, `<del>deleted text</del>`, `<mark>highlighted text</mark>`, `<small>small print</small>` | inserted text is good-coloured; deleted text is bad-coloured and struck through; highlighted text has a tinted background; small print is muted. Each keeps its HTML meaning and wraps as inline text |
| `table` | `<table>…</table>` | rows alternate a fill; a wide table scrolls inside itself |
| `details` | `<details><summary>…</summary>…</details>` | a collapsed block; the summary is a fill button |
| `blockquote` | `<blockquote>…</blockquote>` | a rule or edge case set apart from the prose, behind an accent line |
| `ul` with a checkbox | `<li><label><input type="checkbox"> …</label></li>` | items the reader can tick, no bullets |
| `dfn` | `<dfn title="definition">term</dfn>` | a term defined at first use: dotted underline and a bubble on hover or focus, anchored to the term and flipping at the screen edge. Without the script the browser's own tooltip shows |
| `pre > code` | `<pre><code class="language-ts">…</code></pre>` | a code block; see below |
| `pre.mermaid` | `<pre class="mermaid">flowchart LR …</pre>` | a diagram; see below |

## Code blocks

A code block is `<pre><code class="language-<lang>">` holding the text with `<`, `>` and `&` escaped; the loader hands it to the highlighter. `diff` tints added and removed lines across the block and mutes `@@` lines, so a sketch of a change needs no spans of your own. Real code takes `ts`, `js`, `bash`, `sql`, `yaml`, `json`, `py`, `go`, `rs`, `html`, `css`, `md`, or `plain`; a language the highlighter has no grammar for prints as plain text. Inline code is a bare `<code>`.

## Diagrams

A diagram is `<pre class="mermaid">`; the kit loads Mermaid only on a page that has one, and the page's CSS recolours its SVG from the kit's variables in both themes, whether the kit's loader or the host (Claude Artifacts) drew it. That covers flowcharts, sequence and state diagrams; another diagram type keeps Mermaid's own colours. A flow between screens, data changing shape with an example value per node, a sequence or a state diagram all use it. A node that carries an example value takes a Markdown string in backticks, so its label is bold and its value sits on the next line: ``menu["`**Menu**`` then a line break then ``status = paid`"]``; without the backticks the `**` prints as text. A diagram keeps its natural size and scrolls when wider than the column. A screen is a frame, never a diagram.
