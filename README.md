# Paper

Paper is the native app for [paper.college](https://paper.college). It runs on
**Android tablets, Windows and macOS** from one Flutter codebase. You can read
research PDFs with a native pdfium renderer (no webview), highlight text and
figures, take notes, look up citations and ask the paper.college AI for
explanations, glossaries and visual aids. The app is local-first: papers you
have downloaded work offline, and your edits sync to the same Supabase backend
as the web app when you are back online.

iOS/iPhone and Linux are not v1 targets.

> **Sign-in is optional.** Paper opens straight into the library. Without an
> account everything stays on the device; signing in adds sync and the AI
> features and moves what you made into your account (see
> [Optional sign-in](#optional-sign-in)). Tag releases are this online
> build. A fully offline build is still one flag away
> ([Offline-only builds](#offline-only-builds)).

## Architecture map

| Path | What lives there |
| --- | --- |
| `lib/main.dart` | Entry point: window setup, `ProviderScope`, boot |
| `lib/app/` | `App`, `go_router` router and routes, `AppShell` (adaptive nav), app-level shortcuts and commands, persisted settings, deep-link listener |
| `lib/core/` | `Env` (compile-time config), paper.college API client (Bearer auth), connectivity, deep-link service, window classes, desktop window |
| `lib/theme/` | Design tokens (`paper_tokens.dart`, generated from `design/tokens`), theme extensions, motion |
| `lib/l10n/` | `app_en.arb`. `flutter gen-l10n` writes `app_localizations*.dart` from it |
| `lib/domain/` | Models, repository/service interfaces, errors. Pure Dart |
| `lib/data/` | drift SQLite database (`db/`), local-first repositories, file store, Supabase remote and the "unconfigured" remote (`remote/`) |
| `lib/auth/` | Supabase auth repository (PKCE OAuth through the system browser, email/password, magic link), unconfigured repository, Windows `paper://` registration |
| `lib/sync/` | Outbox `SyncEngine` and its providers |
| `lib/ai/` | `HttpAiService` (paper.college AI routes), glossary remote, unavailable fallback |
| `lib/features/auth` | Sign-in screen |
| `lib/features/library` | Library screen and controller |
| `lib/features/reader` | pdfrx reader: controller, state, viewport, geometry, stylus, citations, shortcuts, widgets |
| `lib/features/panel` | Side panel and split view: Notes, Glossary, Explanation and Highlights tabs |
| `lib/features/settings` | Settings screen and the sign-out dialog |
| `lib/features/sync` | `SyncBadge` and `SyncSheet` |

Main packages: **Riverpod 3** (`flutter_riverpod`) for state and DI,
**go_router** for navigation, **drift** for SQLite, **pdfrx** for PDF
rendering and **supabase_flutter** for the backend.

The specs the app implements are in `design/specs/`: `layout-system.md`,
`flows.md`, `components.md`, `motion.md` and `screens/`.

## Setup

1. Install **Flutter 3.47.7** (stable channel). CI pins the same version.
2. **Linux hosts need `clang`.** pdfrx's `pdfium_dart` native-assets hook
   compiles with it, and `flutter test`, `flutter analyze` builds and
   `flutter build apk` all fail without it. On Debian/Ubuntu run
   `sudo apt-get install clang libsqlite3-dev`. `libsqlite3-dev` is needed by
   the drift tests.
3. **Android:** JDK 17, Android SDK with **compileSdk 36** and **NDK
   28.2.13676358**. These are the Flutter defaults that
   `android/app/build.gradle.kts` uses. minSdk is 24. Gradle installs CMake
   3.22.1 on the first build if it is missing.
   `android/gradlew` and the wrapper jar are not committed. Flutter
   regenerates them on the first `flutter build apk` or `flutter run`.
4. Generate code. Always run these steps in this order, after every pull:

   ```sh
   flutter pub get
   flutter gen-l10n
   dart run build_runner build --delete-conflicting-outputs
   ```

   Generated files (`lib/l10n/app_localizations*.dart`, `*.g.dart`) are
   **never committed**. They are gitignored, and CI generates them itself.

## Environment

Configuration is compiled in with `--dart-define` (see `lib/core/env.dart`):

| Define | Required | Default |
| --- | --- | --- |
| `SUPABASE_URL` | for online features | — |
| `SUPABASE_ANON_KEY` | for online features | — |
| `PAPER_API_BASE_URL` | no | `https://paper.college` |
| `PAPER_OFFLINE_ONLY` | no | `false` |

The easiest way to set them is a local env file:

```sh
cp env/example.json env/dev.json   # then fill in the real values
flutter run --dart-define-from-file=env/dev.json
```

`env/*.json` is gitignored. Only `env/example.json` is tracked. **Never
commit real values.**

If `SUPABASE_URL` or `SUPABASE_ANON_KEY` is missing, the app runs in
**"not configured" mode**. It creates no Supabase client, auth stays
signed out, and every network feature reports that it is unavailable. Tests
and plain `flutter run` use this mode.

### Optional sign-in

Online builds do not require an account. There is no auth gate in the
router: the app opens on the library as a **guest** (`isGuestProvider`) when
nobody is signed in.

- **Works without an account:** import from a file, the reader, text, figure
  and stylus highlights, notes, split view, export notes. Rows are owned by
  the guest id `kGuestUserId` (the nil UUID, shared with offline-only
  builds) and queued in the outbox, but nothing is pushed.
- **Needs an account, shown as a calm prompt, never hidden:** sync (the sync
  badge becomes a "Sign in" affordance in the rail / sidebar / top bar /
  reader toolbar, Settings › Sync), the Explanation and Glossary tabs
  (including visual aids), and import by link (library and citation
  popover). Each shows "Sign in to use …" with a Sign in button
  (`lib/features/auth/sign_in_prompt.dart`).
- **Sign-in** is reachable from Settings › Account and the "Sign in"
  affordance. It is pushed on top of the current route, can be closed (close
  button or back), and pops itself once signed in, so the user lands where
  they were.
- **Guest → account merge** (`lib/sync/guest_merge.dart`, run by the sync
  engine before every round with a signed-in user): rows of any *other*
  account are removed; guest papers, highlights and figure highlights are
  re-owned to the user, storage paths move from `<guest>/…` to
  `<user_id>/<uuid>.pdf` / `<user_id>/<paper_id>/<figure_id>.png` in the rows
  and in queued payloads, and any re-owned row without an op gets a `create`
  op. The engine then uploads the PDFs and upserts the rows. Client UUIDs
  plus upserts make it idempotent: nothing is duplicated, and a second run
  changes nothing. Notes, colors and reading positions are device-only and
  simply stay.
- **Sign-out** keeps a usable app. By default papers **on this device stay
  readable**, labelled "From account" in the library; papers that are only in
  the cloud are removed (they come back on sign-in). Queued changes stay and
  sync if the same account signs in again; a different account signing in
  removes them. Ticking "Remove papers from this device" in the sign-out
  dialog wipes the local data instead.

### Offline-only builds

`--dart-define=PAPER_OFFLINE_ONLY=true` builds a fully offline app
(`kOfflineOnly` in `lib/core/build_flags.dart`). The online code stays in
the repo; this build just never reaches it:

- **No Supabase at all.** `main()` skips `Supabase.initialize` (a const
  branch, so it is compiled out). The providers return local stand-ins:
  `LocalAuthRepository` (always signed in as a local user),
  `UnconfiguredRemoteDataSource`, `DisabledSyncService`,
  `UnavailableAiService` and an always-online connectivity stub (no ping).
  No HTTP client, sync engine or connectivity listener is constructed.
- **Opens straight into the library.** There is no `/sign-in` route.
- **Hidden, not "unavailable":** the sync badge, sheet and settings
  section; the Account section and sign-out; the Glossary and Explanation
  tabs, Explain buttons, `E` shortcut and visual aids; import by link
  (menu, empty state, `Mod+Shift+O`); the citation popover's Import button;
  `Mod+Shift+S`; download badges and Download / Remove download.
- **`paper://auth-callback` is ignored.** `paper://paper/<id>` still opens
  a local paper.
- **Still there:** the library (import from file, search, sort, rename,
  delete), the pdfium reader, text, figure and stylus highlights, notes,
  split view with the Notes and Highlights tabs, keyboard shortcuts, and
  settings (appearance, reader, storage with Export notes, about). The
  database and PDFs are kept on disk.

```sh
flutter run --dart-define=PAPER_OFFLINE_ONLY=true
flutter build apk --debug --dart-define=PAPER_OFFLINE_ONLY=true
```

Code reads the flag through `offlineOnlyProvider`, so tests can switch it
without recompiling (`test/offline/`, tagged `offline`).

Supabase dashboard setup (Authentication):

- Add `paper://auth-callback` and `paper://auth-callback/**` to the
  **redirect URL allow-list**. Without them Supabase falls back to the Site
  URL (https://paper.college) and Google sign-in ends on the website
  instead of returning to the app.
- Enable the **Google** provider.

## Run and build

```sh
# Run (pick a device from `flutter devices`)
flutter run -d <android-device-id> --dart-define-from-file=env/dev.json
flutter run -d windows             --dart-define-from-file=env/dev.json
flutter run -d macos               --dart-define-from-file=env/dev.json

# Build
flutter build apk --debug   --dart-define-from-file=env/dev.json  # build/app/outputs/flutter-apk/app-debug.apk
flutter build windows       --dart-define-from-file=env/dev.json  # build/windows/x64/runner/Release/
flutter build macos --debug --dart-define-from-file=env/dev.json  # build/macos/Build/Products/Debug/Paper.app
```

You can only build Windows on a Windows host (Visual Studio with the "Desktop
development with C++" workload) and macOS on a macOS host (Xcode). From Linux
you can build only the Android APK. CI builds all three.

## Deep links

The app registers the `paper://` scheme:

- `paper://auth-callback?...` is the OAuth **PKCE** redirect. Google sign-in
  (and the email confirmation, magic-link and recovery links) open in the
  **system browser**, and Supabase then redirects back to the app.
- `paper://paper/<id>` opens a paper in the reader.

How each platform registers the scheme:

- **Android:** `<intent-filter>` entries in
  `android/app/src/main/AndroidManifest.xml`.
- **macOS:** `CFBundleURLTypes` in `macos/Runner/Info.plist`.
- **Android:** the activity is `launchMode="singleTask"`, so the browser's
  `paper://auth-callback` intent reaches the running activity (app_links
  stream) instead of starting a second copy. Custom scheme: no
  `autoVerify`. `flutter_deeplinking_enabled` is off (app_links handles
  links, not the router).
- **macOS:** besides `CFBundleURLTypes`, nothing is needed in `AppDelegate`:
  app_links 7 installs its own Apple-event (`kAEGetURL`) handler.
- **Windows:** `main()` registers the app under `HKCU\Software\Classes\paper`
  at startup (`lib/auth/windows_protocol_registration.dart`, no admin
  rights needed). This covers the portable zip and `flutter run`. The Inno
  Setup installer (`installer/windows/paper.iss`) registers the same handler
  under `HKA` (HKLM for its admin install, so not in the hive of whichever
  admin approved UAC) and removes it on uninstall.
  `windows/runner/main.cpp` makes Paper single-instance: a second
  `Paper.exe "paper://…"` forwards the link to the running instance
  (`SendAppLinkToInstance`, WM_COPYDATA), focuses it and exits.
- **Code exchange:** `DeepLinkListener` exchanges the PKCE code
  (`handleAuthCallback` → `getSessionFromUrl`) on warm starts (link stream)
  and cold starts (initial link, argv on Windows). On a cold start it waits
  for `Supabase.initialize` first, and each code is handled once although
  app_links reports the launch link more than once.
- **Desktop fallback:** if the browser cannot hand the link back, the sign-in
  screen offers a **"paste the link"** field. Copy the `paper://auth-callback`
  URL from the browser and paste it there.

## Anonymous usage count

Paper is not on an app store, so there are no store stats. To know how many
people use it, the app sends one anonymous check-in per day.

- **What is sent.** a random install ID made on this device (a UUID, not
  linked to your account), the platform (android, windows or macos), the app
  version, the major OS version (for example `14` or `11`), the language
  setting (for example `en-US`) and whether someone is signed in (true or
  false). Never your user ID, email, papers or notes.
- **When.** at most once per UTC day, only when online. If it fails, nothing
  is shown and it tries again later, at most once an hour.
- **Why.** to count daily, weekly and monthly users and see which platforms
  and versions are in use.
- **Where it goes.** `POST <PAPER_API_BASE_URL>/api/app/heartbeat` on
  paper.college. It stores one row per install per day and no IP address.
- **How to turn it off.** Settings › About › "Share anonymous usage count".
  When it is off, nothing is sent. Offline-only and unconfigured builds never
  send it.
- **Code.** `lib/core/usage_heartbeat.dart` (what is sent and when),
  `lib/app/usage_heartbeat_lifecycle.dart` (when it is tried) and the switch
  in `lib/features/settings/settings_screen.dart`. The server side is
  `src/app/api/app/heartbeat/route.ts` in the paper.college repo.

## Offline and sync

- **Local-first.** All library metadata, highlights and notes live in SQLite
  (drift). Downloaded PDFs are cached on disk. Reading, highlighting and
  note-taking work offline.
- **Sync** uses an outbox. Each synced write queues an op, which is pushed
  oldest first, and then the server state is pulled and merged. Sync runs on
  start, on reconnect, every 5 minutes, on app resume, 2 s after a local
  write, and from "Sync now".
- **Conflict rules, in summary:**
  - Highlights are immutable rows (create/delete only), so they cannot
    conflict.
  - Papers have no server `updated_at`. While a paper has queued ops the
    local row wins, so the last push wins.
  - Figure notes use **last-write-wins per row on `updated_at`**. When the
    server wins, the losing local text is kept for 30 days under "Restore
    mine".
  - On 401 the outbox is kept. Other 4xx errors mark the op as failed, with
    Retry and Discard in the SyncSheet.
  - Without an account nothing is pushed. Signing in merges the guest's
    rows into the account; another account's rows are removed first (see
    [Optional sign-in](#optional-sign-in)).

  The full rules are in the doc block at the top of
  [`lib/sync/sync_engine.dart`](lib/sync/sync_engine.dart).
- **Device-only data (data-model gap, option A).** The RPR schema has no
  columns for **highlight colour, notes on text highlights, free page notes,
  and reading position / last opened**. v1 makes no schema changes, so these
  stay **on this device** and never sync. Figure notes do sync. See
  `design/specs/flows.md` ("Data-model gap").

## AI features

Explain, re-explain, glossary, glossary rating and visual aids call the
existing paper.college (RPR) Next.js routes (`lib/ai/http_ai_service.dart`).
They are online only, and the app has no on-device model.

- **Auth.** The app sends `Authorization: Bearer <supabase access token>`
  (`lib/core/paper_api_client.dart`). It refreshes the session first when the
  token is about to expire. RPR checks the token with Supabase and runs the
  route's queries as that user, so RLS applies. The refresh token never
  leaves the device.
- **Visual aids** open **externally** in the browser or system player. v1
  has no in-app player.
- **Offline vs unavailable.** The UI tells these two states apart:
  - **offline:** no connection. Cached explanations are still shown.
  - **aiUnavailable:** online, but AI cannot run because the build is not
    configured, the user is signed out, or the API rejected the session
    (401/403).

## Keyboard shortcuts

`Mod` is **Cmd** on macOS and **Ctrl** on Windows and Android. The tables come
from `design/specs/layout-system.md` §9, as implemented in
`lib/app/app_shortcuts.dart` (app-wide) and
`lib/features/reader/reader_shortcuts.dart` (reader). Inside the reader, the
reader's shortcuts win any overlap. Single-key shortcuts are disabled while a
text field has focus, and you can turn them off in Settings › Reader ›
"Single-key shortcuts".

**App-wide**

| Action | Windows / Android | macOS |
| --- | --- | --- |
| Search library (in Library) | Ctrl+F | Cmd+F |
| Focus library search (anywhere) | Ctrl+K | Cmd+K |
| Import file | Ctrl+O | Cmd+O |
| Import from link | Ctrl+Shift+O | Cmd+Shift+O |
| Settings | Ctrl+, | Cmd+, |
| Sync now | Ctrl+Shift+S | Cmd+Shift+S |

**Reader**

| Action | Windows / Android | macOS |
| --- | --- | --- |
| Tool: select / pen / figure | V / P / F | V / P / F |
| Highlight selection (last colour); no selection: Highlight tool | H | H |
| Highlight colour 1–6 (Yellow, Green, Blue, Pink, Purple, Orange) | 1 … 6 | 1 … 6 |
| Explain selection (AI) | E | E |
| Add note to selection | N | N |
| Copy selection | Ctrl+C | Cmd+C |
| Next / previous page | PageDown / PageUp · → / ← | same |
| First / last page | Home / End | Home / End · Cmd+↑ / Cmd+↓ |
| Go to page… | Ctrl+G | Cmd+Option+G |
| Zoom in / out | Ctrl+= (or Ctrl+Shift+=, numpad +) / Ctrl+- | Cmd+= / Cmd+- |
| Actual size / fit width / fit page | Ctrl+0 / Ctrl+1 / Ctrl+2 | Cmd+0 / Cmd+1 / Cmd+2 |
| Find in paper | Ctrl+F | Cmd+F |
| Next / previous match | F3 / Shift+F3 · Enter / Shift+Enter in find | Cmd+G / Cmd+Shift+G |
| Toggle side panel | Ctrl+\ | Cmd+\ |
| Side panel tab 1 / 2 / 3 | Ctrl+Alt+1 / 2 / 3 | Cmd+Option+1 / 2 / 3 |
| Close popover / clear selection | Esc | Esc |
| Close paper | Ctrl+W · Alt+← | Cmd+W · Cmd+[ |

Some §9 shortcuts are not implemented in v1: Enter/F2/Delete on library
cards, Undo/Redo, the shortcuts help (Mod+/), and full screen (F11 /
Ctrl+Cmd+F).

## Testing

```sh
flutter pub get && flutter gen-l10n && dart run build_runner build --delete-conflicting-outputs
dart format --output=none --set-exit-if-changed $(git ls-files 'lib/*.dart' 'test/*.dart')
flutter analyze          # must report "No issues found"
flutter test             # unit + widget tests (sync, repositories, auth deep links, reader, screens)
flutter test --tags offline --dart-define=PAPER_OFFLINE_ONLY=true   # offline-only build
flutter build apk --debug
```

On Linux, `flutter test` needs `clang` (the pdfium_dart hook) and
`libsqlite3-dev` (drift tests run against a real in-memory SQLite). Tests run
in "not configured" mode with fakes. They need no network and no secrets.

## CI

`.github/workflows/ci.yml` runs on **pushes to `main`, every `v*` tag, pull
requests, and manual dispatch** (`workflow_dispatch`). Feature branches are
built through their pull request, so each commit runs once. Newer runs on the
same ref cancel older ones. The shared setup action
(`.github/actions/setup-paper`) installs Flutter 3.47.7 and runs pub get,
gen-l10n and build_runner.

| Job | Runner | What it does | Artifact |
| --- | --- | --- | --- |
| Analyze & test | ubuntu | format check, `flutter analyze`, `flutter test`, offline tests with `PAPER_OFFLINE_ONLY=true` | — |
| Build Android (debug APK) | ubuntu | `flutter build apk --debug` | `paper-android-debug-apk-<ver>` → `Paper-<ver>-android.apk` |
| Build Windows (zip + installer) | windows | `flutter build windows`, zip, Inno Setup installer | `paper-windows-<mode>-<ver>` → `Paper-<ver>-windows.zip`, `Paper-<ver>-windows-setup.exe` |
| Build macOS (debug DMG) | macos | `flutter build macos --debug`, `hdiutil` DMG | `paper-macos-debug-<ver>` → `Paper-<ver>-macos.dmg` |
| GitHub prerelease | ubuntu | only on `v*` tags, after all builds | release assets |

- `<ver>` is the tag without its leading `v` (`v1.2.3` → `1.2.3`), or the
  7-character commit SHA otherwise (`scripts/ci/version.sh`).
- **Optional repository secrets:** `SUPABASE_URL`, `SUPABASE_ANON_KEY`,
  `PAPER_API_BASE_URL`. They are passed as `--dart-define`. Without them,
  the builds boot in "not configured" mode.
- **Online everywhere:** tag, `main` and PR builds are the online variant
  with optional sign-in (`PAPER_OFFLINE_ONLY=false`). Tag releases therefore
  need the repository secrets above, or they boot "not configured". For an
  offline-only build run the workflow manually (Actions › CI › Run
  workflow) with **offline_only** ticked, or build locally with
  `--dart-define=PAPER_OFFLINE_ONLY=true`.
- **Releases:** pushing a `v*` tag creates a **GitHub prerelease** headed
  "Sign-in optional — use locally, sign in for sync and AI", with
  auto-generated notes and
  these assets: `Paper-<ver>-android.apk`,
  `Paper-<ver>-windows-setup.exe` (Inno Setup), `Paper-<ver>-windows.zip`
  and `Paper-<ver>-macos.dmg`.
- **Windows build mode:** tag builds are **release mode** (unsigned).
  Branch and PR Windows artifacts are **debug** builds, which only start on
  PCs that have the Visual Studio debug runtime (`vcruntime140d.dll` etc.).
- **macOS** builds are always debug, and the debug `.app` is **arm64-only**
  (Apple Silicon).
- Per-push artifacts are kept for **14 days**.

## Installing test builds

All builds are **unsigned**, so each OS warns before running them.

- **Android:**
  1. Allow your browser or file manager to install apps (Settings → Apps →
     Special app access → Install unknown apps).
  2. Open `Paper-<ver>-android.apk`.
- **Windows:**
  - **Installer:** run `Paper-<ver>-windows-setup.exe`. On SmartScreen's
    "Windows protected your PC", choose **More info → Run anyway**.
  - **Portable:** unzip `Paper-<ver>-windows.zip` and run `paper.exe`.
- **macOS:**
  1. Open the DMG and drag **Paper** to **Applications**.
  2. The first time, right-click Paper → **Open** (then confirm), or run
     `xattr -dr com.apple.quarantine /Applications/Paper.app`.

## Known limitations / v1 deviations

- No in-app video player. Visual aids open externally.
- No PDF thumbnails in the library.
- Pen strokes snap to the text they cross and become highlights. Strokes that
  cross no text (freeform ink) are **not saved**.
- Password reset sends the email, but there is no in-app
  "set new password" screen.
- Imports are limited to **20 MB** per PDF, the same cap as RPR.
- Highlight colour, notes on text highlights, page notes and reading position
  are device-only (see [Offline and sync](#offline-and-sync)).
- The performance checklist **P1–P14** (`design/specs/motion.md`) still
  needs profiling on real devices. It is not covered by automated tests.
