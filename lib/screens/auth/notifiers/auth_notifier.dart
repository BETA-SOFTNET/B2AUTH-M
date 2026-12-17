import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/local_storage_service.dart';
import '../../../manage_account_api_bundle/core/network/token_service.dart';

class AuthState {
  final bool isLoggedIn;
  final String? activeEmail;
  final String? accessToken;
  final String? tempToken;

  AuthState({
    this.isLoggedIn = false,
    this.activeEmail,
    this.accessToken,
    this.tempToken,
  });

  AuthState copyWith({
    bool? isLoggedIn,
    String? activeEmail,
    String? accessToken,
    String? tempToken,
  }) {
    return AuthState(
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      activeEmail: activeEmail ?? this.activeEmail,
      accessToken: accessToken ?? this.accessToken,
      tempToken: tempToken ?? this.tempToken,
    );
  }
}

class AuthNotifier with ChangeNotifier {
  AuthState _state = AuthState();

  AuthNotifier() {
    _loadPersistedAuth();
  }

  AuthState get state => _state;
  bool get isLoggedIn => _state.isLoggedIn;
  String? get accessToken => _state.accessToken;
  String? get tempToken => _state.tempToken;
  String? get activeEmail => _state.activeEmail;

  void _loadPersistedAuth() {
    final token = LocalStorageService.getString('access_token');
    final email = LocalStorageService.getString('active_email');
    if (token != null && token.isNotEmpty) {
      _state = AuthState(
        isLoggedIn: true,
        accessToken: token,
        activeEmail: email,
      );
      notifyListeners();
    }
  }

  void login() {
    _state = _state.copyWith(isLoggedIn: true);
    notifyListeners();
  }

  void setTempToken(String tempToken, String email) {
    _state = _state.copyWith(tempToken: tempToken, activeEmail: email);
    LocalStorageService.setString('temp_token', tempToken);
    LocalStorageService.setString('active_email', email);
    notifyListeners();
  }

  void loginSuccess({required String accessToken, required String email}) {
    _state = AuthState(
      isLoggedIn: true,
      accessToken: accessToken,
      activeEmail: email,
    );
    LocalStorageService.setString('access_token', accessToken);
    LocalStorageService.setString('active_email', email);
    notifyListeners();
  }

  Future<void> logout() async {
    _state = AuthState(isLoggedIn: false);
    LocalStorageService.remove('access_token');
    LocalStorageService.remove('temp_token');
    LocalStorageService.remove('active_email');
    await TokenService.clearAll();
    notifyListeners();
  }
}

class RiverpodAuthNotifier extends StateNotifier<AuthState> {
  RiverpodAuthNotifier() : super(AuthState());

  void login({String? accessToken, String? email}) {
    state = state.copyWith(
      isLoggedIn: true,
      accessToken: accessToken ?? state.accessToken,
      activeEmail: email ?? state.activeEmail,
    );
  }

  Future<void> logout() async {
    await TokenService.clearAll();
    state = state.copyWith(isLoggedIn: false);
  }
}

final authProvider = StateNotifierProvider<RiverpodAuthNotifier, AuthState>((
  ref,
) {
  return RiverpodAuthNotifier();
});
