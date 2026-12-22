# <img src="Screenshots/AppIcon-64.png" alt="Briff Jason app icon" width="64" height="64" align="absmiddle"> Briff Jason

Briff Jason is a simple macOS app for viewing and editing JSON files. Open one
file for a focused read, or open a folder to browse its top-level `.json` files
in a searchable sidebar with live data cards. View shows an expandable data
tree without JSON punctuation; Edit is the plain JSON source. Nothing is
written to disk until you press **Save**.

Requires macOS 14 or later.

## Screenshots

| Reading | Editing |
| :---: | :---: |
| ![Sample Vault in dark mode](Screenshots/sample-vault-dark.png) | ![The JSON source editor](Screenshots/editor-dark.png) |

| Welcome | Light appearance |
| :---: | :---: |
| ![Briff Jason welcome screen](Screenshots/welcome-light.png) | ![Sample Vault in light mode](Screenshots/sample-vault-light.png) |

## What it does

- **View JSON as a tree** — every object, array, member and value is a row.
  Objects and arrays start expanded; disclosure controls collapse and expand
  branches. Keys, values and type labels replace the punctuation, and empty
  containers and long strings have readable presentations.
- **Edit the source** — switch to Edit with the pencil or `⌘2`. The editor is
  a plain JSON source view with native undo, selection, find and input-method
  behavior. A red status-bar message gives a located reason when the JSON is
  invalid, and an invalid View offers a **Go to Edit** button.
- **Indent / Compact** — one toolbar control cycles the whole document through
  **4 spaces → 2 spaces → single line → 4 spaces**. Its icon and label describe
  the next action: right chevron for 4 spaces, left chevron for 2 spaces, or a
  dash and **Compact** for a single line. It is disabled in View and for invalid
  JSON. Formatting is one undoable edit.
- **Save on your terms** — typing and formatting wait for **Save** (`⌘S`);
  nothing autosaves. A yellow filename with an asterisk marks unsaved content.
  Switching to View or selecting another file keeps pending edits. Opening
  another file or folder, closing the document, closing the window, or quitting
  asks **Save / Cancel / Don’t Save**. **Cancel** leaves everything intact;
  **Don’t Save** leaves the original file on disk untouched. **New** (`⌘N`)
  creates a file seeded with `{}` and opens it in Edit.
- **Strict, located validation** — the parser follows RFC 8259, including
  top-level scalars, and rejects comments, trailing commas, leading-zero
  numbers and trailing garbage. Numbers keep their exact source spelling and
  object order, duplicate keys and string values are preserved.
- **Open files and folders** — **Open File** (`⌘O`) accepts `.json` files;
  **Open Folder** (`⇧⌘O`) shows the folder’s top-level JSON files in a
  searchable sidebar of live data cards. Press Refresh (`⌘R`) to pick up new
  files. **Open** also offers the built-in Sample Vault.
- **Print** — **Print** (`⌘P`) prints the expanded tree in View and the plain
  source in Edit. It is disabled for an invalid View.
- **Make it comfortable** — text size from 12 to 24 px, System / Light / Dark
  appearance, a hideable sidebar (`⌃⌘S`), drag-and-drop opening, and restoration
  of the last file or folder on the next launch.
- **Choose it as your default** — use **Briff Jason → Set Briff Jason as Default
  for JSON Files** to make it the default app for `.json` documents.
- **Everything stays on your Mac** — files are read and saved where they live.
  There are no accounts, analytics, tracking or network access.
- **Try it out** — choose **Explore the Sample Vault** for seven ready-made
  JSON files covering trees, arrays, Unicode, numbers, escaped strings, empty
  containers and a compact request payload.

### Keyboard shortcuts

| Action | Shortcut |
| :--- | :--- |
| New file | `⌘N` |
| Open file | `⌘O` |
| Open folder | `⇧⌘O` |
| Close document | `⇧⌘W` |
| Save | `⌘S` |
| Print | `⌘P` |
| View | `⌘1` |
| Edit | `⌘2` |
| Toggle file sidebar | `⌃⌘S` |
| Rescan folder | `⌘R` |
| Smaller / larger text | `⌘−` / `⌘+` |
| Default text size | `⌘0` |

## Privacy

Briff Jason does not collect any data. Your JSON files are read and saved
locally on your Mac, with no account, sign-in, analytics or tracking. The app
has no network client entitlement and never uploads your files.

## Setting Briff Jason as the default app for JSON

1. In the menu bar, choose **Briff Jason → Set Briff Jason as Default for JSON
   Files**.
2. A confirmation appears. Choose **Set as Default** to continue, or **Cancel**
   to leave your settings unchanged.
3. If successful, Briff Jason confirms that it is now the default app for
   `.json` files.

You can change this later by selecting a `.json` file in Finder and choosing
**File → Get Info → Open With**.

## Running from source

Requires macOS 14 or later and Xcode.

Open `BriffJason.xcodeproj`, choose the **BriffJason** scheme, and press Run.
Or build a Release copy locally with:

```bash
./scripts/build-app.sh Release
```

The app icon and top-bar mark are generated from
[`Design/appicon.jpg`](Design/appicon.jpg) on Apple’s 824-on-1024 macOS icon
grid:

```bash
swift scripts/make_icon.swift
```

Run the unit tests with `make unit-test`.

## Apps for All

Check more business apps at [briff.net](https://briff.net) – tools and games at [kuyawa.net/apps](https://kuyawa.net/apps)  
Made with ♥️ by DeepSeek
