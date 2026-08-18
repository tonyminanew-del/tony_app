import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthService {
  AuthService._();

  static final AuthService instance = AuthService._();

  final FirebaseAuth _auth = FirebaseAuth.instance;

  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;

  bool _initialized = false;

  Stream<User?> get authStateChanges {
    return _auth.authStateChanges();
  }

  User? get currentUser {
    return _auth.currentUser;
  }

  Future<void> _initializeGoogle() async {
    if (_initialized) return;

    await _googleSignIn.initialize();

    _initialized = true;
  }

  Future<UserCredential> signInWithGoogle() async {
    try {
      await _initializeGoogle();

      final GoogleSignInAccount googleUser =
          await _googleSignIn.authenticate();

      final GoogleSignInAuthentication googleAuth =
          googleUser.authentication;

      final String? idToken = googleAuth.idToken;

      if (idToken == null) {
        throw Exception(
          'لم يتم الحصول على Google ID Token.',
        );
      }

      final OAuthCredential credential =
          GoogleAuthProvider.credential(
        idToken: idToken,
      );

      final UserCredential userCredential =
          await _auth.signInWithCredential(
        credential,
      );

      final User? user = userCredential.user;

      if (user == null) {
        throw FirebaseAuthException(
          code: 'user-null',
          message: 'تعذر الحصول على بيانات المستخدم.',
        );
      }

      return userCredential;
    } on GoogleSignInException catch (e) {
      throw Exception(
        'فشل تسجيل الدخول باستخدام Google: ${e.code}',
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

  Future<void> deleteAccount() async {
    try {
      final User? user = _auth.currentUser;

      if (user == null) {
        return;
      }

      await user.delete();
    } on FirebaseAuthException catch (e) {
      throw Exception(
        e.message ?? 'تعذر حذف الحساب.',
      );
    } catch (e) {
      throw Exception(
        'حدث خطأ أثناء حذف الحساب: $e',
      );
    }
  }
}