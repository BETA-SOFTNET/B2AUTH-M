# Auth, Registration & Business API Reference

All endpoints below are connected in `api/auth_repository.dart` and `api/user_repository.dart` via `api/api_client.dart` (`https://api.bnxmail.com`).

---

## 1. Registration APIs (`AuthRepository`)

| Action | Method & Endpoint | Auth | Dart Method |
| :--- | :--- | :--- | :--- |
| Register User (`PERSONAL` / `CHILD` / `BUSINESS`) | `POST /api/auth/register` | No | `AuthRepository.register(...)` |
| Create Primary Mailbox | `POST /api/emails/create` | `tempToken` / JWT | `AuthRepository.createMailbox(...)` |
| Username Suggestions | `GET /api/auth/username-suggestions` | No | `AuthRepository.getUsernameSuggestions(...)` |
| Check Mobile Availability | `GET /api/auth/mobile-availability?mobile=...` | Yes (JWT) | `AuthRepository.checkMobileAvailability(mobile)` |
| Send Mobile OTP | `POST /api/auth/send-mobile-otp` | No | `AuthRepository.sendMobileOtp(mobile)` |
| Verify Mobile OTP | `POST /api/auth/verify-mobile-otp` | No | `AuthRepository.verifyMobileOtp(mobile, otp)` |
| Send Child Parent OTP | `POST /api/auth/child/send-parent-otp` | No | `AuthRepository.sendParentOtp(parentEmail)` |
| Verify Child Parent OTP | `POST /api/auth/child/verify-parent-otp` | No | `AuthRepository.verifyParentOtp(parentEmail, otp)` |
| Fetch GSTINs by PAN | `GET /api/auth/fetch-gstins?pan=...` | No | `AuthRepository.fetchGstins(pan)` |
| Verify Business (GSTIN/PAN) | `POST /api/auth/verify-business` | No | `AuthRepository.verifyBusiness(...)` |

---

## 2. Login & Session APIs (`AuthRepository` & `ApiClient`)

| Action | Method & Endpoint | Auth | Dart Method |
| :--- | :--- | :--- | :--- |
| User Login | `POST /api/auth/login` | No | `AuthRepository.login(email, password)` |
| Refresh Access Token | `POST /api/auth/refresh` | No | `ApiClient` auto-refresh / `AuthRepository.refresh(...)` |
| Logout | `POST /api/auth/logout` | Yes (JWT) | `AuthRepository.logout(...)` |
| Register FCM Device Token | `POST /api/users/device-token` | Yes (JWT) | `UserRepository.registerDeviceToken(token)` |
| Unregister FCM Device Token | `DELETE /api/users/device-token/{token}` | Yes (JWT) | `UserRepository.unregisterDeviceToken(token)` |

---

## 3. Forgot Password APIs (`AuthRepository`)

| Action | Method & Endpoint | Auth | Dart Method |
| :--- | :--- | :--- | :--- |
| Get Recovery Options | `GET /api/auth/forgot-password/options?identifier=...` | No | `AuthRepository.getForgotPasswordOptions(identifier)` |
| Send Reset OTP | `POST /api/auth/forgot-password/send-otp` | No | `AuthRepository.sendForgotPasswordOtp(...)` |
| Verify Reset OTP | `POST /api/auth/forgot-password/verify-otp` | No | `AuthRepository.verifyForgotPasswordOtp(...)` |
| Reset Password | `POST /api/auth/reset-password` | No | `AuthRepository.resetPassword(...)` |

---

## 4. Business Onboarding & Verification APIs (`UserRepository`)

| Action | Method & Endpoint | Auth | Dart Method |
| :--- | :--- | :--- | :--- |
| Onboard Business Profile | `POST /api/business/onboard` | Yes (JWT) | `UserRepository.onboardBusinessProfile(...)` |
| Update User Profile | `PATCH /api/users/profile` | Yes (JWT) | `UserRepository.updateProfile(...)` |
| Upload Avatar / Logo | `POST /api/users/profile-picture` | Yes (JWT) | `UserRepository.uploadAvatar(...)` / `ApiClient.uploadProfilePicture(...)` |
| Update User Settings | `PATCH /api/users/settings` | Yes (JWT) | `UserRepository.updateSettings(...)` |
| Initiate Email Verification | `POST /api/verification/initiate/{emailId}` | Yes (JWT) | `UserRepository.initiateEmailVerificationDetails(emailId)` |
| Check Verification Status | `GET /api/verification/status/{referenceId}` | No | `UserRepository.checkVerificationStatus(referenceId)` |
| Verify PAN & Promote Primary | `POST /api/verification/verify-pan/{emailId}` | Yes (JWT) | `UserRepository.verifyPanAndPromotePrimary(...)` |
| Verify GST & Promote Primary | `POST /api/verification/verify-gst/{emailId}` | Yes (JWT) | `UserRepository.verifyGstAndPromotePrimary(...)` |
| Fetch Authenticated GSTINs | `GET /api/verification/fetch-gstins?pan=...` | Yes (JWT) | `UserRepository.fetchAuthenticatedGstins(pan)` |
| Init Business Domain | `POST /api/business/domain/init` | Yes (JWT) | `UserRepository.initBusinessDomain(orgId)` |
| Verify Business Domain | `POST /api/business/domain/verify` | Yes (JWT) | `UserRepository.verifyBusinessDomain(orgId)` |
| Invite Business Member | `POST /api/business/invite-member` | Yes (`ORG_ADMIN`) | `UserRepository.inviteBusinessMember(...)` |
| Accept Business Invite | `POST /api/business/accept-invite` | Yes (JWT) | `UserRepository.acceptBusinessInvite(...)` |
