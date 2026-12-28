# Luciani Global website

Read this first in every session.

## What this is
The website of Luciani Global Limited, the Hong Kong group that holds Luciani Unlimited, Missing Shift Media and Arcanum.

Live at https://lucianiglobal.com

## How publishing works
* Everything the public sees is in the `site/` folder. Nothing outside `site/` is served.
* Commit and push to `main`. The Hetzner server (project "Luciani Global") pulls from GitHub every two minutes, so a push is live within two minutes. No build step, no deploy command.
* Publish changes yourself (commit and push) once Elyes approves them. Do not ask him to run git.
* `luciani-global-setup.sh` is the one time server setup (Caddy, automatic HTTPS, the two minute update timer). Only needed for a new server.

## Files
* `site/index.html` is the whole site: the scroll animation from the wordmark into the Earthrise, the group, the three houses, the structure, principles, the founder and correspondence. The engraved globe is drawn live from map data inside the page.
* `site/assets/` holds the house logos and Elyes's portrait.
* `site/og.jpg` is the link preview image. `site/favicon.png`, `apple-touch-icon.png` and `icon-512.png` are the engraved globe.
* `site/404.html` is the page for wrong addresses.

## Brand rules
* Colour: very deep burgundy ombré with champagne. Never the Luciani Unlimited brown and gold as the group colour.
* Logo: the engraved globe over Europe as the O of LUCIANI GLOBAL.
* Font: Montserrat everywhere, numbers included.
* Names: Missing Shift Media (in full, described as automotive media). Arcanum is an independent house of the group, not under Luciani Unlimited.
* The founder photo is the white tuxedo portrait.
* Tone: posh, measured, never salesy.

## Writing rules for every word of copy
* No hyphens and no dashes of any kind.
* No semicolons.
* Never write "Ultra High Net Worth Individuals and their families". The clientele is "an ultra high end clientele".
* No "Incorporated in Hong Kong, founded by Elyes Luciani" line and no facts strip.
