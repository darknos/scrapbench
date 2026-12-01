# App Store build

Status: design approved 2026-10-29, not implemented. Changes
`2026-10-26-daily-notes-design.md` (conflict copies move to Application
Support) and `docs/style.md` (money rule). The direct build (zip, dmg,
Homebrew tap) stays the main channel and keeps its behaviour except where
this spec says otherwise.

## Goal

The same Scrapbench on the Mac App Store, built from the same source tree
and the same Makefile. The App Store build runs in the sandbox, so it loses
what the sandbox forbids (user scripts, Automator services, the headless
modes) and nothing else. Prompt transformers, the hotkey, launch at login
and "Take to Scrapbench" stay.

Money: the source is MIT and the direct build is free, as today. The App
Store build is a one-time purchase at a fixed price set in App Store
Connect. There is no in-app purchase, no subscription, no "Pro", no feature
gating and no code that checks a receipt. The one form of money outside the
store is GitHub Sponsors.

Nothing in the direct build changes for existing users except the location
of conflict copies (below).

## What the sandbox changes

| | Direct build | App Store build |
|---|---|---|
| Detection | `Distribution.isSandboxed == false` | `APP_SANDBOX_CONTAINER_ID` set |
| Default scrap file | `~/Documents/scrapbench.md` | `<container>/Library/Application Support/Scrapbench/scrapbench.md` |
| Choose… in Settings | points the app at the chosen path | moves the file there and keeps a security-scoped bookmark |
| Conflict copies | Application Support (changed) | Application Support |
| Backups, rescue copies | Application Support | Application Support, inside the container |
| Transformers folder | `~/Library/Application Support/Scrapbench/Transformers/` | the same path inside the container; "Open folder" opens it |
| Scripts, Services, `--transform`, `--set-key` | yes | hidden (already) |
| Prompt transformers | yes | yes (`network.client` entitlement) |
| API keys | login keychain | data protection keychain |
| Sponsor link in About | yes | hidden |
| Hotkey, launch at login, Take to Scrapbench (receiving) | yes | yes, unchanged |

`Settings.supportDirectory` and `Settings.transformersDirectory` already
come from `FileManager`, which returns the container paths in the sandbox;
no code change there.

Found while testing: the first launch of a sandboxed build moves
`~/Library/Preferences/org.nosenko.Scrapbench.plist` into the container
(macOS container migration for the same bundle id). For a user who installs
the App Store build next to the direct build this means the store build
starts with their settings (font, hotkey, window frame, AI provider) and
the direct build falls back to defaults. `filePath` is migrated too but
ignored in the sandbox (no bookmark), so the store build still starts on
the container file. README says so in one sentence; nothing in the code
works around it.

## Scrap file

### Default

`Settings.defaultFileURL` is `supportDirectory/scrapbench.md` when
`Distribution.isSandboxed`, else `~/Documents/scrapbench.md` as today. The
first launch of the App Store build shows no dialog: the panel opens on an
empty file in the container.

### Choose… (App Store build)

The `NSSavePanel` in Settings stays. In the sandbox it starts in
`~/Documents` while the current file is in the container (the panel runs
outside the sandbox, cannot show the container and otherwise falls back to a
folder of its own choosing, seen as the direct build's
`~/Library/Application Support/Scrapbench/`), and in the current file's
folder otherwise. Its message says what a new name does: "Pick an existing
file or type a new name. A new name moves the scrap file there." The result
is handled differently from the direct build:

- The chosen URL is an existing file: the app uses it as is. Its content
  is not touched; the file in the container is left where it is.
- The chosen URL does not exist: the current file is moved there
  (`FileManager.moveItem`), so the scraps follow the user. If there is no
  current file yet (nothing saved), an empty file is created, because a
  bookmark needs a file. Backups stay
  in the container. If the panel is open, the session is saved and hidden
  first, as on `Esc`.
- Either way the app stores a security-scoped bookmark
  (`bookmarkData(options: .withSecurityScope)`) in `UserDefaults` under
  `fileBookmark`, and the path under `filePath` as today, for display.

The direct build keeps today's behaviour: Choose… points the app at the
path, an unknown name starts empty on the first save. The move is a sandbox
rule because the container default is hidden from the user and moving is
the whole point of choosing; the direct build already shows the file in
Documents.

### Resolving at launch (App Store build)

`Settings` resolves `fileBookmark` once at init, before anything touches
the file:

