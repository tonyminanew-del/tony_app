import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// ============================================================
/// AUTH SERVICE
/// Firebase Authentication + Google Sign-In
/// ============================================================

class AuthService {
  AuthService._();

  static final AuthService instance =
      AuthService._();

  final FirebaseAuth _auth =
      FirebaseAuth.instance;

  final GoogleSignIn _googleSignIn =
      GoogleSignIn.instance;

  bool _initialized = false;

  /// ==========================================================
  /// AUTH STATE
  /// ==========================================================

  Stream<User?> get authStateChanges =>
      _auth.authStateChanges();

  /// ==========================================================
  /// CURRENT USER
  /// ==========================================================

  User? get currentUser =>
      _auth.currentUser;

  /// ==========================================================
  /// GOOGLE SIGN IN
  /// ==========================================================

  Future<UserCredential> signInWithGoogle() async {
    try {
      // --------------------------------------------------------
      // Initialize Google Sign-In
      // --------------------------------------------------------

      if (!_initialized) {
        await _googleSignIn.initialize();

        _initialized = true;
      }

      // --------------------------------------------------------
      // Authenticate with Google
      // --------------------------------------------------------

      final GoogleSignInAccount googleUser =
          await _googleSignIn.authenticate();

      // --------------------------------------------------------
      // Google authentication
      // --------------------------------------------------------

      final GoogleSignInAuthentication googleAuth =
          googleUser.authentication;

      // --------------------------------------------------------
      // Firebase credential
      // --------------------------------------------------------

      final OAuthCredential credential =
          GoogleAuthProvider.credential(
        idToken:
            googleAuth.idToken,
      );

      // --------------------------------------------------------
      // Firebase sign in
      // --------------------------------------------------------

      final UserCredential userCredential =
          await _auth.signInWithCredential(
        credential,
      );

      // --------------------------------------------------------
      // Make sure user exists
      // --------------------------------------------------------

      final User? user =
          userCredential.user;

      if (user == null) {
        throw FirebaseAuthException(
          code: 'user-null',
          message:
              'تعذر الحصول على بيانات المستخدم.',
        );
      }

      return userCredential;
    } on GoogleSignInException catch (e) {
      throw Exception(
        'Google Sign-In failed: ${e.code}',
      );
    } on FirebaseAuthException catch (e) {
      throw Exception(
        e.message ??
            'حدث خطأ أثناء تسجيل الدخول باستخدام Firebase.',
      );
    } catch (e) {
      throw Exception(
        'حدث خطأ أثناء تسجيل الدخول: $e',
      );
    }
  }

  /// ==========================================================
  /// SIGN OUT
  /// ==========================================================

  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();

      await _auth.signOut();
    } catch (e) {
      throw Exception(
        'حدث خطأ أثناء تسجيل الخروج: $e',
      );
    }
  }

  /// ==========================================================
  /// DELETE ACCOUNT
  /// ==========================================================

  Future<void> deleteAccount() async {
    try {
      final User? user =
          _auth.currentUser;

      if (user == null) {
        return;
      }

      await user.delete();
    } on FirebaseAuthException catch (e) {
      throw Exception(
        e.message ??
            'تعذر حذف الحساب.',
      );
    } catch (e) {
      throw Exception(
        'حدث خطأ أثناء حذف الحساب: $e',
      );
    }
  }
}