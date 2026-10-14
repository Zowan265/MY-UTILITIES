# Utilities MW — Frontend Hosting Package

## What to download

| File | What it is |
|------|------------|
| **`utilities-mw-frontend.zip`** | **Use this.** Full production frontend (React app). |
| `index.html` | Entry page only — **not enough on its own** (needs the `static/` JS and CSS folders from the zip). |

## Quick deploy

1. Unzip `utilities-mw-frontend.zip` on your web server.
2. Point the site root (or a vhost) at the unzipped folder.
3. Configure the server so **all routes** fall back to `index.html` (SPA).
4. Proxy **`/api/`** to your FastAPI backend (port 8001).

### Nginx example

```nginx
location / {
    root /var/www/utilities-mw;
    index index.html;
    try_files $uri $uri/ /index.html;
}

location /api/ {
    proxy_pass http://127.0.0.1:8001;
    proxy_set_header Host $host;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $scheme;
}
```

### Test locally

```bash
unzip utilities-mw-frontend.zip -d serve-test
cd serve-test
npx serve -s . -l 3000
```

Open http://localhost:3000 — the app will call the API at `http://localhost:8001` in dev preview mode.

## API URL

This build is configured for **https://utilities.mw**. When hosted on port **80** or **443** with `/api` on the **same domain**, the app automatically uses same-origin `/api` (no extra config).

If you host on a **different domain**, rebuild with:

```bash
cd frontend
REACT_APP_BACKEND_URL=https://your-domain.com npm run build
```

## Pages included

- Landing (`/welcome`)
- Login / Register / Forgot PIN
- Dashboard, buy tokens, history, profile
- Admin dashboard (admin users)
- QR codes, insights, subscriptions, monitoring, organizations, automation

## Offline UI demo (no backend)

For a static preview without the API, use the files in the repo `static/` folder (`index.html`, `login.html`, `register.html`, `dashboard.html`). Those are demo-only and do not process real payments.

## Contact

info.utilities.mw@gmail.com