1. No bookmark: `fileURL` is the default in the container.
2. Bookmark resolves: `fileURL` is the resolved URL and
   `startAccessingSecurityScopedResource()` is called once, for the life
   of the process (one file, one scope; the matching `stop` runs only when
   Choose… switches to another file). If the bookmark is stale
   (`bookmarkDataIsStale`), it is re-created from the resolved URL and
   saved.
3. Bookmark does not resolve (file deleted, volume missing, permission
   revoked), or resolves to a path inside `.Trash` (a bookmark follows the
   file into the Trash, and autosaving there would lose the scraps on the
   next Empty Trash): the app shows an `NSAlert` before the panel can open:
   "Scrapbench can't open <path>" with the buttons `Choose…` (runs the
   Choose… flow; cancelling it shows the alert again), `Use default`
   (clears `fileBookmark`, sets the container default; an existing default
   file is used, not overwritten) and `Quit` (also on `Esc`; the bookmark
   stays, so a volume that mounts later, as at login, is found on the next
   launch). The status item menu is disabled while the alert runs, so
   `Quit` is the only way out without changing the file.

The resolved `fileURL` goes into `ScrapStore` as today. No other code
knows about bookmarks.

### Settings copy

The file row shows the current path. In the sandbox the container path is
long; the row shows it shortened to `Application Support/Scrapbench/scrapbench.md`
with a "Show in Finder" button (`NSWorkspace.activateFileViewerSelecting`),
in both builds.

## Conflict copies (both builds)

`ScrapStore.save` writes the conflict copy to
`supportDirectory/<name>.conflict-<timestamp>.md` instead of next to the
scrap file. A file-scoped bookmark grants no access to siblings, and two
behaviours for one file are not worth it. `ScrapStoreTests` and the daily
notes spec change accordingly. The banner keeps its wording and shows the
file name; HelpText and README say where conflict copies go.

## Keychain

`Keychain` adds `kSecUseDataProtectionKeychain: true` to every query when
`Distribution.isSandboxed`. A sandboxed app with a provisioning profile has
the data protection keychain under its application identifier, no extra
entitlement, and items there never trigger the "wants to access" dialog
that the login keychain shows for an item written under another signature.
The direct build keeps the login keychain. Keys do not migrate between the
two builds: a user who has both types the key once per build. The dev
annoyance of ad-hoc rebuilds asking for the key is unrelated and stays.

## UI copy

- HelpText "Files": the default path and the conflict path depend on the
  build; the text is built from `Settings.defaultFileURL` and
  `Settings.supportDirectory`, not hard-coded.
- About: a `Sponsor` link (`https://github.com/sponsors/darknos`) under the
  repository link in the direct build; hidden in the App Store build
  (guideline 3.1.1 forbids external payment links). The repository link
  stays in both.
- Settings → Transformers already switches its copy on
  `Distribution.isSandboxed`.
- Nothing in the App Store build says "free on GitHub".

## Repository files

- `Resources/Scrapbench.entitlements`:
  `com.apple.security.app-sandbox`,
  `com.apple.security.network.client`,
  `com.apple.security.files.user-selected.read-write`,
  `com.apple.security.files.bookmarks.app-scope`.
  Nothing else: no Downloads, no Apple Events, no printing. The store
  signature additionally carries `com.apple.application-identifier` and
  `com.apple.developer.team-identifier`, taken from the provisioning profile
  by `Scripts/appstore-entitlements.sh` (Xcode adds them itself; without them
  App Store Connect rejects the bundle and the data protection keychain
  answers `errSecMissingEntitlement`). The ad-hoc build must not have them or
  it does not launch.
- `Resources/PrivacyInfo.xcprivacy`: no tracking, no collected data types,
  accessed API types `NSPrivacyAccessedAPICategoryUserDefaults` (`CA92.1`)
  and `NSPrivacyAccessedAPICategoryFileTimestamp` (`C617.1`, backups and
  the save status). Copied into the bundle only by `make appstore`.
- `Resources/Info.plist` gains `LSApplicationCategoryType =
  public.app-category.productivity` and `ITSAppUsesNonExemptEncryption =
  false` (HTTPS only). Both are harmless in the direct build, so one plist
  serves both.
- `docs/privacy.md`: the privacy policy App Store Connect links to. The
  app collects nothing; text leaves the Mac only when the user has entered
  their own API key, and then only to the provider the user chose.
- The provisioning profile is not in the repository; CI gets it from a
  secret.

## Build

New Makefile target `make appstore`. Variables, all required for a real
build:

