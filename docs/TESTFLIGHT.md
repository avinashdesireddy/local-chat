# Automatic TestFlight updates

Every push to `main` builds LocalChat on GitHub Actions and uploads it to TestFlight. Pull requests only build the app. This requires a paid Apple Developer Program membership.

## One-time setup

1. In [App Store Connect](https://appstoreconnect.apple.com/), open **Users and Access → Integrations → App Store Connect API → Team Keys**. Generate a key with the **Admin** role, which allows Apple's cloud signing. Download the `.p8` file and note the Key ID and Issuer ID.
2. Add these [repository secrets](https://github.com/avinashdesireddy/local-chat/settings/secrets/actions) under **Secrets**:

   | Secret | Value |
   | --- | --- |
   | `APP_STORE_CONNECT_KEY_ID` | The API key's Key ID |
   | `APP_STORE_CONNECT_ISSUER_ID` | The Issuer ID |
   | `APP_STORE_CONNECT_PRIVATE_KEY` | The full contents of the downloaded `.p8` file, including the BEGIN and END lines |

3. Add these under **Variables** on the same GitHub settings page:

   | Variable | Value |
   | --- | --- |
   | `APPLE_TEAM_ID` | Your 10-character Team ID, shown under [Membership details](https://developer.apple.com/account#MembershipDetailsCard) |
   | `IOS_BUNDLE_ID` | Optional. Defaults to `com.avinashdesireddy.LocalChat` |

4. Register the bundle ID `com.avinashdesireddy.LocalChat` (or your custom ID) as an explicit App ID in [Apple Developer Identifiers](https://developer.apple.com/account/resources/identifiers/list), and enable **Increased Memory Limit**. If you skip registration, the first workflow run registers the bundle ID and stops so you can create the app.
5. In App Store Connect, open **Apps → + → New App**. Choose **iOS**, select the same bundle ID, and enter a name and SKU such as `localchat`.
6. In the app's **TestFlight** tab, create an internal testing group, enable automatic distribution for all builds, and add yourself as a tester.
7. Open [GitHub Actions](https://github.com/avinashdesireddy/local-chat/actions), select **TestFlight**, and choose **Run workflow**. GitHub shows this manual action after the workflow has been merged into `main`.
8. Install Apple's **TestFlight** app on your iPhone and accept the invitation. Install LocalChat, then open its page in TestFlight and turn on **Automatic Updates**.

## Later changes

Merge changes into `main` to send a new build automatically. To try a branch before merging, run the **TestFlight** workflow manually and select that branch. Only manual runs and pushes to `main` can upload builds.

If no TestFlight credentials are configured, pushes to `main` and pull requests still build the app, and the workflow reports that it skipped the upload.

TestFlight installs a separate app from a build installed directly with Xcode if the bundle identifiers differ. TestFlight builds expire after 90 days; uploading a new build renews access.
