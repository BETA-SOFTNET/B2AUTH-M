import 'package:flutter/material.dart';
import '../../macos/theme/macos_theme.dart';
import '../../widgets/b2auth_logo.dart';

enum LegalDocumentType { privacyPolicy, termsAndConditions }

class LegalDocumentsPage extends StatefulWidget {
  final LegalDocumentType initialDocument;

  const LegalDocumentsPage({
    super.key,
    this.initialDocument = LegalDocumentType.privacyPolicy,
  });

  static void openPrivacyPolicy(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const LegalDocumentsPage(
          initialDocument: LegalDocumentType.privacyPolicy,
        ),
      ),
    );
  }

  static void openTermsAndConditions(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const LegalDocumentsPage(
          initialDocument: LegalDocumentType.termsAndConditions,
        ),
      ),
    );
  }

  @override
  State<LegalDocumentsPage> createState() => _LegalDocumentsPageState();
}

class _LegalDocumentsPageState extends State<LegalDocumentsPage> {
  late LegalDocumentType _activeDocument;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _activeDocument = widget.initialDocument;
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _selectDocument(LegalDocumentType type) {
    if (_activeDocument == type) return;
    setState(() => _activeDocument = type);
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isPrivacy = _activeDocument == LegalDocumentType.privacyPolicy;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(isPrivacy),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final isMobile = width < 650;
                  final hPadding = isMobile ? 16.0 : 32.0;
                  final vPadding = isMobile ? 24.0 : 48.0;

                  return SingleChildScrollView(
                    controller: _scrollController,
                    padding: EdgeInsets.symmetric(
                      horizontal: hPadding,
                      vertical: vPadding,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 820),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEEF2FF),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                isPrivacy
                                    ? 'PRIVACY POLICY'
                                    : 'TERMS AND CONDITIONS',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF2F02BF),
                                  letterSpacing: 0.7,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              isPrivacy
                                  ? 'Privacy Policy: b2auth'
                                  : 'Terms and Conditions for b2auth',
                              style: TextStyle(
                                fontSize: isMobile ? 28 : 40,
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFF0F172A),
                                letterSpacing: -0.8,
                                height: 1.15,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              isPrivacy
                                  ? 'Effective Date: May 15, 2026'
                                  : 'Last Updated: May 2026',
                              style: const TextStyle(
                                fontSize: 14,
                                color: Color(0xFF64748B),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Beta Softnet (OPC) Private Limited ("BETA")',
                              style: TextStyle(
                                fontSize: 14,
                                color: Color(0xFF64748B),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 24),
                            const Divider(height: 1, color: Color(0xFFE2E8F0)),
                            const SizedBox(height: 28),
                            if (isPrivacy)
                              ..._buildPrivacySections(isMobile)
                            else
                              ..._buildTermsSections(isMobile),
                            const SizedBox(height: 24),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(bool isPrivacy) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isCompact = screenWidth < 520;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 10 : 28,
        vertical: 12,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                InkWell(
                  onTap: () => Navigator.of(context).pop(),
                  borderRadius: BorderRadius.circular(8),
                  child: const SizedBox(
                    width: 30,
                    height: 30,
                    child: Icon(
                      Icons.arrow_back_rounded,
                      size: 20,
                      color: Color(0xFF334155),
                    ),
                  ),
                ),
                SizedBox(width: isCompact ? 2 : 6),
                SizedBox(
                  width: isCompact ? 22 : 26,
                  height: isCompact ? 22 : 26,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: const B2AuthLogoImage(
                      padding: EdgeInsets.zero,
                      fit: BoxFit.cover,
                      fallbackColor: Color(0xFF2F02BF),
                      fallbackIconSize: 18,
                    ),
                  ),
                ),
                SizedBox(width: isCompact ? 6 : 8),
                Flexible(
                  child: Text(
                    'B2Auth',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: isCompact ? 15 : 17,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF0F172A),
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildNavTab(
                    label: 'Privacy Policy',
                    isActive: isPrivacy,
                    isCompact: isCompact,
                    onTap: () =>
                        _selectDocument(LegalDocumentType.privacyPolicy),
                  ),
                  const SizedBox(width: 4),
                  _buildNavTab(
                    label: 'Terms',
                    isActive: !isPrivacy,
                    isCompact: isCompact,
                    onTap: () =>
                        _selectDocument(LegalDocumentType.termsAndConditions),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavTab({
    required String label,
    required bool isActive,
    required bool isCompact,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: EdgeInsets.symmetric(
          horizontal: isCompact ? 9 : 16,
          vertical: isCompact ? 6 : 8,
        ),
        decoration: BoxDecoration(
          color: isActive ? const Color(0xFFEEF2FF) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isActive ? const Color(0xFFC7D2FE) : Colors.transparent,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: isCompact ? 12 : 13.5,
            fontWeight: FontWeight.w600,
            color: isActive
                ? const Color(0xFF2F02BF)
                : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildPrivacySections(bool isMobile) {
    return [
      _buildSectionCard(
        isMobile: isMobile,
        title: '1. Introduction',
        children: [
          _buildParagraph(
            'At BETA, we believe security is a fundamental right. This Privacy Policy explains how b2auth collects, protects, and manages your information to provide secure authentication across the BETA ecosystem.',
          ),
        ],
      ),
      _buildSectionCard(
        isMobile: isMobile,
        title: '2. Information We Collect',
        children: [
          _buildParagraph(
            'We only collect data that is essential for verifying your identity:',
          ),
          const SizedBox(height: 12),
          _buildBullet(
            lead: 'Identity Data:',
            body:
                'Your name, email, and phone number linked to your account.beta-softnet.com profile.',
          ),
          _buildBullet(
            lead: 'Device Metadata:',
            body:
                'Unique device ID (UUID), OS version, and IP address to support Trusted Device binding.',
          ),
          _buildBullet(
            lead: 'Biometric Data:',
            body:
                'b2auth uses your device native Fingerprint or FaceID. BETA does not store your actual biometric patterns on our servers; we only receive a Success/Fail token from your device secure enclave.',
          ),
          _buildBullet(
            lead: 'Authentication Logs:',
            body:
                'Timestamps of successful and failed login attempts to detect and prevent hacking.',
            isLast: true,
          ),
        ],
      ),
      _buildSectionCard(
        isMobile: isMobile,
        title: '3. How We Use Your Data',
        children: [
          _buildBullet(
            body: 'To verify your identity during logins.',
          ),
          _buildBullet(
            body:
                'To send Critical Security Alerts if a login is attempted from an unrecognized location.',
          ),
          _buildBullet(
            body:
                'To prevent fraudulent access to your Cliks Wallet and BNXMail accounts.',
            isLast: true,
          ),
        ],
      ),
      _buildSectionCard(
        isMobile: isMobile,
        title: '4. Data Sharing & Third Parties',
        children: [
          _buildBullet(
            lead: 'Zero Third-Party Sharing:',
            body:
                'We never sell, rent, or trade your personal data to advertisers or third-party data brokers.',
          ),
          _buildBullet(
            lead: 'Ecosystem Integration:',
            body:
                'Your data is shared internally with account.beta-softnet.com to provide a Single Sign-On (SSO) experience across all BETA products.',
            isLast: true,
          ),
        ],
      ),
      _buildSectionCard(
        isMobile: isMobile,
        title: '5. User Rights (Compliance)',
        children: [
          _buildBullet(
            lead: 'Right to Access:',
            body:
                'You can view all data we hold about you at account.beta-softnet.com.',
          ),
          _buildBullet(
            lead: 'Right to Erase:',
            body:
                'You can request the deletion of your b2auth profile. Note: This will revoke access to all linked BETA services for security reasons.',
          ),
          _buildBullet(
            lead: 'Grievance Officer:',
            body:
                'As per Indian law, for any data concerns, contact our Grievance Officer at legal@beta-softnet.com.',
            isLast: true,
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildTermsSections(bool isMobile) {
    return [
      _buildSectionCard(
        isMobile: isMobile,
        title: '1. Scope of Service',
        children: [
          _buildParagraph(
            'b2auth is a security authentication product of Beta Softnet (OPC) Pvt Ltd. By using b2auth, you agree to these terms. b2auth provides Multi-Factor Authentication (MFA), secure login protocols, and identity verification for the BETA ecosystem, including BNXMail, Cliks, Cliks Business, and integrated third-party services.',
          ),
        ],
      ),
      _buildSectionCard(
        isMobile: isMobile,
        title: '2. User Responsibility & Account Security',
        children: [
          _buildBullet(
            lead: 'Identity Linkage:',
            body:
                'Your b2auth profile is linked to your accounts.beta-softnet.com ID. You are responsible for maintaining the confidentiality of your master credentials.',
          ),
          _buildBullet(
            lead: 'Device Security:',
            body:
                'You must ensure that the mobile device running b2auth is secure. BETA is not liable for unauthorized access resulting from a lost, stolen, or compromised device.',
          ),
          _buildBullet(
            lead: 'True Identity:',
            body:
                'You agree to provide accurate information during the KYC/Verification process required for the BETA ecosystem.',
            isLast: true,
          ),
        ],
      ),
      _buildSectionCard(
        isMobile: isMobile,
        title: '3. Data Privacy & Compliance',
        children: [
          _buildBullet(
            lead: 'Consent:',
            body:
                'By using b2auth, you grant BETA the right to process biometric data, if enabled, and device metadata solely for authentication purposes.',
          ),
          _buildBullet(
            lead: 'No Third-Party Sharing:',
            body:
                'BETA will never sell your authentication logs or identity data to third-party advertisers.',
          ),
          _buildBullet(
            lead: 'Data Erasure:',
            body:
                'Users can request account deletion via accounts.beta-softnet.com, which will revoke all b2auth permissions.',
            isLast: true,
          ),
        ],
      ),
      _buildSectionCard(
        isMobile: isMobile,
        title: '4. Intellectual Property',
        children: [
          _buildParagraph(
            'The "b2auth" name, logo, and proprietary authentication algorithms are the exclusive property of Beta Softnet (OPC) Pvt Ltd. Any attempt to reverse-engineer the b2auth protocol is strictly prohibited and may lead to legal action.',
          ),
        ],
      ),
      _buildSectionCard(
        isMobile: isMobile,
        title: '5. Limitation of Liability',
        children: [
          _buildParagraph(
            'While b2auth employs high-level encryption, BETA does not guarantee that the service will be 100% error-free or immune to sophisticated cyber-attacks. BETA shall not be liable for any indirect, incidental, or consequential damages arising from the use or inability to use the app.',
          ),
          const SizedBox(height: 14),
          _buildParagraph(
            'When a user accepts the Terms and Conditions on b2auth, that acceptance may be reflected across BNXMail and Cliks via the accounts.beta-softnet.com database as centralized consent.',
          ),
          const SizedBox(height: 14),
          _buildParagraph(
            'In case of a security breach, BETA reserves the right to temporarily freeze the linked Cliks Wallet to protect user funds.',
          ),
        ],
      ),
    ];
  }

  Widget _buildSectionCard({
    required bool isMobile,
    required String title,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 20),
      padding: EdgeInsets.all(isMobile ? 20 : 28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: MacOsTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: isMobile ? 17 : 19,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF0F172A),
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  Widget _buildParagraph(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 14.5,
        color: Color(0xFF334155),
        height: 1.65,
      ),
    );
  }

  Widget _buildBullet({
    String? lead,
    required String body,
    bool isLast = false,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 8, right: 10),
            child: CircleAvatar(
              radius: 2.2,
              backgroundColor: Color(0xFF475569),
            ),
          ),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: const TextStyle(
                  fontSize: 14.5,
                  color: Color(0xFF334155),
                  height: 1.6,
                ),
                children: [
                  if (lead != null)
                    TextSpan(
                      text: '$lead ',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  TextSpan(text: body),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
