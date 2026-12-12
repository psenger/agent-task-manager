# Sign and notarize Agent Task Manager for macOS

The direct-download release is `Agent-Task-Manager-<version>.dmg`. It contains `Agent Task Manager.app`, built from the **AgentTaskManager** Xcode scheme. Sign the app and the disk image with Developer ID Application, then notarize and staple the disk image.

Use Xcode 16 or later, an Apple Developer Program membership, and a **Developer ID Application** certificate with its private key in your Keychain. Agent Task Manager runs on macOS 14 (Sonoma) or later. Run the commands from the repository root in the same terminal session. [Apple’s notarization requirements](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)

## 1. Check your signing identity

Copy the fingerprint next to the **Developer ID Application** identity for your team. If it is missing, check that the certificate and its private key are available in Keychain. [Apple’s certificate instructions](https://developer.apple.com/help/account/certificates/create-developer-id-certificates)

```sh
security find-identity -v -p codesigning
identity="PASTE_DEVELOPER_ID_APPLICATION_FINGERPRINT"
```

## 2. Set up the notarization profile

Store and look up notarization credentials under the `agent-task-manager-notary` Keychain profile.

```sh
notary_profile="agent-task-manager-notary"
```

On first use, generate an app-specific password for your Apple Account. Replace the placeholders and enter the password when prompted. `notarytool` saves the profile in Keychain. [Apple’s app-specific password instructions](https://support.apple.com/en-us/102654)

```sh
xcrun notarytool store-credentials "$notary_profile" \
  --apple-id "YOUR_APPLE_ACCOUNT_EMAIL" \
  --team-id "YOUR_TEAM_ID"
```

Check that the profile can authenticate before building.

```sh
xcrun notarytool history --keychain-profile "$notary_profile" >/dev/null
```

## 3. Build the Release app

Set the release version (`MARKETING_VERSION`) and increment the build number (`CURRENT_PROJECT_VERSION`) on the **AgentTaskManager** app target. Keep the checked-in [Xcode project](../../AgentTaskManager.xcodeproj/project.pbxproj) and [XcodeGen spec](../../project.yml) in sync. Build from the commit you intend to distribute.

```sh
mkdir -p .build
release_dir="$(mktemp -d "$PWD/.build/agent-task-manager-release.XXXXXX")"

xcodebuild -project AgentTaskManager.xcodeproj \
  -scheme AgentTaskManager \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -derivedDataPath "$release_dir/DerivedData" \
  CODE_SIGNING_ALLOWED=NO build
```

Check the built app’s version, bundle ID, and category before signing. The bundle ID is `com.psenger.AgentTaskManager` and the category is `public.app-category.developer-tools`. The Release build contains both Apple silicon (`arm64`) and Intel (`x86_64`) code.

```sh
built_app="$release_dir/DerivedData/Build/Products/Release/Agent Task Manager.app"
info_plist="$built_app/Contents/Info.plist"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$info_plist")"
dmg="$release_dir/Agent-Task-Manager-$version.dmg"

for key in CFBundleDisplayName CFBundleIdentifier CFBundleShortVersionString \
  CFBundleVersion LSApplicationCategoryType LSMinimumSystemVersion; do
  printf '%s = ' "$key"
  /usr/libexec/PlistBuddy -c "Print :$key" "$info_plist"
done
xcrun lipo -archs "$built_app/Contents/MacOS/Agent Task Manager"
```

## 4. Sign the app and create the DMG

Sign a staged copy with hardened runtime and a secure timestamp. The DMG contains the signed app and a shortcut to **Applications**. Use the same signing identity for both. [Apple’s packaging guide](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution)

```sh
(
  set -e
  staging="$(mktemp -d "$release_dir/staging.XXXXXX")"
  app="$staging/Agent Task Manager.app"

  ditto "$built_app" "$app"
  codesign --force --options runtime --timestamp --sign "$identity" "$app"
  codesign --verify --deep --strict --verbose=2 "$app"
  codesign --display --verbose=4 "$app"

  ln -s /Applications "$staging/Applications"
  hdiutil create -volname "Agent Task Manager" -srcfolder "$staging" \
    -format UDZO "$dmg"
  codesign --timestamp --sign "$identity" \
    --identifier com.psenger.AgentTaskManager.dmg "$dmg"
  codesign --verify --verbose=2 "$dmg"
)
```

Check for **Developer ID Application**, a timestamp, and the `runtime` flag in the app’s signature details before submitting the image.

## 5. Notarize, staple, and verify the DMG

Submit the signed image and save the submission ID from the output. Continue when the status is **Accepted**. If it is still **In Progress**, check the same submission with `notarytool info`. Download the log to review warnings or find what to fix if Apple returns **Invalid**. [Apple’s notarization workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow)

```sh
xcrun notarytool submit "$dmg" --keychain-profile "$notary_profile" --wait

submission_id="PASTE_SUBMISSION_ID"
xcrun notarytool info "$submission_id" --keychain-profile "$notary_profile"
xcrun notarytool log "$submission_id" --keychain-profile "$notary_profile" \
  "$release_dir/notary-log.json"
```

Staple the ticket to the accepted DMG. Validate the ticket and run the Gatekeeper check for disk images. [Apple’s Gatekeeper checks](https://developer.apple.com/library/archive/technotes/tn2206/)

```sh
xcrun stapler staple "$dmg" &&
  xcrun stapler validate "$dmg" &&
  spctl --assess --type open --context context:primary-signature --verbose "$dmg" &&
  shasum -a 256 "$dmg"
```

## 6. Test the download

Upload the verified DMG to the release for the commit you built. Download the uploaded file on another Mac or a clean macOS account. Open the DMG, drag **Agent Task Manager** into **Applications**, and launch it from there.

With Claude Code installed and signed in, follow [Run your first task](../../README.md#run-your-first-task) using a disposable manual task. Create `~/Library/LaunchAgents` first if the test account lacks that folder. Enable the task in **My Tasks** to register its LaunchAgent, click **Run Now**, and look for the response in the configured stdout log. Turn the task off after the test to unregister its LaunchAgent.
