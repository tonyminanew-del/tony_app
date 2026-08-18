const {
  onDocumentCreated,
  onDocumentWritten,
} = require("firebase-functions/v2/firestore");

const {
  onRequest,
} = require("firebase-functions/v2/https");

const {
  setGlobalOptions,
  defineSecret,
} = require("firebase-functions");

const {
  initializeApp,
} = require("firebase-admin/app");

const {
  getFirestore,
  FieldValue,
} = require("firebase-admin/firestore");

const {
  getMessaging,
} = require("firebase-admin/messaging");


// ============================================================
// GLOBAL OPTIONS
// ============================================================

setGlobalOptions({
  maxInstances: 10,
});


// ============================================================
// FIREBASE
// ============================================================

initializeApp();

const db = getFirestore();

const messaging = getMessaging();


// ============================================================
// ONESIGNAL SECRET
// ============================================================
//
// المفتاح السري لا نضعه داخل Flutter.
// يتم تخزينه في Firebase Secret Manager.
//

const ONE_SIGNAL_API_KEY =
  defineSecret("ONE_SIGNAL_API_KEY");


// ============================================================
// ONESIGNAL APP ID
// ============================================================

const ONE_SIGNAL_APP_ID =
  "4a6b7a1f-fd39-4f71-9bd7-795e7d8d04c4";


// ============================================================
// SEND WELCOME NOTIFICATION
// ============================================================
//
// هذه الدالة تراقب users/{uid}.
//
// عندما يظهر OneSignal Subscription ID
// ولم يتم إرسال رسالة الترحيب من قبل
// يتم إرسال:
//
// "تم تسجيلك في برنامج الكنيسة بنجاح ❤️"
//
// ============================================================

exports.sendWelcomeNotification =
  onDocumentWritten(
    {
      document: "users/{uid}",
      secrets: [ONE_SIGNAL_API_KEY],
    },

    async (event) => {
      try {
        const uid =
          event.params.uid;

        const after =
          event.data?.after;

        if (!after || !after.exists) {
          console.log(
            "User document does not exist.",
          );

          return;
        }

        const userData =
          after.data();

        console.log(
          "=================================",
        );

        console.log(
          "USER DOCUMENT CHANGED",
        );

        console.log(
          "UID:",
          uid,
        );

        console.log(
          "=================================",
        );


        // ======================================================
        // هل أرسلنا رسالة الترحيب من قبل؟
        // ======================================================

        if (
          userData.welcomeNotificationSent === true
        ) {
          console.log(
            "Welcome notification already sent.",
          );

          return;
        }


        // ======================================================
        // OneSignal Subscription ID
        // ======================================================

        const subscriptionId =
          userData.oneSignalSubscriptionId;


        // ======================================================
        // لم يصل OneSignal بعد
        // ======================================================

        if (
          !subscriptionId ||
          typeof subscriptionId !== "string" ||
          subscriptionId.trim().length === 0
        ) {
          console.log(
            "No OneSignal subscription yet.",
          );

          return;
        }


        console.log(
          "OneSignal Subscription:",
          subscriptionId,
        );


        // ======================================================
        // ONE SIGNAL REQUEST
        // ======================================================

        const apiKey =
          ONE_SIGNAL_API_KEY.value();


        const response =
          await fetch(
            "https://api.onesignal.com/notifications",
            {
              method: "POST",

              headers: {
                "Content-Type":
                  "application/json",

                Authorization:
                  `Key ${apiKey}`,
              },

              body: JSON.stringify({
                app_id:
                  ONE_SIGNAL_APP_ID,

                include_subscription_ids: [
                  subscriptionId,
                ],

                target_channel:
                  "push",

                headings: {
                  ar:
                    "Tony App",
                  en:
                    "Tony App",
                },

                contents: {
                  ar:
                    "تم تسجيلك في برنامج الكنيسة بنجاح ❤️",
                  en:
                    "You have been successfully registered in the church program ❤️",
                },

                data: {
                  type:
                    "welcome",

                  screen:
                    "home",

                  uid:
                    uid,
                },

                android_sound:
                  "default",

                android_visibility:
                  1,

                android_accent_color:
                  "FF2196F3",
              }),
            },
          );


        const result =
          await response.json();


        console.log(
          "OneSignal response:",
          result,
        );


        // ======================================================
        // FAILED
        // ======================================================

        if (!response.ok) {
          console.error(
            "OneSignal notification failed.",
          );

          console.error(
            result,
          );

          return;
        }


        // ======================================================
        // SUCCESS
        // ======================================================

        console.log(
          "=================================",
        );

        console.log(
          "WELCOME NOTIFICATION SENT",
        );

        console.log(
          "UID:",
          uid,
        );

        console.log(
          "Subscription:",
          subscriptionId,
        );

        console.log(
          "=================================",
        );


        // ======================================================
        // MARK AS SENT
        // ======================================================

        await after.ref.set(
          {
            welcomeNotificationSent:
              true,

            welcomeNotificationSentAt:
              FieldValue.serverTimestamp(),

            welcomeNotificationId:
              result.id || null,
          },
          {
            merge: true,
          },
        );


      } catch (error) {

        console.error(
          "=================================",
        );

        console.error(
          "WELCOME NOTIFICATION ERROR",
        );

        console.error(
          error,
        );

        console.error(
          "=================================",
        );
      }
    },
  );


