import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_xi/services/auth_service.dart';
import 'package:shared_xi/services/game_error.dart';
import 'package:shared_xi/widgets/energy_sheet.dart';

void main() {
  test('an unexplained failure keeps the generic line and adds a short code', () {
    expect(
      gameErrorMessage(FirebaseFunctionsException(code: 'internal', message: 'boom')),
      'İşlem tamamlanamadı. Güncel oyun durumunu almak için tekrar dene. (Kod: internal)',
    );
    expect(gameErrorMessage(const FormatException('x')), endsWith('(Kod: FormatException)'));
    // A server message a player can read is shown as it is, with no code.
    expect(
      gameErrorMessage(FirebaseFunctionsException(code: 'invalid-argument', message: 'Bu kelimeyi zaten denedin.')),
      'Bu kelimeyi zaten denedin.',
    );
  });

  test('raw Firebase status strings are sanitized instead of leaking to players', () {
    const unauthMsg = 'Oturum doğrulanamadı. Geri dönüp hesabınla yeniden giriş yap.';
    expect(
      gameErrorMessage(FirebaseFunctionsException(code: 'unauthenticated', message: 'Unauthenticated')),
      unauthMsg,
    );
    expect(
      energyError(FirebaseFunctionsException(code: 'unauthenticated', message: 'Unauthenticated')),
      unauthMsg,
    );
    expect(
      gameErrorMessage(FirebaseFunctionsException(code: 'permission-denied', message: 'Permission denied')),
      'Bu oturum için erişim doğrulanamadı. Uygulamanın güncel sürümüyle yeniden giriş yap.',
    );
    expect(
      gameErrorMessage(FirebaseFunctionsException(code: 'not-found', message: 'NOT_FOUND')),
      'Oyun servisine şu anda ulaşılamıyor. Daha sonra tekrar dene.',
    );
    expect(
      gameErrorMessage(FirebaseFunctionsException(code: 'not-found', message: 'Not found')),
      'Oyun servisine şu anda ulaşılamıyor. Daha sonra tekrar dene.',
    );
    expect(
      gameErrorMessage(FirebaseFunctionsException(code: 'not-found', message: 'Devam edilebilir oturum yok.')),
      'Devam edilebilir oturum yok.',
    );
    expect(
      gameErrorMessage(FirebaseFunctionsException(code: 'failed-precondition', message: 'Failed precondition')),
      endsWith('(Kod: failed-precondition)'),
    );
    expect(
      gameErrorMessage(FirebaseFunctionsException(code: 'failed-precondition', message: 'Enerjin yetersiz.')),
      'Enerjin yetersiz.',
    );
    expect(
      gameErrorMessage(FirebaseFunctionsException(code: 'unavailable', message: 'Unavailable')),
      'Bağlantı tamamlanamadı. İnternetini kontrol edip tekrar dene. Gönderilmiş bir yanıt varsa yeniden bağlanınca durumu kontrol edilir.',
    );
  });

  test('Google Sign-In and Firebase Auth exceptions map to safe Turkish messages', () {
    final clientConfig = AuthService.describeGoogleSignInError(
      const GoogleSignInException(
        code: GoogleSignInExceptionCode.clientConfigurationError,
        description: 'Missing client id',
      ),
    );
    final providerConfig = AuthService.describeGoogleSignInError(
      const GoogleSignInException(
        code: GoogleSignInExceptionCode.providerConfigurationError,
        description: 'SHA-1 mismatch',
      ),
    );
    final consoleCancel = AuthService.describeGoogleSignInError(
      const GoogleSignInException(
        code: GoogleSignInExceptionCode.canceled,
        description: '[28444] Developer console is not set up correctly.',
      ),
    );
    final interrupted = AuthService.describeGoogleSignInError(
      const GoogleSignInException(
        code: GoogleSignInExceptionCode.interrupted,
        description: 'Flow interrupted',
      ),
    );
    final unknown = AuthService.describeGoogleSignInError(
      const GoogleSignInException(
        code: GoogleSignInExceptionCode.unknownError,
        description: 'Unexpected native failure',
      ),
    );

    expect(clientConfig, isNotEmpty);
    expect(clientConfig, isNot(contains('Missing client id')));
    expect(providerConfig, clientConfig);
    expect(consoleCancel, clientConfig);
    expect(interrupted, isNotEmpty);
    expect(interrupted, isNot(contains('Flow interrupted')));
    expect(unknown, isNotEmpty);
    expect(unknown, isNot(contains('Unexpected native failure')));

    final authCases = <FirebaseAuthException, String>{
      FirebaseAuthException(code: 'network-request-failed', message: 'Network error'): 'Network error',
      FirebaseAuthException(code: 'invalid-credential', message: 'Malformed credential'): 'Malformed credential',
      FirebaseAuthException(code: 'user-disabled', message: 'Disabled user'): 'Disabled user',
      FirebaseAuthException(code: 'too-many-requests', message: 'Too many requests'): 'Too many requests',
    };
    for (final entry in authCases.entries) {
      final msg = AuthService.describeGoogleSignInError(entry.key);
      expect(msg, isNotEmpty);
      expect(msg, isNot(contains(entry.value)));
    }
  });
}
