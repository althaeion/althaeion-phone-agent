# Althaeion Agent — a fork of Poki

**Althaeion Agent is based on [Poki](https://github.com/JosssphZhou/poki) by Joseph Zhou and contributors.**
It keeps Poki's source code under the same license, **AGPL-3.0-only** (see `LICENSE`), with every copyright and license notice
Poki carries. It is not Poki and is not made or endorsed by the Poki project.

## What this fork changes (BRAND.md, « If you publish a fork »)

1. **Brand assets replaced.** Poki's app icon and every 2D picture of the Poki bear are replaced by the Althaeion mark (the
   four-point star), at the same sizes: `scripts/althaeion-rebrand-images.py`.
2. **Another name and our own identifiers.** Display name « Althaeion Agent »; bundle identifiers `app.althaeion.agent` (app
   group `group.app.althaeion.agent`); « Poki » in what a person reads becomes « Althaeion » (display calls and string catalogs
   only — code identifiers, URL schemes and protocol headers are code, not brand): `scripts/althaeion-rebrand-text.mjs`.
3. **The Althaeion look (24/12).** Poki's Liquid Glass surfaces are flat panels with a fine edge, the message field and the
   cards in a double frame (`Poki/App/Glass.swift`); the home page has the ribbon of Althaeion's phone page
   (`Poki/HomeRibbon.mp4`, `Poki/Chat/HomeBackdrop.swift`) and the other pages are plain and neutral (`Tint` in
   `Poki/App/Theme.swift`). Compiled and run on an iOS simulator by the workflow `althaeion-test-iphone.yml`.
4. **My computer (24/12).** `Poki/Althaeion/`: the page of the paired Althaeion computer in this app (QR code, pinned certificate, home
   network), with ring, notifications, camera and microphone, and, only after a yes given here, this screen and the photos on the
   computer. Our own code. Tested end to end on a simulator with a stand-in (`scripts/althaeion-mock-computer.mjs`).
5. **Notices kept.** `LICENSE`, `THIRD_PARTY_NOTICES.md` and the copyright lines are unchanged.

## Still to do before a build is distributed (needs a Mac)

- **The 3D bear — DONE (no code change needed).** The `.usdz` models (the bear, its expressions, its outfits) are Poki brand
  assets and are REMOVED from this fork. `BearModel.load()` throws when `PokiBear.usdz` is missing and sets `failed`, so
  `ModelBear` shows its 2D `flat` picture — already the Althaeion mark; outfits look their model up with `guard let`, so a
  missing one is skipped. To check on a Mac: build, open the home page, see the mark where the bear was.
- **AI model — kept as in Poki.** The agent uses the person's own model account (ChatGPT sign-in, an API key, or an
  OpenAI-compatible server), exactly like Poki. Althaeion's phone pairing is deliberately limited to the agent conversation
  (security decision of 24/10); exposing the computer's model to the phone would widen it, so it is NOT done here.
- **Install from Althaeion.** Poki Setup installs over USB with a free Apple account (re-signed every 7 days). The Althaeion
  desktop should run that flow from its phone page.
- **Source offer.** When a build is distributed, publish this fork's source (AGPL §6), like Althaeion's other AGPL tools.
