# <img src="Screenshots/AppIcon-64.png" alt="Briff Jason app icon" width="64" height="64" align="absmiddle"> Briff Jason

Briff Jason is a native macOS app for viewing and editing JSON files. Open one
file for a focused read, or open a folder to browse its top-level JSON files in
a searchable sidebar of live data cards. View shows an expandable tree without
JSON punctuation; Edit is the plain JSON source with native undo. Changes are
written only when you press **Save**. Unsaved content is marked by a yellow
asterisk beside the filename.

Requires macOS 14 or later.

## What it does

- **View as a data tree** — every object, array, member and element is a row,
  and every container starts expanded when a file is opened or selected.
  Disclosure controls collapse and expand branches. Keys, values and type
  labels are shown with hierarchy and color instead of quotation marks,
  braces, brackets, commas or colons. Empty containers and long strings have
  quiet, readable presentations.
- **Edit the plain JSON source** — switch to Edit with the pencil or `⌘2`.
  The editor is the existing native `NSTextView`: undo, selection, find and
  input-method behavior are preserved, while smart quotes and substitutions
  remain off.
- **Strict, located validation while you type** — there is no syntax popup.
  In Edit, a red validation message appears at the right of the existing
  status bar (beside the separate save indicator) with a line, column and
  useful reason, such as `Line 4, column 9 — expected ','`. It clears as soon
  as the source is valid. Invalid intermediate edits stay in memory and can
  still be saved explicitly. If you enter View with invalid JSON, an inline
  state explains the error and offers a **Go to Edit** button.
- **Indent / Compact control** — in Edit, one toolbar control cycles the whole
  document through **4 spaces → 2 spaces → single line → 4 spaces**. The icon
  and accessibility label describe the next action: `chevron.right` for
  **Format with 4 spaces**, `chevron.left` for **Format with 2 spaces**, and a
  dash (`minus`) for **Minify to one line**. The visible word is **Indent**
  except when the next press minifies, when it becomes **Compact**. Every
  press re-emits the entire file and normalizes irregular whitespace. A
  compact one-line object or array always becomes readable 4-space multiline
  JSON on its first click, even if the document previously used another
  width. Minifying removes only formatting whitespace (including the trailing
  newline); spaces inside strings are data and stay intact. The control is
  disabled in View because it has no visible source to reformat, and disabled
  while the JSON is invalid. In Edit the rewrite is one undoable action.
  Like typing, formatting only changes the in-memory document: it marks the
  filename with a yellow asterisk and leaves the original file untouched.
  Switching to View or selecting another file keeps those edits pending; close
  the document, window or app and a **Save / Cancel / Don’t Save** prompt
  protects them. Click **Save** to write the formatted content.
- **Data stays intact** — object member order, array order, duplicate keys,
  string values and the exact source spelling of numbers are preserved.
  Numbers never round-trip through floating point.
- **Strict JSON, with top-level scalars** — RFC 8259 syntax with no comments,
  trailing commas, single-quoted strings, `NaN`, leading-zero numbers or
  trailing garbage. Object keys must be strings; all six JSON value types
  work at the top level.
- **Open and focus** — **Open File…** (`⌘O`) accepts `.json` only. A single
  file gets the whole window without the sidebar.
- **Browse a folder** — **Open Folder…** (`⇧⌘O`) scans only the immediate
  folder for `.json` files (subfolders are not scanned). Cards fill in
  asynchronously; search covers the filename, path, root summary, keys and
  preview values. Refresh picks up new files.
- **New, save, print** — **New** (`⌘N`) creates a file seeded with `{}` and
  opens it in Edit. An existing empty file still opens normally and is shown
  as invalid until it contains a JSON value. Nothing autosaves: typing and
  formatting wait for **Save** (`⌘S`). Switching files keeps unsaved
  documents dirty; closing a dirty document, the window or quitting prompts
  **Save / Cancel / Don’t Save**. **Print** (`⌘P`) prints the expanded tree in
  View and the plain source in Edit. Print is disabled for an invalid View
  (Edit can still print the source).
- **Comfortable around the edges** — text size from 12 to 24 px, System/Light/
  Dark appearance, a hideable sidebar (`⌃⌘S`), drag-and-drop, and
  restoration of the last file or folder through app-scoped security bookmarks.
  Cobalt-blue accents, buttons, borders, the app icon and the top-bar mark
  distinguish Briff Jason from Briff Markdown; validation errors stay red.
