# BNX Mail — Two-Factor Authentication (2FA) Export Bundle & Integration Manual

This folder (`bnx_2fa_export`) is a self-contained, drop-in Flutter module implementing the complete **Two-Factor Authentication (2FA)** login challenge and management APIs for BNX Mail / B2Auth backends.

It works across **Android, iOS, macOS, Windows, Linux, and Web**.

---

## 1. Folder Contents

```
bnx_2fa_export/
├── bnx_2fa_export.dart                 # Barrel export (import this single file)
├── README_INTEGRATION_MANUAL.md        # This integration manual
├── models/
│   └── bnx_2fa_models.dart             # BnxLoginOutcome, BnxTwoFactorChallenge, BnxTwoFactorAuthResult, BnxTwoFactorException
├── services/
│   └── bnx_2fa_api_service.dart        # All 2FA Login + Management API calls
└── ui/
    ├── bnx_2fa_widgets.dart            # Responsive card scaffold, logo, gradient button, banners
    └── bnx_2fa_login_screen.dart       # 6-digit TOTP, Backup Recovery Code & Email OTP screen
```

---

## 2. Prerequisites (`pubspec.yaml`)

Add `http` and `google_fonts` to your target app's `pubspec.yaml`:

```yaml
dependencies:
  flutter:
    sdk: flutter
  http: ^1.2.0
  google_fonts: ^6.2.1
```

Then run:
```bash
flutter pub get
```

---

## 3. End-to-End 2FA Login Workflow

1. **User enters Email & Password** and taps Sign In.
2. App calls `POST /api/auth/login` with `{ "email": "...", "password": "..." }`.
3. **Backend decides based on account 2FA status**:
   - **If 2FA is DISABLED**: backend returns `accessToken`, `refreshToken`, and user profile directly (`BnxLoginOutcome.requires2fa == false`). Your app saves the tokens and navigates straight to Home.
   - **If 2FA is ENABLED**: backend returns `200 OK` with:
     ```json
     {
       "success": true,
       "message": "Two-factor authentication required",
       "data": {
         "status": "2FA_REQUIRED",
         "tempToken": "<jwt-temp-token>"
       }
     }
     ```
     (`BnxLoginOutcome.requires2fa == true`).
4. **Navigate to `BnxTwoFactorLoginScreen`**:
   - **6-digit Authenticator Code (default)**: calls `POST /api/auth/login/2fa` with `{ "tempToken": "...", "code": "123456" }`.
   - **Backup Recovery Code**: user taps *"Use a backup recovery code"* and submits `XXXX-XXXX` to `POST /api/auth/login/2fa` with `{ "tempToken": "...", "code": "XXXX-XXXX" }`.
   - **Email Recovery OTP**: user taps *"Don't have your device or recovery codes? Send code to email"* → calls `POST /api/auth/login/2fa/send-otp` with `{ "tempToken": "..." }` → user enters the emailed OTP → calls `POST /api/auth/login/2fa/verify-otp` with `{ "tempToken": "...", "otp": "123456" }`.
5. **Login Completes**: On valid verification, `BnxTwoFactorLoginScreen` pops with a `BnxTwoFactorAuthResult` containing `accessToken`, `refreshToken`, `email`, and `userJson`. Your app saves the tokens and navigates to Home.

> **Important:** Because `POST /api/auth/login` returns `2FA_REQUIRED` every time a 2FA-enabled account signs in, the 6-digit code screen automatically appears on **every login** for **2FA-enabled accounts only**, and never interrupts non-2FA accounts.

---

## 4. How to Integrate Into Any Flutter App

### Step 1: Copy the Folder
Copy `bnx_2fa_export/` into your app's `lib/` directory (for example, `lib/bnx_2fa_export/`).

### Step 2: Wire Into Your Login Handler
Import the barrel file:
```dart
import 'bnx_2fa_export/bnx_2fa_export.dart';
```

In your login button handler:
```dart
final twoFaService = const BnxTwoFactorApiService(
  baseUrl: 'https://api.bnxmail.com',
);

Future<void> handleSignIn(BuildContext context, String email, String password) async {
  try {
    final outcome = await twoFaService.login(
      email: email,
      password: password,
    );

    BnxTwoFactorAuthResult? authResult;

    if (outcome.requires2fa && outcome.challenge != null) {
      // 2FA is enabled on this account -> show 6-digit Authenticator screen
      if (!context.mounted) return;
      authResult = await Navigator.of(context).push<BnxTwoFactorAuthResult>(
        MaterialPageRoute(
          builder: (_) => BnxTwoFactorLoginScreen(
            email: outcome.challenge!.email,
            tempToken: outcome.challenge!.tempToken,
            apiService: twoFaService,
            // Optional: pass null to use the built-in vector BNX logo
            logoAssetPath: 'assets/bnx_mail_logo.png',
          ),
        ),
      );
      if (authResult == null) {
        // User tapped "Back to Sign In"
        return;
      }
    } else {
      // 2FA is NOT enabled -> direct login succeeded
      authResult = outcome.authResult;
    }

    if (authResult == null) return;

    // TODO: Save authResult.accessToken & authResult.refreshToken in secure storage,
    // update your app's auth/account state, and navigate to HomeScreen.
  } on BnxTwoFactorException catch (e) {
    // Show e.message to the user
  }
}
```

---

## 5. API Reference Summary

| Flow | Method | Endpoint | Request Body |
| :--- | :--- | :--- | :--- |
| Login / 2FA Trigger | `POST` | `/api/auth/login` | `{ "email": "...", "password": "..." }` |
| Verify 6-digit TOTP or Backup Code | `POST` | `/api/auth/login/2fa` | `{ "tempToken": "...", "code": "123456" }` |
| Send Email Recovery OTP | `POST` | `/api/auth/login/2fa/send-otp` | `{ "tempToken": "..." }` |
| Verify Email Recovery OTP | `POST` | `/api/auth/login/2fa/verify-otp` | `{ "tempToken": "...", "otp": "123456" }` |
| Initiate 2FA Setup (JWT) | `POST` | `/api/users/2fa/setup` | *(optional `?refresh=true`)* |
| Verify & Enable 2FA (JWT) | `POST` | `/api/users/2fa/verify` | `{ "code": "123456" }` |
| Disable 2FA (JWT) | `POST` | `/api/users/2fa/disable` | `{ "password": "..." }` or `{ "code": "123456" }` |
| Re-Enable Existing 2FA (JWT) | `POST` | `/api/users/2fa/enable` | *(none)* |
