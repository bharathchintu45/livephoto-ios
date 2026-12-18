# LP Test: iPhone Phase 0 test app

A throwaway test app for LivePhoto Connect's iPhone version. It answers four questions on a real iPad before the real app is built (design: SaaS repo `docs/superpowers/specs/2026-12-08-iphone-camera-bridge-design.md`, Phase 0):

1. **FTP:** can the device run an FTP server a camera sends JPEGs to?
2. **Keep-alive:** does silent audio keep it receiving for 2 hours with the screen locked?
3. **Upload:** do background uploads to our presigned URLs finish while the app is suspended?
4. **USB:** what can a camera on a cable do through Apple's ImageCaptureCore?

Every test writes to one log (Log tab → Share log).

**This is not the product.** Phase 1 starts a fresh app project.

## Build

There is no Mac. GitHub Actions (`.github/workflows/build.yml`, macOS runner) generates the Xcode project with XcodeGen from `project.yml`, runs the unit tests on a simulator, and builds an unsigned `LivePhotoSpike.ipa`. Download it from the run's **Artifacts**, then install it with a free Apple ID as `docs/phase0-guide.md` describes.
