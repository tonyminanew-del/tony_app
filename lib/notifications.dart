import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';

class NotificationsService {
  NotificationsService._();

  static final NotificationsService instance =
      NotificationsService._();

  static const String appId =
      '4a6b7a1f-fd39-4f71-9bd7-795e7d8d04c4';

  final FirebaseAuth _auth =
      FirebaseAuth.instance;

  final FirebaseFirestore _firestore =
      FirebaseFirestore.instance;

  bool _initialized = false;

  // ==========================================================
  // INITIALIZE
  // ==========================================================

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }

    try {
      OneSignal.Debug.setLogLevel(
        OSLogLevel.verbose,
      );

      OneSignal.initialize(
        appId,
      );

      final bool permission =
          await OneSignal.Notifications
              .requestPermission(true);

      debugPrint(
        'OneSignal permission: $permission',
      );

      OneSignal.Notifications
          .addClickListener(
        (event) {
          debugPrint(
            'Notification clicked: '
            '${event.notification.notificationId}',
          );
        },
      );

      OneSignal.User.pushSubscription
          .addObserver(
        (state) async {
          debugPrint(
            'Subscription ID: '
            '${state.current.id}',
          );

          debugPrint(
            'Push Token: '
            '${state.current.token}',
          );

          await savePushData();
        },
      );

      _initialized = true;

      debugPrint(
        'ONESIGNAL INITIALIZED SUCCESSFULLY',
      );

      if (_auth.currentUser != null) {
        await syncCurrentUser();
      }
    } catch (e, stackTrace) {
      debugPrint(
        'OneSignal initialization error: $e',
      );

      debugPrint(
        stackTrace.toString(),
      );
    }
  }

  // ==========================================================
  // LOGIN ONESIGNAL USER
  // ==========================================================

  Future<void> syncCurrentUser() async {
    try {
      final User? user =
          _auth.currentUser;

      if (user == null) {
        return;
      }

      final String uid =
          user.uid;

      await OneSignal.login(
        uid,
      );

      await OneSignal.User.addTags(
        {
          'firebase_uid': uid,
          'email': user.email ?? '',
        },
      );

      await savePushData();

      debugPrint(
        'OneSignal synced with Firebase UID: $uid',
      );
    } catch (e) {
      debugPrint(
        'syncCurrentUser error: $e',
      );
    }
  }

  // ==========================================================
  // SAVE DATA
  // ==========================================================

  Future<void> savePushData() async {
    try {
      final User? user =
          _auth.currentUser;

      if (user == null) {
        return;
      }

      final String uid =
          user.uid;

      await _firestore
          .collection('users')
          .doc(uid)
          .set(
        {
          'oneSignalSubscriptionId':
              OneSignal
                  .User
                  .pushSubscription
                  .id,

          'oneSignalPushToken':
              OneSignal
                  .User
                  .pushSubscription
                  .token,

          'oneSignalOptedIn':
              OneSignal
                  .User
                  .pushSubscription
                  .optedIn,

          'notificationUpdatedAt':
              FieldValue.serverTimestamp(),
        },
        SetOptions(
          merge: true,
        ),
      );

      debugPrint(
        'OneSignal data saved to Firestore.',
      );
    } catch (e) {
      debugPrint(
        'savePushData error: $e',
      );
    }
  }

  // ==========================================================
  // LOGOUT
  // ==========================================================

  Future<void> logout() async {
    try {
      await OneSignal.logout();
    } catch (e) {
      debugPrint(
        'OneSignal logout error: $e',
      );
    }
  }

  // ==========================================================
  // GETTERS
  // ==========================================================

  String? get subscriptionId =>
      OneSignal
          .User
          .pushSubscription
          .id;

  String? get pushToken =>
      OneSignal
          .User
          .pushSubscription
          .token;

  bool? get optedIn =>
      OneSignal
          .User
          .pushSubscription
          .optedIn;
}

/// ============================================================
/// NOTIFICATIONS PAGE
/// ============================================================

class NotificationsPage
    extends StatelessWidget {

  const NotificationsPage({
    super.key,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    return const Directionality(
      textDirection:
          TextDirection.rtl,

      child: Scaffold(
        backgroundColor:
            Color(0xFF080C14),

        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisAlignment:
                  MainAxisAlignment.center,

              children: [

                Icon(
                  Icons
                      .notifications_active_rounded,

                  size: 80,

                  color:
                      Colors.blueAccent,
                ),

                SizedBox(
                  height: 20,
                ),

                Text(
                  'الإشعارات',

                  style:
                      TextStyle(
                    color:
                        Colors.white,

                    fontSize:
                        25,

                    fontWeight:
                        FontWeight.w900,
                  ),
                ),

                SizedBox(
                  height: 10,
                ),

                Text(
                  'ستظهر هنا إشعارات الرسائل الجديدة',

                  style:
                      TextStyle(
                    color:
                        Colors.white54,

                    fontSize:
                        14,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}