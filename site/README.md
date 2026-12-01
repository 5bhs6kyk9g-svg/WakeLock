# WakeLock public pages

These are static HTML pages for the App Store **Privacy Policy URL** and **Support URL**. They have no dependencies and no tracking. They are separate from MUSCL / getmuscl.com.

1. Replace `{{DATE}}` and `{{SUPPORT_EMAIL}}` in both files. Use a WakeLock or IKARUS address, not MUSCL's.
2. Upload the `wakelock/` folder to the IKARUS domain so these URLs work:
   - `https://{{IKARUS_DOMAIN}}/wakelock/privacy.html` (or `/wakelock/privacy` if the host serves clean URLs)
   - `https://{{IKARUS_DOMAIN}}/wakelock/support.html`
3. Put the same URLs in App Store Connect and in `docs/APP_REVIEW_SUBMISSION.md`.

Hosting options that won't touch MUSCL's site:
- a separate project on the same host as the IKARUS domain
- GitHub Pages from this repo (`site/` folder) with a custom domain
- Netlify or Vercel drag-and-drop
