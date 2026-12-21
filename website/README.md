# UniStay landing page

A story-driven marketing page for UniStay (English + Arabic/RTL). Plain HTML, CSS and JavaScript: **no build step, no dependencies, nothing to install.**

The page walks a student through the story: arriving in Cairo, the chaos of the hunt, the calm path UniStay makes, the landlord's side (an interactive dollhouse), an early-access wishlist, the Android APK and two store-badge mockups. Characters are hand-built SVG (see `js/characters.js`): they blink, breathe, follow the pointer with their eyes, walk with the scroll, and react to taps. The scenery reuses the app's pale campus-skyline style and the real brand colours from `packages/unistay_design_system`.

## Run it locally

Any static server works. It must be served over http (the page reads `config.json`), so opening `index.html` by double-click will use defaults only.

```powershell
cd website
python -m http.server 8080
# then open http://localhost:8080
```

or `npx serve website`, or the VS Code "Live Server" extension.

Handy preview switches: `?rm=1` forces the reduced-motion layout (the OS setting `prefers-reduced-motion` does the same automatically).

## Configure it: `config.json`

Everything you are expected to change lives in [`config.json`](config.json). Never put secrets in it: the file is public.

### Wishlist endpoint

```json
"wishlist": { "endpoint": "https://your-form-service.example/f/abc123" }
```

The form sends a JSON `POST` to that URL: `{ name, email, role, university, lang, source }`, with `Accept: application/json`. That fits a form service (Formspree, Basin, Getform, ...) or the future UniStay API route. Success is any 2xx response.

While `endpoint` is empty the form validates, then tells the visitor that sign-up is **not live yet** and that nothing was saved. Nothing is stored or sent. Protection built in: a hidden honeypot field, a "filled in too fast" check, at most 3 sends per page load and one per minute (it keeps only a timestamp in `localStorage` for that). If you use your own API, add server-side rate limiting and CORS for your site origin as well; client checks only stop honest mistakes.

### APK

1. Build it from the Flutter app you want to ship (from the repo root):
   ```powershell
   cd apps/student_mobile
   flutter build apk --release
   ```
   The file is `build/app/outputs/flutter-apk/app-release.apk` (use `--split-per-abi` for smaller per-CPU files). Sign it with your own release keystore; do not ship a debug-signed build. The landlord app (`apps/landlord_mobile`) builds the same way.
2. Copy it to `website/downloads/unistay.apk` (or any path, then change `apk.path`).
3. Set `"available": true`, and fill `version`, `sizeMb` and optionally `sha256` (`Get-FileHash downloads/unistay.apk -Algorithm SHA256`).

The page also does a `HEAD` request on the file and keeps the button disabled ("APK coming soon") if it is not really being served. The repo does **not** contain an APK. `downloads/*.apk` is ignored by git on purpose; upload it to the host, not the repo.

### Store badges

`stores.googlePlayUrl` and `stores.appStoreUrl` are empty, so both badges are drawn as clearly stamped **Mockup / coming soon** illustrations (they are our own simple drawings, not the official badge artwork). Put the real listing URL in and the badge becomes a live link and loses the stamp. Once the apps are published, swap in the stores' official badge artwork according to their brand guidelines.

### Footer links

`links.privacy`, `links.terms`, `links.contact` (use `mailto:` for contact). Empty means a greyed placeholder.

## Story structure (what each scroll scene is for)

The page serves one message: **find a safe room near campus, fast.**

1. **Arrive**: the student reaches Cairo (tap him; tap him six times for a surprise).
2. **The hunt**: sticky-note chaos of groups and brokers, ending with "There has to be a better way."
3. **The path**: five steps (search near campus, ask for a visit, chat, request move-in, leave a review) with the student walking the route and ending on "Near campus. Visited. Reviewed. Yours." On screens 1180px wide and up, real app screens in a phone frame change with each step.
4. **Safety**: who is renting (national ID and proof of right to rent, reviewed by an admin), a price guide you can drag (rent against the typical rent of similar listings, with example figures), the chat cash warning with block and report, and reviews only from real visits.
5. **My Room**: a playable demo of the app's roommate home (see below).
6. **Landlords**: an interactive dollhouse (open/close rooms, boost the listing).
7. **Join**: the wishlist, then the APK and the store mockups.

Between the path and Safety, **Find it faster** shows the app's recommendations, campus map and saved/compare screens.

A small pill at the bottom ("3 / 7 · The path") shows the chapter while you scroll, then fades so it does not cover content. Nour's face follows the story: dizzy and worried in the hunt, relieved and happy at the end of the path.

**Before launch:** the safety copy describes verification as required. In the app it is a switch (`config/verification`, `enforced`) that is off until an administrator turns it on. Turn it on, or soften the copy. The download heading changes to "Try it before the stores" by itself once the APK is being served.

All numbers stay Latin (0-9) in Arabic too, by design.

### My Room demo

`js/room.js` + `css/room.css` port the app's roommate home to the browser: tap the floor to walk, set your status, use the shared fridge, pin and finish tasks for points, and raise the "Someone took my food!" alarm. The roommates are simulated. Everything stays in memory: nothing is saved or sent, and no backend is called.

