# Briff Jason repository instructions

## Match verification to the change

Do not run the full test suite for a cosmetic-only edit. Pick the lightest
verification that can catch a regression. **Do not run the UI test suite unless
we are deploying, or the user explicitly asks for it.** The UI test target is
slow; an ordinary Release build is not by itself a deployment.

- **Copy, font, color, spacing or small icon polish:** no `make test` run and no
  Release rebuild unless the user asks. Use a lightweight compile/build check
  when useful and inspect the affected view or screenshot.
- **Confined logic change:** run only the narrowest relevant unit test.
- **Shared behavior, model, persistence, preview runtime, window lifecycle or
  cross-component changes:** run the relevant unit test target.
- **UI tests:** skip them during routine development. Run
  `make ui-test` / `BriffJasonUITests` only when actually deploying or when
  the user explicitly requests them. Use `make unit-test` for ordinary logic
  verification; `make test` includes the slow UI suite.
- **Release packaging:** rebuild `build/Briff Jason.app` and its zip only when the
  user asks for a build/distributable or when preparing a release.

Be explicit about which verification ran; do not imply a changed view was
inspected in a built app when only the source was checked.
