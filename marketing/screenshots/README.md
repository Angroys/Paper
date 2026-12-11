# Store screenshots

Paper is listed on the Microsoft Store and the Mac App Store. It is not on Google Play.

## Source

Every image here is a resized copy of a real app render from `design/web-parity/app/*.1280x800.png`. The opt-in harness `test/screenshots/parity_screenshots_test.dart` renders the real Flutter widgets with real fonts and fake library data. Nothing is drawn by hand.

The PDF page in the reader shots is a fixture (`test/screenshots/fixtures/pdf_page_placeholder.png`): page 1 of an arXiv paper by other authors (Samuel et al., "Lightning-Fast Image Inversion and Editing..."). Check its licence before publishing, or re-render with a paper you have rights to show.

## Required sizes

| Store | Accepted sizes | Count | Used here |
| --- | --- | --- | --- |
| Microsoft Store (desktop) | 1366x768 or larger, PNG, under 50 MB, landscape or portrait | 1 required, up to 10 | 1440x900 (16:10), upscaled 1.125x from 1280x800 |
| Mac App Store | 1280x800, 1440x900, 2560x1600 or 2880x1800, 16:10 | 1 required, up to 10 | 1280x800, the native render |

Checklist:

- [x] Microsoft Store: 6 shots at 1440x900 in `microsoft-store/`.
- [x] Mac App Store: 6 shots at 1280x800 in `mac-app-store/`.
- [ ] Retina set for Mac (2560x1600 or 2880x1800). Add that size to `_sizes` in the harness and re-render; upscaling 1280x800 would look soft. `store-mac-app-store.md` assumes 2880x1800 for caption overlays.
- [ ] Native 1366x768+ render for Windows, to avoid the slight upscale blur.
- [ ] Shots for the captions that have no screen yet: citation popover, keyboard shortcuts, sync across devices.
- [ ] Optional: real window chrome. The harness renders the app body only, with no OS title bar.

## Shot order and caption

Captions come from `../store-microsoft.md` and `../store-mac-app-store.md`.

| File | Source render | Microsoft caption | Mac caption |
| --- | --- | --- | --- |
| `01-reader.png` | `reader.panel-hidden` | Long research PDFs that scroll and zoom smoothly | Long PDFs that scroll smoothly |
| `02-highlight.png` | `reader.selection-popover` | Highlight sentences, terms, and whole figures | Highlight text, terms, and figures |
| `03-notes-split.png` | `reader.panel-notes` | Notes, glossary, or an explanation beside the page in split view | Notes beside the page in split view |
| `04-explanation.png` | `reader-android.term-click-focus-lock` | Plain-English explanations of confusing terms, right where you read | Plain-English explanations, in place |
| `05-library-offline.png` | `library` | Read and take notes offline, then sync when you reconnect | Read and take notes offline |
| `06-glossary.png` | `glossary.entry-expanded` | (no caption yet) | (no caption yet) |

`04-explanation.png` comes from the render named `reader-android`. It shows the term popover in the shared reader layout, with no Android-only chrome. Check that a desktop click opens the same popover before you use it.

Regenerate:

```bash
flutter test --tags screenshots --dart-define=PAPER_SCREENSHOTS=true test/screenshots
```

Then rerun the resize step (Pillow, Lanczos) into the two folders.
