# SyncWatch website

The website of [SyncWatch](https://github.com/ramdn99/syncwatch), a Windows app for watching a
video together in sync, each person from their own copy.

A plain static site: HTML, one stylesheet, a few lines of JavaScript (copy buttons). No
framework, no build step, no tracking, no cookies, no requests to other servers. Fonts are
self-hosted.

## Preview locally

You need Node.js 18 or newer.

```
node scripts/serve.mjs
```

Then open http://localhost:4173. Any other static server works too; the site uses relative
links, except `404.html`.

## Deploy

The folder deploys to Vercel as it is: import the repository, framework preset **Other**, no
build command, output directory `.` (the root). No `vercel.json` is needed. Vercel serves
`404.html` for unknown paths and compresses the files.

## Layout

| Path | What |
|---|---|
| `index.html` | Home: features, how it works, privacy, screenshots, limitations, FAQ, download |
| `donate.html` | Donate (InstaPay, Vodafone Cash) |
| `404.html` | Not found |
| `css/site.css` | All styles. Colours are the app's theme tokens (`apps/desktop/src/theme/tokens.ts`) |
| `js/site.js` | Copy buttons |
| `assets/icon.svg` | The app's mark, copied unchanged from `assets/branding/icon.svg` |
| `assets/fonts/` | Space Grotesk (Medium, Bold) and Inter (variable), subset to Latin |
| `assets/licences/` | The SIL OFL 1.1 texts of both fonts |
| `assets/shots/` | The optimised screenshots (AVIF, WebP, PNG; 1600 and 800 px wide) |
| `screenshots/raw/` | Raw window captures (git-ignored) |
| `scripts/` | Capture, image build, secret scan, local server, git hooks |

## Screenshots

The eight figures come from three copies of the app on one PC: Karim hosts, Mona is a co-host,
Salma is a member. The video is never named, credited or linked on the site:
- capture from a copy with a neutral name (for example `episode-01.mkv`), kept outside this
  repo, so no title shows in the window, the media name or the chat;
- pick ordinary scenes, with no credits, title cards, logos or watermarks, and no subtitle on
  screen;
- check the track titles and chapter names first, for example with ffprobe.

1. Capture (about a minute; it launches windows, so run it at an agreed time):

   ```
   pwsh -NoProfile -File scripts/capture.ps1 -Video <neutral copy> -Subtitle <an .srt for it> -Build
   ```

   - It uses the app repo's `scripts/dev/release-pair.ps1` (default `D:\dev\syncwatch`) for three
     portable test builds.
   - It drives them through each window's WebView2 DevTools port (`scripts/cdp.mjs`): no mouse,
     no keyboard, no file dialogs.
   - It captures only the SyncWatch windows by handle.
   - It stops and deletes every instance at the end.
   - Shot 8 runs one real connection test, which uses the Metered setup that release-pair copies
     in. The app shows the key as dots and no app name.
2. Check every raw image by eye: no real names, IP addresses, invite or reply text, Metered app
   name, keys, file paths, or anything that names the video.
3. Build the site images:

   ```
   pwsh -NoProfile -File scripts/build-images.ps1
   ```

   - The invisible window border is trimmed, so each figure is 1600x1037.
   - Metadata is stripped.
   - It also cuts six 1:1 details (`z-*.avif/webp/png`) for the feature callouts. Their regions
     are in the script, and the callout positions in `css/site.css` (`.zoom--<name>`): change
     both together.
   - Missing captures are skipped; `-Placeholders` writes plain stand-ins for them.

Only the eight figures go into the repo: never the video, frame dumps or raw captures
(`screenshots/raw` is git-ignored).

## Before every commit and push

```
git config core.hooksPath scripts/git-hooks
```

The hooks run `scripts/secret-scan.ps1`:
- the app's secret values, read from its git-ignored env files and never printed;
- the pinned gitleaks image (Docker);
- the site rules: no IP address, Metered hostname, Windows user path or e-mail address in any
  text file.

Images cannot be text-scanned, so check them by eye.

## Content rules

Every claim on the site comes from the app repo: the README, `docs/user-guide.md`,
`CHANGELOG.md`, `docs/release-notes/<version>.md` and the ADRs. When a new version ships,
update the version, MSI size and SHA-256 (from the release's `SHA256SUMS`) in `index.html`,
re-check every claim and the limitations list against the new release notes, and capture the
screenshots again.

## Licences

- The fonts are under the SIL Open Font License 1.1 (`assets/licences/`).
- The SyncWatch mark belongs to the SyncWatch project.
- SyncWatch itself is GPL-3.0.
