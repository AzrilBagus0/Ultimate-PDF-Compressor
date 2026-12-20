# GitHub replacement instructions

Use this ZIP as the complete project replacement for the previous UltimatePDFCompressor project.

## Add
- `app/src/main/java/com/azril/ultimatepdfcompressor/MainActivity.kt` (restored; missing from the previous Fixed-CI ZIP)
- `GITHUB-CHANGES.md`

## Replace
- `.github/workflows/android.yml`
- `scripts/build-qpdf-android-arm64.sh`
- `README.md`
- `app/build.gradle.kts`
- `app/src/main/AndroidManifest.xml`
- `app/src/main/assets/qpdf/README.txt`
- `build.gradle.kts`
- `gradle.properties`
- `settings.gradle.kts`
- `.gitignore`

## Delete
- If your repository has another old Android workflow file under `.github/workflows/`, remove or disable that duplicate so only one Android CI workflow runs.
- Do not delete the restored `MainActivity.kt`.
- Do not commit generated `.native-build/`, `.gradle/`, `build/`, or local SDK folders.

## Why
The uploaded log shows `android-actions/setup-android@v3` calling `sdkmanager tools`, which fails because that legacy package is no longer available. The replacement workflow removes that action and uses the runner's Android SDK plus explicit packages. The prior Fixed-CI ZIP also omitted `MainActivity.kt`; this version restores it. Native qpdf compilation still needs a successful GitHub Actions run to verify it.
