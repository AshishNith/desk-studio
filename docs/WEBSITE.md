# The website

The site lives in `site/` and is plain HTML, CSS and JavaScript: no build step, no libraries, no fonts or scripts from other servers, no cookies. Everything is served from that folder.

| File | What it is |
|---|---|
| `site/index.html` | The home page (hero, wallpaper and taskbar demos, features, safety, download, FAQ) |
| `site/safe.html` | "Is it safe?": everything the app does, how to check a download, privacy |
| `site/404.html` | Not-found page |
| `site/css/style.css`, `site/js/main.js` | All styling and the small demos (live clock, scene switcher, taskbar styler) |
| `site/img/` | Screenshots taken from the app itself, plus real CC0 photographs (credited in `docs/PHOTO-CREDITS.md`) as WebP. No AI-generated pictures. |
| `site/og.jpg`, icons | Share picture and favicons, drawn by `tools/make-site-assets.ps1` |

## Preview it on your PC

```powershell
python -m http.server 8123 --directory site --bind 127.0.0.1
```

Then open <http://127.0.0.1:8123/>. (Opening the files directly also works, but a server matches how the live site behaves.)

## Update the screenshots

The pictures are made by the app, so they never go out of date by hand. From a clean copy of the source (a folder with no `settings.json`, so no personal data is drawn):

1. Switch off the cards that show real information in the demo by creating a `settings.json` next to `desk-widgets.ps1`: `{"Enabled":{"Stats":false,"Storage":false,"TopProcs":false,"Volume":false}}`. Delete it afterwards.
2. Set `DESK_PREVIEW_WALLPAPER` to a photo (for example one of the CC0 photos in `site/img/`) so your own wallpaper is not drawn into the previews. The snapshot paints it behind the widgets with a soft shade for readability.
3. Run `desk-widgets.ps1 -Snapshot -SnapshotPath <folder>\shot.png`. It writes `shot.png` plus one `shot-dashboard-<Page>.png` per dashboard page. Scenes come from `desk-wallpaper.ps1 -Snapshot -Scene NightCamp|Flow [-Palette ...] -SnapshotPath ...` (1920x1080).
4. Convert to WebP into `site/img/` (for example with `ffmpeg -i in.png -c:v libwebp -quality 85 out.webp`) and look at every picture before committing: no real drive names, apps, names or paths.
5. `powershell -File tools\make-site-assets.ps1` redraws the share picture and the icons.

## Every release

- Check that the **Download** buttons still point at `https://github.com/AshishNith/desk-studio/releases/latest` and that the release exists.
- Update the version in the download section, in the hash example in `index.html` and `safe.html`, and in the FAQ if the facts changed (Windows versions, features).
- Update `docs/IS-IT-SAFE.md` and the table in `site/safe.html` together if what the app does changes. They should say the same thing.

## Going live (GitHub Pages, free)

1. Publish the release first, so the download button has something to download.
2. Repository **Settings > Pages > Build and deployment > Source: GitHub Actions**.
3. Repository **Settings > Secrets and variables > Actions > Variables**: add `SITE_LIVE` = `true`. Until then the `website` workflow does nothing on pushes (you can still run it by hand).
4. Push to `main`, or run the `website` workflow from the Actions tab. The site appears at `https://ashishnith.github.io/desk-studio/`.

The canonical and share-image addresses in the pages already use that address. If you later add your own domain, update the `canonical` and `og:` tags in both pages, the paths in `404.html` (they start with `/desk-studio/`) and add a `CNAME` file in `site/`.