// ============================================================
// CHAT MESSAGE NOTIFICATION
// ============================================================
//
// الكود القديم بتاعك يفضل شغال كما هو.
// يستخدم FCM Tokens.
// ============================================================

exports.sendMessageNotification =
  onDocumentCreated(
    "service_group/main/messages/{messageId}",

    async (event) => {

      try {

        const snapshot =
          event.data;

        if (!snapshot) {

          console.log(
            "No message snapshot.",
          );

          return;
        }


        const message =
          snapshot.data();


        console.log(
          "=================================",
        );

        console.log(
          "NEW MESSAGE",
        );

        console.log(
          message,
        );

        console.log(
          "=================================",
        );


        // ======================================================
        // MESSAGE DATA
        // ======================================================

        const senderId =
          String(
            message.senderId || "",
          );


        const senderName =
          String(
            message.senderName ||
              "مستخدم",
          );


        const type =
          String(
            message.type ||
              "text",
          );


        let body = "";


        switch (type) {

          case "text":

            body =
              String(
                message.text ||
                  "رسالة جديدة",
              );

            break;


          case "image":

            body =
              "📷 أرسل صورة";

            break;


          case "video":

            body =
              "🎥 أرسل فيديو";

            break;


          case "voice":

            body =
              "🎤 أرسل رسالة صوتية";

            break;


          case "file":

            body =
              "📎 أرسل ملف";

            break;


          default:

            body =
              "رسالة جديدة";
        }


        // ======================================================
        // USERS
        // ======================================================

        const usersSnapshot =
          await db
            .collection("users")
            .get();


        const tokens = [];


        for (
          const userDoc
            of usersSnapshot.docs
        ) {

          // ----------------------------------------------------
          // لا ترسل لصاحب الرسالة
          // ----------------------------------------------------

          if (
            userDoc.id === senderId
          ) {
            continue;
          }


          const userData =
            userDoc.data();


          const token =
            userData.fcmToken;


          if (
            token &&
            typeof token === "string" &&
            token.trim().length > 0
          ) {

            tokens.push(
              token.trim(),
            );
          }
        }


        // ======================================================
        // NO TOKENS
        // ======================================================

        if (
          tokens.length === 0
        ) {

          console.log(
            "No FCM tokens found.",
          );

          return;
        }


        console.log(
          `Sending notification to ${tokens.length} users.`,
        );


        // ======================================================
        // SEND FCM
        // ======================================================

        const response =
          await messaging
            .sendEachForMulticast({

              tokens:
                tokens,

              notification: {

                title:
                  senderName,

                body:
                  body,
              },


              data: {

                type:
                  "chat",

                chatId:
                  "main",

                senderId:
                  senderId,

                senderName:
                  senderName,

                messageId:
                  snapshot.id,
              },


              android: {

                priority:
                  "high",

                notification: {

                  channelId:
                    "tony_messages",

                  sound:
                    "default",

                  defaultSound:
                    true,

                  defaultVibrateTimings:
                    true,

                  notificationPriority:
                    "PRIORITY_HIGH",
                },
              },
            });


        console.log(
          "=================================",
        );

        console.log(
          "Notifications sent:",
          response.successCount,
        );

        console.log(
          "Notifications failed:",
          response.failureCount,
        );

        console.log(
          "=================================",
        );


        // ======================================================
        // DELETE INVALID TOKENS
        // ======================================================

        for (
          let i = 0;
          i < response.responses.length;
          i++
        ) {

          const result =
            response.responses[i];


          if (
            !result.success
          ) {

            const errorCode =
              result.error?.code;


            console.log(
              "FCM error:",
              errorCode,
            );


            if (
              errorCode ===
                "messaging/registration-token-not-registered" ||

              errorCode ===
                "messaging/invalid-registration-token"
            ) {

              const badToken =
                tokens[i];


              const badUsersSnapshot =
                await db
                  .collection("users")
                  .where(
                    "fcmToken",
                    "==",
                    badToken,
                  )
                  .get();


              for (
                const badUser
                  of badUsersSnapshot.docs
              ) {

                await badUser.ref.set(
                  {

                    fcmToken:
                      FieldValue.delete(),

                    fcmUpdatedAt:
                      FieldValue.delete(),
                  },

                  {
                    merge:
                      true,
                  },
                );
              }
            }
          }
        }


        console.log(
          "Notification process completed.",
        );


      } catch (error) {

        console.error(
          "=================================",
        );

        console.error(
          "NOTIFICATION FUNCTION ERROR",
        );

        console.error(
          error,
        );

        console.error(
          "=================================",
        );
      }
    },
  );