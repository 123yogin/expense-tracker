# Capacitor Setup

**Doc ID:** MOB-001 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0
**Depends on:** ADR-006, ADR-007 · **Constraint:** C-4

---

## 1. What Capacitor does here

It wraps the exact same Vite build that serves the web into a native Android shell, and exposes the
handful of native APIs this app needs (notifications, secure storage, haptics, lifecycle).

```
frontend/src ──vite build──► frontend/dist ──cap sync──► android/app/src/main/assets/public/
                                                                    │
                                                          ./gradlew assembleRelease
                                                                    ▼
                                                                 app.apk
```

There is no separate mobile codebase, no second design system, and no second test suite. That is
the entire justification for ADR-007.

---

## 2. Installation

```bash
cd frontend

npm i @capacitor/core @capacitor/cli
npm i @capacitor/android
npm i @capacitor/local-notifications @capacitor/preferences \
      @capacitor/app @capacitor/haptics @capacitor/status-bar @capacitor/splash-screen

npx cap init "Paisa" "app.paisa.tracker" --web-dir=dist
npm run build          # dist/ must exist before adding the platform
npx cap add android
```

**`app.paisa.tracker` is permanent.** The Android `applicationId` is the app's identity: change it
and the next install is treated as a *different app* — no upgrade path, and the user's local
IndexedDB is gone. Pick it once, at the start.

### Version pinning

```jsonc
// package.json
"dependencies": {
  "@capacitor/core": "^7.0.0",
  "@capacitor/android": "^7.0.0",
  "@capacitor/local-notifications": "^7.0.0",
  "@capacitor/preferences": "^7.0.0",
  "@capacitor/app": "^7.0.0",
  "@capacitor/haptics": "^7.0.0"
}
```
All `@capacitor/*` packages must share a major version. A plugin on v6 with a core on v7 fails at
Gradle sync with an error that names neither package.

---

## 3. Configuration

```ts
// frontend/capacitor.config.ts
import type { CapacitorConfig } from '@capacitor/cli';

const config: CapacitorConfig = {
  appId: 'app.paisa.tracker',
  appName: 'Paisa',
  webDir: 'dist',

  android: {
    allowMixedContent: false,        // no plaintext HTTP from an HTTPS page (NFR-040)
    captureInput: true,              // hardware keyboard reaches the WebView
    webContentsDebuggingEnabled: false,   // overridden to true for debug builds only
  },

  server: {
    androidScheme: 'https',          // origin becomes https://localhost — see below
  },

  plugins: {
    LocalNotifications: {
      smallIcon: 'ic_stat_paisa',    // MUST be a white-on-transparent silhouette
      iconColor: '#1971C2',
    },
    SplashScreen: {
      launchShowDuration: 0,         // no artificial delay — NFR-001 is 2.0s total
      backgroundColor: '#FFFFFF',
      androidSplashResourceName: 'splash',
    },
  },
};

export default config;
```

**`androidScheme: 'https'`** makes the WebView origin `https://localhost` instead of
`http://localhost`. This matters because IndexedDB, `crypto.subtle` and service workers are gated on
a secure context. Switching this later changes the origin, and **the app's IndexedDB data is
abandoned** — every logged expense becomes unreachable. Set it before the first real install and
never touch it.

**`smallIcon` must be a white silhouette on transparency.** Android tints the small notification
icon; a full-colour icon renders as a solid grey square. This is the single most common Capacitor
notification defect and it only appears on a real device.

### Vite config

```ts
// frontend/vite.config.ts
export default defineConfig({
  plugins: [react()],
  base: './',                         // ← relative asset paths; absolute paths break in the WebView
  build: {
    outDir: 'dist',
    sourcemap: mode === 'development',
    target: 'es2020',                 // Android 10 WebView floor (NFR-090)
  },
});
```

`base: './'` is mandatory. Vite defaults to `/`, which resolves to the WebView root and yields a
blank white screen with no error — the most confusing failure mode in the whole toolchain.

---

## 4. Android manifest

