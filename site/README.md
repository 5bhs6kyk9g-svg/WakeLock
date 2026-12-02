# WakeLock public pages (ikarus.online)

These are static pages for the App Store **Privacy Policy URL**, **Support URL** and **Marketing URL**. They have no dependencies, no tracking and no cookies. **Not deployed:** deploy only after the owner approves.

| Page | URL | File |
|---|---|---|
| Marketing | https://ikarus.online/wakelock/ | `wakelock/index.html` |
| Privacy Policy | https://ikarus.online/wakelock/privacy/ | `wakelock/privacy/index.html` |
| Support | https://ikarus.online/wakelock/support/ | `wakelock/support/index.html` |

The app's in-app links (`AppLinks` in `WakeLock/Views/DesignSystem.swift`) already point to the privacy and support URLs.

## Deploy (after approval)
1. Upload only the `wakelock/` folder to the web root of ikarus.online, so it becomes `/wakelock/`. Don't touch any other path, site or MUSCL page. Each page is an `index.html` inside its own folder, so the trailing-slash URLs work on any static host.
2. Create the mailbox **wakelock@ikarus.online**, or change it in both pages to an address that exists.
3. Open the three URLs in a browser, then from the app (Settings › Help).
