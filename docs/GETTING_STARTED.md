# Getting started

[Install or build LoadSide](INSTALLATION.md) first. LoadSide signs already-decrypted apps; it does not decrypt App Store downloads or create Apple signing credentials.

This guide follows the source build. The published 0.1.0-rc.3 prerelease places signing options directly in Workspace and uses the longer names **Signing Profiles** and **Local Library**.

## Sign and export

1. In **Workspace** (⌘1), select **Sign & export**. Open a decrypted `.ipa` with ⌘O or drop it on the left. You can drop one IPA, one P12 or PFX, multiple provisioning profiles and optional libraries together. A missing file, unsupported type, or second certificate or IPA leaves the workspace unchanged.
2. Choose **Use saved profile** or add your certificate and `.mobileprovision` files. Enter the password if the certificate needs one. LoadSide checks the IPA and profiles and shows what is still needed above the export button.
3. Review the **Export plan**. Choose **Edit** to change the signing policies. Open **App overrides** to set a display name or an explicit bundle identifier. Choose **Done** to see the updated plan. Check any ID mismatches and warnings before exporting.
4. To add libraries, choose the **Injected libraries** area or drop supported `.deb`, `.dylib` or `.framework` files. Only use libraries you trust.
5. Choose **Sign & Export** (⌘R) and a new output filename. Follow progress in Workspace or open **Activity** (⌘4). To stop, press Command-Period (⌘.) and wait for cleanup.
6. Choose **Show in Finder** to reveal the verified export. **Library** (⌘3) keeps a private copy. If sharing is on, the link also gives access to new signed exports.

## Reuse signing files

In **Profiles** (⌘2), import or drop a P12 with its provisioning profiles. This replaces the current signing inputs and returns you to Workspace. Importing a certificate together with profiles in Workspace also replaces the profile set. Use **Replace** beside Certificate to change only the certificate, or **Add** beside Provisioning profiles to add more profiles.

Choose **Save profile**, enter a name and confirm the password. Remembering a password in macOS Keychain is optional and off by default. LoadSide can restore a saved selection without reading the stored password until signing starts.

**New Session** (⌘N) clears the selected IPA, injected libraries, session password and overrides. It restores signing defaults and keeps any selected saved profile. In the profile menu, choose **Use other files** to clear the selection and signing inputs. Deleting a saved profile in **Profiles** removes the managed copies and any remembered password. Your original files stay intact.

## Inject without signing files

Choose **Inject only**, add an IPA and one or more compatible injections, then **Inject & Export**. No P12, password, or provisioning profile is required. LoadSide validates the app and packages, injects supported payloads, removes stale signatures and embedded profiles, and exports an explicitly unsigned IPA. The original archives remain unchanged. The output must be signed before ordinary iOS installation and is not added to the signed-app library. Signature-only entitlements are removed with the old signatures; they cannot be recovered from the resulting unsigned app.

```sh
dist/loadside inject --ipa /path/App.ipa --inject /path/Tweak.deb --output /path/App-injected-unsigned.ipa
```

## Understand the signing policies

- **Keep original** is the default. **Automatic** can change the metadata ID to match the profile. An explicit ID takes precedence and must match a supplied profile.
- **Reuse main profile (experimental)** is selected by default. Select **Require matching profiles** to disable that fallback. Removing extensions also removes their features.
- **Strict** omits and logs unauthorized known Apple-approval entitlements and rejects other unsupported capabilities. **Compatible** also allows removal of other unsupported capabilities and records what changed.

A certificate can sign different apps, but its provisioning profile still limits signing identities, entitlements and devices. Main-profile selection recognizes profiles for the app's actual nested bundles; ambiguous main profiles still require a clear selection. Automatic selection and explicit overrides require an authorized metadata bundle ID.

**Keep original compatibility** separates app metadata from the identity authorized for signing. For example, an app may retain `com.example.original` while its signed `application-identifier` uses the profile's prefix and `com.example.signing`. This is an independently implemented version of the supplied-profile approach in [SignTools](https://github.com/SignTools/SignTools) and its [SignTools-CI builder](https://github.com/SignTools/SignTools-CI/blob/8790863e64148768be9e8320c361411580d52554/sign.py#L948-L977). The app does not rewrite a mismatched wildcard into an invented identity. It shows and records a main-app mismatch; installation and app-service behavior remain unverified.

**Experimental extension compatibility**, enabled by default, also retains distinct child extension bundle IDs while signing unmatched extensions with the main profile's exact `application-identifier`. The selected main profile may differ from the preserved main bundle ID; an eligible extension must still be a child of that main bundle ID. Matching profiles always take priority; nested apps cannot use this fallback. Main or extension identity reuse can share keychain identity and break file importing, app groups or other features. Certificate, profile validity, platform, distribution and entitlement checks remain active. Signature verification does not establish device installation or working extensions. **Compatible entitlements** is a separate opt-in and never selected automatically.

## After export

Search **Activity** by app, status or error code. Select an export to inspect the full event log, filter to warnings and errors, or reveal the output. To retry, return to **Workspace**, correct the input, and export to a new path. [Local Library sharing](SHARING.md) offers downloads and eligible OTA links. A locally verified signature does not establish installation or runtime compatibility on a device. See [compatibility](COMPATIBILITY.md) for the full limits.