```xml
<!-- android/app/src/main/AndroidManifest.xml -->
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

  <uses-permission android:name="android.permission.INTERNET"/>
  <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
  <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
  <uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM"
                   android:maxSdkVersion="32"/>
  <uses-permission android:name="android.permission.USE_BIOMETRIC"/>

  <!-- NOT requested, deliberately (NFR-062):
       READ_SMS · READ_CONTACTS · ACCESS_FINE_LOCATION · CAMERA
       READ/WRITE_EXTERNAL_STORAGE · USE_EXACT_ALARM
       Every one of these is asked for by mainstream expense trackers.
       Their absence is the product's privacy statement. -->

  <application
      android:name=".PaisaApplication"
      android:allowBackup="false"
      android:fullBackupContent="false"
      android:dataExtractionRules="@xml/data_extraction_rules"
      android:icon="@mipmap/ic_launcher"
      android:label="@string/app_name"
      android:usesCleartextTraffic="false"
      android:theme="@style/AppTheme">

    <activity
        android:name=".MainActivity"
        android:exported="true"
        android:launchMode="singleTask"
        android:configChanges="orientation|keyboardHidden|keyboard|screenSize|locale|smallestScreenSize|screenLayout|uiMode"
        android:windowSoftInputMode="adjustResize"
        android:theme="@style/AppTheme.NoActionBarLaunch">
      <intent-filter>
        <action android:name="android.intent.action.MAIN"/>
        <category android:name="android.intent.category.LAUNCHER"/>
      </intent-filter>
    </activity>
  </application>
</manifest>
```

| Setting | Why |
| --- | --- |
| `allowBackup="false"` | Android auto-backup would push IndexedDB to Google Drive — a direct violation of NFR-061. The app has its own backup (F8). |
| `usesCleartextTraffic="false"` | Enforces HTTPS (NFR-040). Debug builds override it for a LAN backend. |
| `launchMode="singleTask"` | A notification tap resumes the existing instance instead of stacking a second one |
| `windowSoftInputMode="adjustResize"` | The custom keypad and Save button stay visible when a note field opens the OS keyboard |
| `configChanges` incl. `uiMode` | Light/dark switch does not recreate the activity and lose keypad state |
| `USE_EXACT_ALARM` absent | Reserved by Play policy for alarm-clock-class apps; a spending reminder does not qualify (notifications §2.5) |

### Debug overrides

```xml
<!-- android/app/src/debug/AndroidManifest.xml -->
<application
    android:usesCleartextTraffic="true"
    tools:replace="android:usesCleartextTraffic"/>
```
Lets a debug build reach `http://192.168.x.x:8000` during development, while release builds remain
HTTPS-only.

---

## 5. Gradle

```gradle
// android/app/build.gradle
android {
    namespace "app.paisa.tracker"
    compileSdk 35

    defaultConfig {
        applicationId "app.paisa.tracker"
        minSdk 29                       // Android 10 (NFR-090)
        targetSdk 35
        versionCode 1                   // injected by CI from the run number
        versionName "1.0.0"             // injected by CI from the tag
    }

    buildTypes {
        release {
            minifyEnabled true
            shrinkResources true
            proguardFiles getDefaultProguardFile('proguard-android-optimize.txt'),
                          'proguard-rules.pro'
            signingConfig signingConfigs.release
        }
        debug {
            applicationIdSuffix ".debug"          // debug and release coexist on one device
            versionNameSuffix "-debug"
        }
    }

    packagingOptions {
        resources.excludes += ['META-INF/*.kotlin_module']
    }
}
```

`applicationIdSuffix ".debug"` lets you keep a working release build installed while testing a debug
one. Without it, each install replaces the other and wipes its IndexedDB.

`minSdk 29` covers ~95% of active Android devices and avoids the pre-Android-10 notification and
scoped-storage code paths entirely.

---

## 6. Development workflow

```bash
# Web-only iteration — fastest loop, use this for 90% of the work
npm run dev

# Native iteration
npm run build && npx cap sync android && npx cap open android

# Live reload against a real device (native shell + hot web reload)
npx cap run android --livereload --external
```

| Command | When |
| --- | --- |
| `npx cap sync` | After a build, or after adding/updating a plugin. Copies `dist/` **and** updates native deps |
| `npx cap copy` | After a build only. Faster, but misses plugin changes — the cause of "my new plugin isn't defined" |
| `npx cap open android` | Opens Android Studio |
| `npx cap run android` | Build, install, launch on a connected device |

**`sync` vs `copy` is a genuine footgun.** Adding a plugin and running only `copy` produces a
runtime "Plugin not implemented" error with no build failure. When in doubt, `sync`.

### package.json scripts

```jsonc
"scripts": {
  "dev":            "vite",
  "build":          "tsc -b && vite build",
  "preview":        "vite preview",
  "gen:api":        "openapi-typescript ../docs/04-api/openapi.yaml -o src/lib/api/schema.ts",
  "cap:sync":       "npm run build && cap sync android",
  "android:dev":    "npm run build && cap run android --livereload --external",
  "android:debug":  "npm run cap:sync && cd android && ./gradlew assembleDebug",
  "android:release":"npm run cap:sync && cd android && ./gradlew assembleRelease",
  "test":           "vitest run",
  "lint":           "eslint . && tsc --noEmit"
}
```