```sh
make appstore SIGN_APP="Apple Distribution: Serhiy Nosenko (TSLD4ZR9YC)" \
              SIGN_PKG="3rd Party Mac Developer Installer: Serhiy Nosenko (TSLD4ZR9YC)" \
              PROFILE=path/to/Scrapbench.provisionprofile
```

Steps: the same `swift build` and bundle assembly as `make app`, then
`PROFILE` copied to `Contents/embedded.provisionprofile`,
`PrivacyInfo.xcprivacy` to `Contents/Resources/`, `codesign --force
--options runtime --timestamp --entitlements Resources/Scrapbench.entitlements
--sign "$(SIGN_APP)"` on the nested bundle and then the app (the
KeyboardShortcuts resource bundle included), and `productbuild --component
build/Scrapbench.app /Applications --sign "$(SIGN_PKG)"
build/Scrapbench-<version>.pkg`. `make app` is untouched.

Local check without certificates: `make appstore` with the variables left
at their defaults (`SIGN_APP=-`, no `PROFILE`) signs ad-hoc with the
entitlements and skips the `.pkg`. The sandbox is switched on by the
entitlements alone, so the file row, Choose…, bookmarks, the alert and the
hidden sections can all be tested from `build/Scrapbench.app`. The one
thing that needs the profile is the data protection keychain
(`errSecMissingEntitlement` without an application identifier), so the
key test runs only on the real `.pkg`: `sudo installer -pkg
build/Scrapbench-<version>.pkg -target /`, launch from `/Applications`.

## CI

`release.yml` gets a second job `appstore`, same tag trigger, same runner,
independent of `release` (a failure in one does not block the other).

- Secrets: `MACOS_APPSTORE_CERT_P12` (one p12 holding the Apple
  Distribution and Mac Installer Distribution certificates),
  `MACOS_APPSTORE_CERT_PASSWORD`, `MACOS_PROVISION_PROFILE` (base64). The
  App Store Connect API key secrets already used for notarization are
  reused for the upload.
- Steps: version from the tag as in `release` (`CFBundleVersion =
  GITHUB_RUN_NUMBER`, monotonic, enough for the store), import the p12
  into a temporary keychain, decode the profile, `make test`, `make
  appstore`, upload with
  `xcrun altool --upload-app -t macos -f build/Scrapbench-<version>.pkg
  --apiKey … --apiIssuer …`, remove the keychain.
- Publishing is manual in App Store Connect after review. CI never
  submits for review.

## Store listing

- One-time purchase; the price lives in App Store Connect.
- Category Productivity. Privacy nutrition label "Data Not Collected".
- Description and review notes say what the direct build's README says,
  in the store's voice: one plain-text file, separators, transformers,
  prompts with the user's own key. Review notes explain that prompt
  transformers need a key and that without one the palette item reports
  `no key`; no test key is given to Apple.
- Screenshots: the bench over a dark desktop, the palette, Settings → AI.
  Recorded by hand; not part of this spec.

## README and style

- README: an App Store badge next to the Homebrew and dmg instructions,
  with one line: free from GitHub, paid on the App Store, the same app
  except what the sandbox forbids (scripts and Services). A `Sponsor`
  link in the Author section.
- `docs/style.md`: the "nothing commercial" line becomes: the source is
  MIT and the direct build is free; the App Store build is a one-time
  purchase; GitHub Sponsors is the only money outside the store; still no
  "Pro", no tiers, no waitlists, no pricing inside the app.

## Testing

Core: `ScrapStoreTests` cover the new conflict location. `Keychain`,
bookmarks and the alert are app code, verified by hand with the
installed `.pkg`:

1. First launch: panel opens, file row shows the container path, a scrap
   saves there.
2. Choose… with a new name in `~/Documents`: the file moves, the old one
   is gone from the container, the panel shows the new name.
3. Relaunch: the same file opens without a dialog (bookmark resolved).
4. Delete the file in Finder, relaunch: the alert appears; `Use default`
   opens the container file; `Choose…` from the alert works too; `Quit`
   exits and the next launch shows the alert again.
5. Settings → AI: enter a key, Test succeeds, relaunch, no keychain dialog.
6. A `.prompt` in the container Transformers folder runs from the palette.
7. Direct build after the change: conflict copy appears in Application
   Support, everything else as before.

## Out of scope

- Receipt validation, trials, IAP of any kind.
- Migrating settings or keys from the direct build into the App Store
  build; the sandbox gives the App Store build its own defaults and
  keychain and that is fine.
- An `.xcodeproj`; the Makefile stays the only build.
- Localisation of the store listing.
