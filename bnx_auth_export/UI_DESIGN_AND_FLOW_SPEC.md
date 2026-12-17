# UI Design & Flow Specification

## 1. Visual Design System (`bnx_auth_widgets.dart` & `auth_constants.dart`)

- **Background:** Soft radial/linear light-blue-to-white gradient (`#EEF3FF` / `#F8FAFC` / `#E9F0FF`) on desktop and `#F8FAFC` / `#EFF3F8` on mobile.
- **Card Container:**
  - `maxWidth: 430` (Login / Forgot Password) to `540` (Registration)
  - `color: Colors.white`
  - `borderRadius: BorderRadius.circular(24)` (or `28` on desktop Login)
  - Subtle border (`#E2E8F0` at 80% opacity) and soft layered drop shadow (`#0F172A` at 3–8% alpha).
  - Always wrapped in `SafeArea` + `Center` + `SingleChildScrollView` to prevent vertical/horizontal overflow on 320px+ viewports.
- **Primary Brand & Accent Colors:**
  - Primary Blue: `#195BAC` / `#2563EB`
  - Indigo / Purple CTA: `#4F46E5` (gradient `#4F46E5` → `#7C3AED` where used)
  - Text Primary: `#0F172A`, Text Secondary: `#64748B`
  - Error Red: `#EF4444` / `#DC2626` (banner `#FEF2F2` with `#FCA5A5` border)
  - Success Green: `#10B981` / `#059669`
- **Inputs:**
  - Rounded `12px` container, `#F8FAFC` fill, `1.2px` `#E2E8F0` border (`#EF4444` on error).
  - Password fields include visibility toggle (`Icons.visibility_off_outlined` / `Icons.visibility_outlined`).

---

## 2. Screen Flows

### A. Login Flow (`login_screen.dart`)
1. Email & Password inputs with client-side validation + `Stay signed in` checkbox.
2. **Forgot Password?** navigates to `ForgotPasswordScreen`.
3. **Sign In** calls `LoginNotifier.signIn()` → `AuthRepository.login()`.
4. On success, saves JWT tokens via `TokenService`, registers FCM device token, refreshes account/mail/casbox providers, and navigates to `/home` (or `/signup/business-onboarding` if business onboarding is not yet completed).
5. **Create Account** navigates to `/register`.

### B. Forgot Password Flow (`forgot_password_screen.dart`)
1. **Step 1 (Identifier):** User enters email/username → calls `GET /api/auth/forgot-password/options?identifier=...`.
2. **Step 2 (Choose Recovery Method):** Displays masked `recoveryEmail` and/or `phoneNumber` → calls `POST /api/auth/forgot-password/send-otp`.
3. **Step 3 (Verify OTP):** User enters 6-digit OTP → calls `POST /api/auth/forgot-password/verify-otp`.
4. **Step 4 (Reset Password):** User enters & confirms new password → calls `POST /api/auth/reset-password` and returns to `/login`.

### C. Registration Flow (`register_account_type_screen.dart`)

#### Account Type Selection (`_step = 1`)
- **Personal Use** (`_selectedType = 'personal'`)
- **Business Use** (`_selectedType = 'business'`)
- **Child Use** (`_selectedType = 'child'`, for users under 18)

#### Personal Flow
1. Profile (`First Name`, `Last Name`, `Date of Birth` — redirects to Child flow if age < 18)
2. Email Handle (`Choose your email address` — fetches suggestions via `GET /api/auth/username-suggestions`)
3. Mobile Verification (`Send OTP` → 60-second animated countdown timer + `Verify OTP`)
4. Create Password → `POST /api/auth/register` + `POST /api/auth/create-mailbox`

#### Child Flow
1. Child Details (`First Name`, `Last Name`, `Date of Birth`, minimum age 5 enforced)
2. Parent Email & Parent OTP (`POST /api/auth/child/send-parent-otp` → `POST /api/auth/child/verify-parent-otp`)
3. Child Email Handle
4. Mobile Verification (with 60-second animated countdown timer)
5. Create Password → `POST /api/auth/register` (`mode: 'CHILD'`) + `createMailbox`

#### Business Flow
- **Secondary (`Standard flow`):**
  1. `First Name`, `Last Name`, `Business Name`
  2. Email Handle
  3. Mobile Verification (with 60-second animated countdown timer)
  4. Create Password → `POST /api/auth/register` (`mode: 'BUSINESS'`, `businessFlow: 'secondary'`) + `createMailbox` → `/signup/business-onboarding`
- **Primary (`Verified account`):**
  - **Sole Proprietorship:** `PAN Number` (with `GET /api/auth/fetch-gstins` + `POST /api/auth/verify-business`), `Owner First Name`, `Owner Last Name`, `Business Name` → Email Handle → Mobile OTP → Password.
  - **Organization:** `CIN Number`, `PAN Number` (with GSTIN fetch/verify), `Owner First Name`, `Owner Last Name`, `Business Name` → Email Handle (derived from PAN Company Name) → Mobile OTP → Password.

### D. Business Onboarding (`business_onboarding_screen.dart`)
1. **Step 1 (Business Profile):** `Business Type`, `Industry`, `Company Size`, `Website`, `Address`.
2. **Step 2 (Branding & Preferences):** `Owner Avatar`, `Company Logo`, `Time Zone`, `Language`, `Accept Terms`.
3. **Complete:** Calls `UserRepository.updateProfile`, `UserRepository.onboardBusinessProfile` (`POST /api/business/onboard`), `UserRepository.updateSettings`, uploads avatar/logo if selected, marks onboarding complete, and navigates to `/home`.

---

## 3. Email Handle & OTP Timer Rules

### Email Handle Rules (`register_account_type_screen.dart`)
- **Standard Rule (Personal, Child, Business Secondary, Business Primary Sole Proprietorship):**
  - Must start with `[a-z]`, contain only `[a-z0-9]`, and have a **minimum of 7 letters and 3 numbers** (e.g., `rahulkm123@bnxmail.com`).
- **Primary Business / Organization Exception:**
  - Derived directly from the Company PAN Card name by stripping entity suffixes (`Pvt Ltd`, `Private Limited`, `Ltd`, `Limited`, `LLP`, `Inc`, `Corp`, `Corporation`, `Company`, `Co`, `OPC`), e.g. `Beta Softnet Pvt Ltd` → `betasoftnet@bnxmail.com`.
- **Reserved System Handles (Blocked):**
  - `beta`, `admin`, `sales`, `support`, `test`, `test1`, `test2`, `test3`, `balajiravi`, `mrb`.

### Mobile OTP Timer
- **Duration:** 60 seconds (`_otpTimerController` with `AnimationController(duration: Duration(seconds: 60))`).
- Displays an animated `CircularProgressIndicator` ring + `Resend in 00:XX` while active; switches to clickable `Resend OTP` when finished.