- **Sample Vault** — **Explore the Sample Vault** opens seven valid JSON files
  covering nesting, arrays, strings and escapes, Unicode, large and unusual
  numbers, booleans, `null` and empty containers, plus a deliberately
  one-line request payload for trying the Indent pretty-printer. New bundled
  samples merge into an existing vault without overwriting edits.
- **Default for JSON** — **Briff Jason → Set Briff Jason as Default for JSON
  Files** asks for confirmation before changing the system default for
  `public.json` / `.json`. It does not register Markdown or plain-text types.
- **Local only** — files stay on your Mac. There is no account, analytics or
  network client entitlement. The old web preview runtime, its assets and its
  tests are gone.

### Keyboard shortcuts

| Action | Shortcut |
| :--- | :--- |
| New JSON file | `⌘N` |
| Open file | `⌘O` |
| Open folder | `⇧⌘O` |
| Close document | `⇧⌘W` |
| Save now | `⌘S` |
| Print | `⌘P` |
| View (data tree) | `⌘1` |
| Edit (JSON source) | `⌘2` |
| Toggle file sidebar | `⌃⌘S` |
| Rescan folder | `⌘R` |
| Smaller / larger text | `⌘−` / `⌘+` |
| Default text size | `⌘0` |

The formatting action is in the View menu (and the Indent / Compact control
beside Print). It is enabled only in Edit and has no assigned keyboard
shortcut.

## Running from source

Requires macOS 14 or later and Xcode.

Open `BriffJason.xcodeproj`, choose the **BriffJason** scheme and press Run.
The project is generated from the source tree; regenerate it after adding or
removing files with:

```bash
python3 scripts/generate_project.py
```

Verification helpers:

```bash
make unit-test    # BriffJasonTests
make ui-test      # slow visual suite — only when deploying or explicitly requested
```

`make build` produces a Release app in `build/`, and `make archive` or
`make notarize` run the distribution flows. The checkout used for this fork
was verified with a Debug app build and the unit-test target; no Release,
archive, notarization or UI test run was performed.

The app icon and top-bar mark are generated from
[`Design/appicon.jpg`](Design/appicon.jpg) on Apple’s 824-on-1024 macOS icon
grid. The mark is a solid cobalt-blue arrowhead pointing right, followed
closely by an off-white right chevron, on the app’s dark navy tile:

```bash
swift scripts/make_icon.swift
```

## Privacy

Briff Jason does not collect data. Documents are read and saved where they
live on your Mac. There are no accounts, sign-ins, analytics or tracking, and
the app has no network client entitlement. JSON has no external resources to
load, so opening a document never fetches a remote image or page.

## Setting Briff Jason as the default app for JSON

1. In the menu bar, choose **Briff Jason → Set Briff Jason as Default for JSON
   Files**.
2. Confirm **Set as Default**, or **Cancel** to leave your settings unchanged.
3. If successful, Briff Jason becomes the default for `public.json` / `.json`.

To change it later, select a `.json` file in Finder and choose
**File → Get Info → Open With**.

## Project notes

- `BriffJason/Models/JSONParser.swift` is the strict scalar-based parser and
  ordered `JSONValue` tree; `JSONFormatter.swift` is the data-preserving
  formatter and indentation control model.
- `BriffJason/Models/JSONDocument.swift` holds the per-document analysis
  (parsed value, diagnostic, sidebar outline); `JSONTree.swift` flattens rows
  for the lazy native view in `BriffJason/Views/JSONTreeView.swift`.
- `BriffJasonTests/` covers strict parsing, escapes and error locations,
  ordered formatting and number preservation, tree expansion/collapse,
  outline/search metadata, explicit saves and unsaved-change prompts,
  indentation controls, the undoable editor rewrite, printing text and
  `public.json` registration.
- The old Markdown preview resources, `WKWebView` runtime, Markdown samples and
  preview-runtime tests were removed rather than carried into the fork.

## Apps for All

Check more business apps at [briff.net](https://briff.net) – tools and games at [kuyawa.net/apps](https://kuyawa.net/apps)  
Made with ♥️ by DeepSeek
