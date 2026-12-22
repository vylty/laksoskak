# Rules from the owner

Read NOTES.md, README.md and INTEGRATION.md before working.

## Two repos
- "PRIVATE": this repo (to be renamed PRIVATE-sideinstaller-livecontainer). Work and notes live here.
- "PUBLIC": PUBLIC-SideInstaller-LiveContainer (public). Releases only.

## Releasing to PUBLIC
- Publish a cleaned copy of the ready version, never this repo's git history.
- Remove CLAUDE.md, NOTES.md, development notes, handoff files, diffs and any mention of the development process.
- Keep LICENSE files, SideInstaller/LICENSE.md and the credits (including "SideInstaller by FrizzleM" with a link).
- Source only. No built IPA unless the owner has FrizzleM's written permission (see NOTES.md, Licenses).
- Show the owner the file list and get a yes before pushing.

## Permission status
- 2026-12-21: the owner says FrizzleM said yes, so releases may include the built IPA. Keep proof of that permission. LiveContainer's AGPL still applies: publish the matching source and licenses with every IPA.
