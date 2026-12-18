# Team Support

Team Support is M Mobile Lab Limited's remote support app. It is a modified
version of [RustDesk](https://github.com/rustdesk/rustdesk), licensed under the
GNU Affero General Public License v3.0 (see `LICENCE`). The full source of this
modified version is published in this repository, as the licence requires.

## Changes from RustDesk

| Change | Where |
| --- | --- |
| App name `TeamSupport` (links open as `teamsupport://<ID>`) | `apply_team_support_branding()` in `src/common.rs` |
| MML's ID/relay server and public key, fixed at build time | same function; values from the `TS_RENDEZVOUS_SERVER` and `TS_RS_PUB_KEY` repository secrets, passed in by `.github/workflows/flutter-build.yml` |
| Team Support icons (MML navy `#1A237E`, blue `#1E76BC`, orange `#E64A19`) | `res/`, `flutter/assets/icon.svg`, `flutter/windows/runner/resources/`, `flutter/android/.../mipmap-*`, iOS/macOS `AppIcon.appiconset` |

## Building

1. The server address and public key are set in the `env` block of
   `.github/workflows/flutter-build.yml` (`TS_RENDEZVOUS_SERVER`, `TS_RS_PUB_KEY`).
   They are public values: every client carries them. The server is MML's Oracle
   Always Free VM, created with `deploy/oci-setup.sh`.
2. Actions → **Flutter Nightly Build** → Run workflow.
3. Download the installers from the run's artifacts.

## Keeping up to date

Use **Sync fork** on GitHub, then run the build again. The branding is a small,
additive change, so upstream updates normally merge cleanly.

Support: support@mobile-lab.org · https://www.simpleaccessms.com/team-support
