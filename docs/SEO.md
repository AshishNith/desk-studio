# Search engine optimization (SEO)

What is already done on the website, and what only you can do. Nobody can promise a ranking: Google decides. These steps remove the obstacles and give the site the best chance.

## Done in the code

- A keyword-focused title and description on every page (kept under 60 and 160 characters), canonical URLs, Open Graph and Twitter tags.
- Structured data (JSON-LD): `SoftwareApplication`, `WebSite`, `FAQPage`, `BreadcrumbList`.
- `robots.txt`, `sitemap.xml` (list every new page in it), `llms.txt`.
- Five guide pages, each aimed at one real search: `windows-11-customization`, `windows-11-live-wallpaper`, `windows-11-transparent-taskbar`, `dynamic-island-windows`, `rainmeter-alternative`. Every claim about another tool is limited to what its own project says.
- Internal links between all pages, descriptive alt text, no render-blocking scripts or fonts, a small page weight.
- GitHub repository description, website link and topics set, so the repository can rank too.

## Known limit of the free address

The site lives under `/desk-studio/` on `ashishnith.github.io`. Search engines read `robots.txt` only at the root of a host, so the `robots.txt` in `site/` is not read (a missing file means "crawl everything", which is fine). Submit the sitemap by hand in Search Console and Bing instead of relying on the `Sitemap:` line. A custom domain removes this limit and is the best long-term step.

## Keyword map

| Page | Main search |
|---|---|
| Home | windows 11 customizer, windows customization app |
| windows-11-customization | windows 11 customization software |
| windows-11-live-wallpaper | live wallpaper windows 11 free |
| windows-11-transparent-taskbar | transparent taskbar windows 11 |
| dynamic-island-windows | dynamic island for windows 11 |
| rainmeter-alternative | rainmeter alternative windows 11 |

## You need to do (accounts and approvals)

1. **Google Search Console.** Done 2026-12-06: property `https://ashishnith.github.io/desk-studio/` (URL prefix) verified with the HTML file `site/google4a45e9e7155437d3.html` (do not delete it), `sitemap.xml` submitted, indexing requested for the home page, the five guides and `safe.html`. Check back in a few days: Pages > "Why pages aren't indexed", and Performance after 2 to 4 weeks. No Google Analytics on purpose: the site promises no trackers, and Search Console already shows searches, clicks and indexing.
2. **Bing Webmaster Tools.** Import from Search Console, then submit the sitemap. Bing feeds Copilot and several other engines.
3. **Links from real places** (the biggest factor for a new site; each should be a real, useful post or listing, not spam):
   - AlternativeTo (list Desk Studio as an alternative to Rainmeter and TranslucentTB), SourceForge, Softpedia and similar directories.
   - winget and Scoop: a package makes the app installable with one command and creates trusted links. winget manifests for 1.0.1 are ready in `docs/winget/`; see `LAUNCH-POSTS.md` for the steps. Ready-to-paste AlternativeTo and Reddit texts are in `LAUNCH-POSTS.md` too.
   - Product Hunt and a "Show HN" post once the beta is stable.
   - Reddit, in the communities where people already ask for this (r/Windows11, r/desktops, r/Rainmeter, r/WindowsCustomization). Follow each community's self-promotion rules and say that you made it.
   - A short demo video on YouTube with the site link in the description (live wallpaper and the Dynamic Island are very visual).
4. **A custom domain** (for example `deskstudio.app`) gives a name people can remember and search for. If you buy one, update the `canonical` and `og:` tags, `sitemap.xml`, `robots.txt`, `llms.txt`, the JSON-LD and `404.html`, and add a `CNAME` file. Do not move it later without redirects.
5. **Code signing** (see CODE_SIGNING_POLICY.md). Browser and antivirus warnings hurt downloads and can hurt reputation signals.

## Keep it going

- The guide pages are short (300 to 550 words). Add real detail where readers ask for it (screenshots, steps, a comparison once there are measured numbers) before adding more pages.
- Add a new guide page only when there is a real question to answer. Thin or copied pages hurt.
- When the app changes, update the pages, `softwareVersion` in the JSON-LD and the `lastmod` dates in `sitemap.xml`.
- Check Search Console after 2 to 4 weeks: which searches show the site, which pages are indexed, and what to write next.