---

## 7. Plugin usage

### Local notifications
Fully specified in [03-design/04-notifications-and-reminders.md](../03-design/04-notifications-and-reminders.md).
Wrapped in `src/native/notifications.ts`; never imported directly by a component.

### Preferences (secure storage) — NFR-042

```ts
// src/native/secureStore.ts
import { Preferences } from '@capacitor/preferences';
import { Capacitor } from '@capacitor/core';

export const secureStore = {
  async set(key: string, value: string) {
    if (Capacitor.isNativePlatform()) return Preferences.set({ key, value });
    sessionStorage.setItem(key, value);        // dev-only fallback
  },
  async get(key: string): Promise<string | null> {
    if (Capacitor.isNativePlatform()) return (await Preferences.get({ key })).value;
    return sessionStorage.getItem(key);
  },
  async remove(key: string) { /* … */ },
};
```

On Android, `@capacitor/preferences` is backed by `SharedPreferences`. For the refresh token this is
**not sufficient on its own** — a rooted device can read it. Mitigations: 60-day expiry with
rotation, server-side revocation, and the optional app lock (NFR-050). `sessionStorage` on web is
deliberate: the token dies with the tab, and the browser build is a development convenience, not the
product.

### App lifecycle

```ts
// src/native/lifecycle.ts
import { App } from '@capacitor/app';

App.addListener('appStateChange', async ({ isActive }) => {
  if (!isActive) return;
  await reconcileExactAlarmCapability();   // notifications §2.4
  await rearmAllReminders();               // FR-087
  await syncPush();                        // offline design §3.1
  maybeChallengeAppLock();                 // FR-121
});

App.addListener('backButton', ({ canGoBack }) => {
  if (canGoBack) window.history.back();
  else App.exitApp();       // on the Log screen, back exits — matching platform expectation
});
```

The Android hardware back button must be handled explicitly or it does nothing inside a WebView,
which reads as a frozen app.

---

## 8. Assets

| Asset | Location | Spec |
| --- | --- | --- |
| Launcher icon | `android/app/src/main/res/mipmap-*/` | Adaptive: 108×108 dp with a 72 dp safe zone |
| Notification small icon | `res/drawable-*/ic_stat_paisa.png` | **White silhouette on transparent** |
| Splash | `res/drawable/splash.png` | Centred logo on `--surface-0` |

```bash
npm i -D @capacitor/assets
npx capacitor-assets generate --android \
  --iconBackgroundColor '#FFFFFF' --iconBackgroundColorDark '#121416'
```
Generates every density from `assets/icon.png` (1024×1024) and `assets/splash.png` (2732×2732).
Verify `ic_stat_paisa` afterwards — the generator does not always produce a correct silhouette.

---

## 9. Committing `android/`

**`DECISION`: commit the `android/` directory.**

| | Commit it | Regenerate in CI |
| --- | --- | --- |
| Manifest permissions, signing config, Gradle tweaks | Preserved | Lost every build |
| CI complexity | Low — just build | Must re-apply every native edit |
| Repo size | +~2 MB | Smaller |
| Reproducibility | High | Fragile |

This project has hand-edited manifest entries (§4) and Gradle config (§5). Regenerating would
discard them. Commit `android/`, with these exclusions:

```gitignore
android/.gradle/
android/build/
android/app/build/
android/local.properties
android/app/src/main/assets/public/     # the copied web build — a build artifact
android/*.keystore
android/*.jks
android/keystore.properties
```

`assets/public/` is excluded because it is `dist/` copied verbatim; committing it would put the
entire built app in every diff.

---

## 10. Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| Blank white screen after install | `base: './'` missing in `vite.config.ts` | Set it, rebuild, `cap sync` |
| "Plugin not implemented" | Ran `cap copy` instead of `cap sync` | `npx cap sync android` |
| Notification icon is a grey square | `ic_stat_paisa` is not a white-on-transparent silhouette | Replace the drawable |
| Local data vanished after an update | `androidScheme` or `appId` changed → new origin | Never change either post-release |
| Keypad hidden by the OS keyboard | `windowSoftInputMode` not `adjustResize` | Set it in the manifest |
| Gradle sync fails after adding a plugin | Mixed Capacitor major versions | Align all `@capacitor/*` |
| Back button does nothing | No `backButton` listener | Add the handler in §7 |
| Debug build cannot reach the LAN backend | `usesCleartextTraffic="false"` | Use the debug manifest override (§4) |
| App reloads on rotate/theme change | `configChanges` missing `uiMode` | Add it |
