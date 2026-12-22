# Briff Jason — Mac App Store

This is the local distribution checklist for the JSON fork. It does not record
an App Store submission; the Briff Markdown submission state from the source
app does not apply to this bundle.

## App Store Connect

| Field | Value |
| --- | --- |
| App name | Briff Jason |
| Bundle ID | `net.briff.jason` |
| SKU | `BRIFF_JASON_MAC_001` |
| Apple team ID | `8ZHG6P989M` |
| Version | 1.0.0 (1) |
| Minimum macOS | 14.0 |
| Category | Productivity |
| Price | Free |

The product is a fork of Briff Markdown with a fresh bundle identifier,
defaults keys and window autosave name. No Markdown App Store build or review
record should be reused for it.

## Build and export

```bash
./scripts/archive-appstore.sh
```

This creates:

- `build/AppStore/Briff Jason.xcarchive`
- `build/AppStore/export/Briff Jason.pkg`

The export uses automatic signing for team `8ZHG6P989M`, the
`app-store-connect` distribution method, and `-allowProvisioningUpdates`.
From there the `.pkg` can be uploaded with AppRunway, Transporter or Organizer
after the new App Store Connect record and metadata exist. No archive or upload
has been run for this fork.

## Release protections

- App Sandbox
- User-selected files, read/write
- Security-scoped bookmarks, app scope
- Printing
- Hardened Runtime

There is no network client entitlement: removing the Markdown web preview
removed the app's only reason for one. Debug builds leave the sandbox off so
unit and UI test fixtures can access temporary files outside a sandbox. The
exported App Store package uses the Release entitlements and does not include
`get-task-allow`.

`BriffJason/Resources/PrivacyInfo.xcprivacy` declares UserDefaults and file
timestamp API access and states that the app does not track users or collect
data. `ITSAppUsesNonExemptEncryption` is false in the Info.plist.
