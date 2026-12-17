# BNX Mail — Auth, Login, Registration & Signup Export Package

This folder is a self-contained export of all **Login, Forgot Password, Registration (Personal / Child / Business Secondary / Business Primary), and Business Onboarding** UI pages, shared widgets, state notifiers, API repositories, and specifications.

> **Note:** Copying files into `bnx_auth_export/` does not modify or affect the main `lib/` project.

---

## Folder Structure

```text
bnx_auth_export/
├── README.md
├── UI_DESIGN_AND_FLOW_SPEC.md
├── API_ENDPOINTS_REFERENCE.md
├── constants/
│   └── auth_constants.dart
├── api/
│   ├── api_client.dart
│   ├── api_exception.dart
│   ├── token_service.dart
│   ├── auth_repository.dart
│   └── user_repository.dart
├── state/
│   ├── auth_notifier.dart
│   └── login_notifier.dart
└── ui/
    ├── widgets/
    │   ├── bnx_auth_widgets.dart
    │   ├── auth_text_field.dart
    │   └── auth_button.dart
    └── pages/
        ├── login_screen.dart
        ├── forgot_password_screen.dart
        ├── register_account_type_screen.dart
        └── business_onboarding_screen.dart
```

---

## Required Dependencies (`pubspec.yaml`)

- `flutter_riverpod`
- `go_router`
- `google_fonts`
- `http`
- `flutter_secure_storage`
- `file_picker` (used in `business_onboarding_screen.dart` for avatar/logo upload)

## Required Assets (`pubspec.yaml`)

- `assets/bnx_mail_logo.png`
- `assets/beta_logo.png`

## Quick Integration

1. Copy `constants/`, `api/`, `state/`, and `ui/` into your target Flutter project's `lib/` directory and update relative `import` paths if placed under a different folder depth.
2. Ensure `ApiClient` base URL (`https://api.bnxmail.com`) is reachable and `TokenService` is initialized before routing.
3. Register routes in `GoRouter`:
   - `/login` → `LoginScreen(initialEmail: ...)`
   - `/forgot-password` → `ForgotPasswordScreen()`
   - `/register` and `/signup/*` → `RegisterAccountTypeScreen(initialStep: ...)`
   - `/signup/business-onboarding` → `BusinessOnboardingScreen(initialData: ...)`