Your status follows what you are doing on screen (at the fridge, on the task board, playing a game, doing a task), shown on your name plate and at the top of the panel; each roommate has a small activity sign overhead.

**Games** (`js/room-games.js`), opened from the chess table or the "Games table" card: chess against a simple computer opponent (castling, en passant, promotion to queen, checkmate and draws), tic-tac-toe, a food memory game, and "Find the imposter", a three-suspect logic puzzle in which only the culprit lies. These games exist only on the website; the app has no table games yet. On phones the room section uses narrower side padding so chess squares stay large enough to tap (39px at 360px wide).

It is a demo, not the app: the floor plan, routes and task points follow `apps/student_mobile/lib/home_game` and `functions/lib/chore-board.js`, but the food alarm opens the imposter puzzle instead of the app's roommate vote, and finished tasks are confirmed automatically.

The pixel drawings and the app's wording live in `js/room-data.js`, generated from the app sources. After they change, run this in the main UniStay repo:

```powershell
python website/tools/make-room-data.py
```

### Real app screens (`assets/screens/`)

`search.webp`, `details.webp`, `chat.webp`, `profile.webp`, `recommend.webp`, `map.webp` and `saved.webp` are resized copies of `docs/screenshots/05, 06, 09, 10, 04, 07, 08` from the main UniStay repo, and show **demo data** (demo names, stock room photos). Before launch, confirm you may publish the stock photos in them, or retake the screenshots with your own images. To regenerate after the app changes:

```powershell
pip install pillow
python -c "from PIL import Image; [Image.open(f'docs/screenshots/{n}.png').convert('RGB').resize((390,844)).save(f'website/assets/screens/{o}.webp','WEBP',quality=78) for o,n in [('search','05-search'),('details','06-property-details'),('chat','09-chat'),('profile','10-profile'),('recommend','04-home-recommendations'),('map','07-campus-map'),('saved','08-saved')]]"
```

## Going live checklist

1. **Wishlist**: create a free form at Formspree (or Basin/Getform), allow your site's domain, paste its URL into `wishlist.endpoint`. Test one real sign-up. Until then the form politely says sign-up isn't open and saves nothing.
2. **Policies**: `privacy.html` and `terms.html` are plain-language drafts (EN/AR) that match what the site actually does. Have them reviewed (ideally by someone who knows Egyptian data-protection rules) before launch, and update them if you add analytics or a different form service.
3. **Contact**: no public address is set yet. When you have a project mailbox, add it to the *Contact* section of `privacy.html` (both languages) and set `links.contact` to `mailto:...`.
4. **APK**: see above; the button stays "coming soon" until `available` is true and the file is served. Prefer GitHub Releases or your own host for the file and put its URL in `apk.path` (full https URL works).
5. **Store badges**: stay mockups until `stores.*Url` are filled.
6. **Headers**: `_headers` (Cloudflare Pages/Netlify format) sets a strict Content-Security-Policy and APK download headers. With Caddy add equivalent `header` lines.
7. Optional: add a canonical URL and a 1200x630 share image (`og:image`) once the domain exists.

## Copy and languages

English text sits in `index.html`; the Arabic translation and the runtime strings (speech bubbles, form messages) are in `js/i18n.js`. The switch remembers the choice and flips the page to RTL. Please have a native Arabic speaker read the translation before launch; it is written in a light Egyptian-friendly tone.

All numbers in the page (EGP rents, the example house) are illustrative, and the page says so. There are no user counts, ratings or testimonials.

## Host it for free later (not deployed from here)

- **Cloudflare Pages**: create a project from the repo, set the *build command* empty and the *output directory* `website`. Add the domain in Pages settings.
- **The Oracle server with Caddy**: copy `website/` to e.g. `/srv/unistay-site` and add
  ```
  unistay.example {
      root * /srv/unistay-site
      file_server
      encode gzip
  }
  ```
- Either way, put the APK on the host (not in git) and serve it with `Content-Type: application/vnd.android.package-archive`.

## Files

```
index.html          page structure and English copy
config.json         endpoint, APK, store links, footer links
css/style.css       layout, scenes, form
css/characters.css  character rig and animations
js/characters.js    SVG character builder, pointer-following eyes
js/i18n.js          Arabic copy and runtime strings, language switch
js/main.js          scroll story, dollhouse, form, config
assets/logo.svg     the UniStay mark (from the design-system painter paths)
assets/screens/     app screenshots shown in the phone frame
js/room.js, js/room-data.js, css/room.css   the My Room demo
js/room-games.js                           chess, tic-tac-toe, memory, imposter
js/safety.js, css/safety.css               Find it faster and Safety sections
tools/make-room-data.py                    regenerates js/room-data.js from the app
downloads/          drop unistay.apk here (not committed)
privacy.html, terms.html, css/policy.css, js/policy.js   policy pages (EN/AR)
_headers, robots.txt                      host config (CSP, APK headers)
```

## Accessibility notes

Semantic landmarks and headings, skip link, visible focus rings, every interactive scene element is a real button, status messages use `aria-live`, scenery is `aria-hidden`, and `prefers-reduced-motion` switches to a calm static layout (stacked chapters, finished path, no looping animation).
