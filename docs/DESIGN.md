# WakeLock design review

**Figma file:** https://www.figma.com/design/kRpPfjkCd5cCK4gwg3o3wq
It sits in your Figma drafts. Move it into a "WakeLock" project yourself: the API can't create projects.

| Page | Link | Contents |
|---|---|---|
| 00 Read Me & Recommendation | [open](https://www.figma.com/design/kRpPfjkCd5cCK4gwg3o3wq?node-id=0-1) | Recommendation, index, open decisions |
| 01 Foundations | [open](https://www.figma.com/design/kRpPfjkCd5cCK4gwg3o3wq?node-id=2-2) | Principles, colour variables, SF Pro type ramp, spacing, radius, motion |
| 02 Components | [open](https://www.figma.com/design/kRpPfjkCd5cCK4gwg3o3wq?node-id=2-3) | Reusable component sets, 21 icons, iOS chrome |
| 03 Home Concepts | [open](https://www.figma.com/design/kRpPfjkCd5cCK4gwg3o3wq?node-id=2-4) | A Refined · B Monolith · C Performance · D Signature, with scorecards |
| 04 Prototype A (Signature) | [open](https://www.figma.com/design/kRpPfjkCd5cCK4gwg3o3wq?node-id=2-5) | 32 screens, flows Onboarding / Home / Morning |
| 05 Prototype B (Monolith) | [open](https://www.figma.com/design/kRpPfjkCd5cCK4gwg3o3wq?node-id=2-6) | 31 screens, same flows |
| 06 App Icon | [open](https://www.figma.com/design/kRpPfjkCd5cCK4gwg3o3wq?node-id=2-7) | 8 concepts, size tests, home-screen mockups, shortlist, identity |
| 07 App Store | [open](https://www.figma.com/design/kRpPfjkCd5cCK4gwg3o3wq?node-id=2-8) | Positioning, subtitles, copy, 7 screenshots (1320×2868) |

## Recommendation
**Direction D · Signature (Prototype A), with icon 04 · Wake W.**
- **The comb:** a row of ticks, one per silent pulse in the 30-minute sequence. It makes the product's invisible mechanism visible, and the same motif works across home, Watch, onboarding and marketing.
- **"Locked in":** this status answers the night-time question in brand voice. The technical proof (360/360) moves to a Readiness sheet one tap away.
- **Slide to wake:** the bottom of the screen stays quiet all day, then becomes the hero in the morning. A deliberate gesture is safer for a half-asleep user than a tap. An I'M UP text button stays for accessibility.
- **Scores:**
  - D Signature 17.5/20
  - B Monolith 16.5
  - A Refined 15
  - C Performance 13
- **Icon shortlist:**
  1. Wake W: cleanest at 40 px
  2. Comb: strongest brand tie, but needs a simplified version for small sizes
  3. Shackle Clock: safest, but generic

## Not done, or needs you
- **Approval gate:** no app UI has been changed. Implementation waits for your approval of a direction.
- **App Store screenshot 02:** it shows an illustrative Watch face, but WakeLock has no Watch app. Replace it with a real capture of the system alarm on the Watch before submission.
- **Prototype gestures:** slide and hold are simulated with taps and timed transitions.
- **Icon variants:** no iOS 26 dark, tinted or clear variants yet.

## Related docs
- [APP_REVIEW.md](APP_REVIEW.md): App Review risks and the pre-submission checklist
- [APP_STORE.md](APP_STORE.md): copy, keywords, screenshot plan and review notes
- `docs/ENGINEERING_AUDIT.md` on branch `audit/reliability`: 18 findings and 4 bug fixes. They are uncompiled, so run `swift test` and an Xcode build before merging.
