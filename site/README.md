# Dom site

The website at dom.solidvibes.dev: landing, privacy, support. Astro, built to plain files, with one small script that plays the two step-by-step sections.
`npm ci && npm run dev` to work on it; `npm run build` runs all checks (types, CSP, real-name check).

## Putting it live (Cloudflare dashboard, owner only)
Workers & Pages › Create › Import a repository › `solidvibes/dom`. Worker name `dom-site` (matches `wrangler.jsonc`).

| Setting | Value |
|---|---|
| Root directory | `site` |
| Build command | `npm ci && npm run build` |
| Deploy command | `npx wrangler deploy` |
| Output directory | `dist` (set in `wrangler.jsonc` as `assets.directory`; nothing to enter in the dashboard) |
| Production branch | `main` |
| Preview builds | on, default preview command |
| Build watch paths | `site/*` |

Live at https://dom.solidvibes.dev (custom domain on the Worker `dom-site`, set in `wrangler.jsonc`). The workers.dev address is off; branch builds still get preview addresses.
No secrets or account ID are in the repo. Only the owner pushes branches: the default build token can deploy any Worker in the account.
