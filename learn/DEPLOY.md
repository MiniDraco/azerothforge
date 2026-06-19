# Deploying the course to `course.cheekybugger.net`

The course is **100% static** — HTML, CSS, JS, Markdown, SVG, and vendored JS libs. No build step, no
server-side code, no database. Any static web host works. Pick the path that matches how you run
cheekybugger.net.

> **Quick local check first:** double-click `serve.bat` (or `python -m http.server 8080`) and open
> http://localhost:8080 — if the landing page and lessons load locally, they'll load anywhere.

---

## Option A — Upload to your existing web host (simplest)

You already run `cheekybugger.net`, so you almost certainly have a control panel or SFTP.

1. In your DNS, add a subdomain `course` → an `A`/`CNAME` record pointing at the same server as your site.
2. Create a docroot for it (e.g. `/var/www/course.cheekybugger.net/` or a cPanel "subdomain folder").
3. Upload the **entire contents of this `course/` folder** into that docroot (so `index.html` sits at the
   docroot root, with `assets/`, `files/`, `lessons/`, `vendor/` beside it).
4. Visit `https://course.cheekybugger.net`. Done.

Use the ready-made `course-deploy.zip` (in the ModKit root) — just extract it into the docroot.

---

## Option B — nginx

```nginx
server {
    listen 80;
    listen 443 ssl;
    server_name course.cheekybugger.net;

    # ssl_certificate ...; ssl_certificate_key ...;   # e.g. certbot --nginx -d course.cheekybugger.net

    root /var/www/course.cheekybugger.net;
    index index.html;

    # Serve .md files as UTF-8 text so the in-page fetch() reads them correctly
    types { text/markdown md; image/svg+xml svg; }
    default_type application/octet-stream;

    location / { try_files $uri $uri/ /index.html; }

    # Long cache for the vendored libs + assets; lessons stay fresh (the app fetches with no-cache anyway)
    location ~* \.(js|css|svg)$ { expires 7d; }
}
```

Reload: `sudo nginx -t && sudo systemctl reload nginx`. Get HTTPS with
`sudo certbot --nginx -d course.cheekybugger.net`.

---

## Option C — Apache

Point a `<VirtualHost>` `DocumentRoot` at the uploaded folder. Add to that vhost (or an `.htaccess` in the
docroot):

```apache
AddType text/markdown .md
AddType image/svg+xml .svg
DirectoryIndex index.html
```

Enable SSL with `certbot --apache -d course.cheekybugger.net`.

---

## Option D — GitHub Pages (free hosting)

> ⚠️ This makes the course **public on github.com**. Fine for a tutorial site, but it is public source.
> If you'd rather keep it private, use Option A/B/C on your own host.

1. Put the contents of `course/` at the root of a repo (or in `/docs` on `main`).
2. The included **`.nojekyll`** file tells Pages to serve every file as-is (no Jekyll processing).
3. Repo **Settings → Pages →** Source = your branch, folder = root (or `/docs`).
4. For the custom domain: set **Custom domain** to `course.cheekybugger.net` and add a DNS `CNAME`
   `course` → `<youruser>.github.io`. Pages writes a `CNAME` file and provisions HTTPS.

A ready GitHub Actions workflow is in the ModKit root at `deploy-course.gh-actions.yml` — drop it into
`.github/workflows/` if you want auto-deploy on every push.

---

## Notes & gotchas

- **`.md` content type:** the app loads lessons with `fetch('lessons/xx.md')`. Almost every host serves
  `.md` fine; the nginx/Apache snippets above set the type explicitly just in case.
- **No trailing-slash rewrites needed** — it's a single-page app using `#hash` routes, so deep links like
  `https://course.cheekybugger.net/#33-security` work without server rewrites.
- **Progress** is stored in the visitor's `localStorage` (per-browser) — nothing to host or back up.
- **Updating content:** re-upload changed files in `lessons/`, `assets/`, or `files/`. The app fetches
  lessons with `cache: 'no-cache'`, so edits show on refresh.
- **Linking from your main site / launcher:** point a "Modding Course" button at
  `https://course.cheekybugger.net`. You can also deep-link a specific lesson, e.g. `…/#01-engine`.
