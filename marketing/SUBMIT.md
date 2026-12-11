# Submitting Paper to the stores

Targets are the Microsoft Store and the Mac App Store. Paper is not published on Google Play. Android ships as a direct APK from paper.college.

Nothing here has been submitted. Both stores need Max's accounts.

## Status

| Item | Microsoft Store | Mac App Store |
| --- | --- | --- |
| Listing copy | Ready: `store-microsoft.md` | Ready: `store-mac-app-store.md` |
| Char limits | Pass (`python3 marketing/check_limits.py`) | Pass |
| Screenshots | 6 at 1440x900 in `screenshots/microsoft-store/` | 6 at 1280x800 in `screenshots/mac-app-store/` |
| App icon | `design/brand/windows/icon-256.png`, store logo from `design/brand/icon/paper-icon-1024.png` | `macos/Runner/Assets.xcassets/AppIcon.appiconset` (1024 in `design/brand/macos/`) |
| Store package | Missing. No MSIX config yet. CI builds an unsigned Inno Setup `.exe` | Missing. CI builds an unsigned arm64 debug DMG. No signed release build |
| Developer account | Needed (Partner Center) | Needed (Apple Developer Program) |
| Privacy policy URL | Needed | Needed |
| Support URL | paper.college, confirm a support page exists | Same. Apple rejects a dead support URL |

Open **[VERIFY]** items in the copy are listed in `README.md`. Resolve them before submitting.

## Microsoft Store (Partner Center, MSIX)

MSIX is the recommended route. The Store signs the package, so no code-signing certificate is needed. The current Inno Setup installer could go in as a Win32 app instead, but that path needs a signed installer hosted on an HTTPS URL with a silent install switch.

1. Sign in to Partner Center (partner.microsoft.com/dashboard) with a developer account. A one-time individual or company fee applies.
2. Apps and games, New product, MSIX or PWA app. Reserve the name `Paper: Research Paper Reader` (fallback: `Paper - Read Research Papers` if taken).
3. Open Product management, Product identity. Copy `Package/Identity/Name`, `Package/Identity/Publisher` and `Package/Properties/PublisherDisplayName`.
4. In the repo, add the `msix` dev dependency and an `msix_config` block to `pubspec.yaml`:
   - `display_name: Paper`, `identity_name`, `publisher`, `publisher_display_name` from step 3.
   - `msix_version: 1.0.0.0` (fourth segment must be 0 for the Store).
   - `logo_path: design/brand/icon/paper-icon-1024.png`.
   - `capabilities: internetClient`.
   - `protocol_activation: paper` and `store: true`.
5. Build on Windows: `flutter build windows --release` with the same `--dart-define` values CI uses (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `PAPER_API_BASE_URL`), then `dart run msix:create`. The output is `build/windows/x64/runner/Release/paper.msix`.
6. Install the MSIX locally and test sign-in. The `paper://auth-callback` redirect must open the app. `lib/auth/windows_protocol_registration.dart` writes HKCU keys at runtime; inside MSIX those writes are virtualised, so the protocol only works if step 4 declares it.
7. Run the Windows App Certification Kit on the package.
8. In Partner Center, start a submission:
   - Pricing and availability: free, markets as you want.
   - Properties: category Education (subcategory per `store-microsoft.md`), privacy policy URL, website `https://paper.college`.
   - Age ratings: fill in the IARC questionnaire. No user-to-user content, no purchases.
   - Packages: upload `paper.msix`.
   - Store listings, English (United States): paste name, short description, description, features, search terms, captions and "What's new" from `store-microsoft.md`. Upload the 6 images from `screenshots/microsoft-store/` in file order. Store logo: 1:1, 300x300 or larger, from `paper-icon-1024.png`.
9. Submit. Certification takes up to a few business days.

Missing before step 8: the `msix_config` block, a release build, a privacy policy URL, a tested `paper://` redirect inside MSIX.

## Mac App Store (App Store Connect)

1. Join the Apple Developer Program (annual fee). Note the Team ID.
2. Certificates, IDs and Profiles: register the App ID `college.paper.app` (from `macos/Runner/Configs/AppInfo.xcconfig`). Create an "Apple Distribution" certificate and a "Mac Installer Distribution" certificate, or let Xcode manage them.
3. App Store Connect, Apps, New App: platform macOS, name `Paper: Research Paper Reader`, bundle ID `college.paper.app`, SKU of your choice, primary language English (U.S.).
4. Signing in Xcode: open `macos/Runner.xcworkspace`, target Runner, Signing and Capabilities. The Runner Release config already uses `CODE_SIGN_STYLE = Automatic` with no team set (`DEVELOPMENT_TEAM` is empty). Set the team and Xcode creates the profiles.
5. Sandbox: the Release target uses `macos/Runner/Release.entitlements`, which already has App Sandbox, outgoing network (`network.client`) and user-selected file read/write. That covers sign-in, sync, AI calls and opening PDFs. `DebugProfile.entitlements` adds `allow-jit` and `network.server`; those are for debug builds only and must not go to the Store.
6. Check before archiving:
   - Deployment target is macOS 12.0 (`MACOSX_DEPLOYMENT_TARGET`). The download page now says macOS 12 or later.
   - Build universal (arm64 and x86_64). CI builds debug arm64 only. A release archive from Xcode builds both by default; confirm with `lipo -info` on the binary.
   - The `paper://` URL scheme is in `Info.plist` (`CFBundleURLTypes`). Test the sign-in redirect in the signed, sandboxed build.
   - Add `ITSAppUsesNonExemptEncryption = NO` to `Info.plist` if the app uses only HTTPS. That skips the export compliance question on every upload.
   - Add `LSApplicationCategoryType = public.app-category.education`.
7. Build: `flutter build macos --release` with the CI `--dart-define` values. Then in Xcode, Product, Archive, Distribute App, App Store Connect, Upload.
8. In App Store Connect, on the version page:
   - Paste name, subtitle, promotional text, description, keywords and "What's new" from `store-mac-app-store.md`.
   - Upload the 6 images from `screenshots/mac-app-store/` (1280x800 is accepted).
   - Category Education, secondary Productivity. Support URL, marketing URL, privacy policy URL.
   - App Privacy: declare email address and user content (papers, highlights, notes) linked to the account, used for app functionality, not tracking.
   - Age rating questionnaire. Price: free.
   - App Review information: a working test account (email and password), so the reviewer can sign in. Explain that AI features need internet.
   - Pick the uploaded build and submit for review.

Review risks to settle before submitting:

- Guideline 4.8 (login services). Paper offers Google sign-in. Apple asks apps with third-party login to also offer a login option that limits data to name and email and lets users hide their email. Sign in with Apple meets it. Email and password may not count, since it sits beside Google. Decide whether to add Sign in with Apple.
- Guideline 5.1.1(v). Apps that let users create an account must let them delete it from inside the app. No in-app account deletion was found in `lib/`.
- Guideline 2.3.10. The Mac description avoids naming other platforms. Keep it that way in any edit.

Missing before step 7: Apple Developer membership, signing setup, the two `Info.plist` keys, a universal release build, a privacy policy URL, a reviewer test account, and decisions on Sign in with Apple and account deletion.
