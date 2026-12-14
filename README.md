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
Salma is a member. The video must be a Blender Foundation open film (CC BY), never anything
else, and it is credited in `index.html` (`#film-credit`).

1. Capture, in an agreed time for mouse and keyboard input (it prints each step and waits):

   ```
   pwsh -NoProfile -File scripts/capture.ps1 -Film <path to the Blender film> -Build
   ```

   It uses the app repo's `scripts/dev/release-pair.ps1` (default `D:\dev\syncwatch`), captures
   only the SyncWatch windows by handle, and stops and deletes every instance at the end.
2. Check every raw image by eye: no real names, IP addresses, invite or reply text, Metered app
   name, keys, or file paths.
3. Build the site images:

   ```
   pwsh -NoProfile -File scripts/build-images.ps1
   ```

   Metadata is stripped. Missing captures are skipped. `-Placeholders` writes plain stand-ins
   for missing figures, so the page never points at a missing file.

Until the first capture run, `assets/shots` holds those placeholders.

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
