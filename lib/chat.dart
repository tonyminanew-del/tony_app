import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:just_audio/just_audio.dart';
import 'package:record/record.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage>
    with WidgetsBindingObserver {
  // ============================================================
  // Firebase
  // ============================================================

  final FirebaseFirestore _firestore =
      FirebaseFirestore.instance;

  final FirebaseAuth _auth =
      FirebaseAuth.instance;

  // ============================================================
  // Controllers
  // ============================================================

  final TextEditingController _messageController =
      TextEditingController();

  final ScrollController _scrollController =
      ScrollController();

  final ImagePicker _picker =
      ImagePicker();

  final AudioRecorder _recorder =
      AudioRecorder();

  final AudioPlayer _audioPlayer =
      AudioPlayer();

  // ============================================================
  // Timers
  // ============================================================

  Timer? _onlineTimer;
  Timer? _recordTimer;

  // ============================================================
  // States
  // ============================================================

  bool _sending = false;
  bool _uploading = false;

  bool _recording = false;
  bool _recordPaused = false;

  bool _loadingOlder = false;
  bool _hasMoreMessages = true;

  // ============================================================
  // Reply
  // ============================================================

  String? _replyingTo;
  String? _replyingToText;
  String? _replyingToSender;
  String? _replyingToType;

  // ============================================================
  // Audio
  // ============================================================

  String? _playingMessageId;
  String? _recordPath;

  Duration _recordDuration =
      Duration.zero;

  // ============================================================
  // Pagination
  // ============================================================

  DocumentSnapshot<Map<String, dynamic>>?
      _oldestDocument;

  final List<
      DocumentSnapshot<Map<String, dynamic>>> _olderMessages = [];

  final Set<String> _seenMarked = {};

  static const int _pageSize = 30;

  // ============================================================
  // Cloudinary
  // ============================================================

  static const String _cloudName =
      'zy9tcll7';

  static const String _fileUploadPreset =
      'file_chat';

  static const String _voiceUploadPreset =
      'voice_chat';

  // ============================================================
  // Messages Collection
  // ============================================================

  CollectionReference<Map<String, dynamic>>
      get _messagesCollection {
    return _firestore
        .collection('service_group')
        .doc('main')
        .collection('messages');
  }

  // ============================================================
  // Init
  // ============================================================

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance
        .addObserver(this);

    _setOnline();

    _onlineTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) {
        _setOnline();
      },
    );

    _scrollController.addListener(
      _scrollListener,
    );

    _messageController.addListener(
      _messageTextChanged,
    );
  }

  // ============================================================
  // Message Text Changed
  // ============================================================

  void _messageTextChanged() {
    if (!mounted) return;

    setState(() {});
  }

  // ============================================================
  // Dispose
  // ============================================================

  @override
  void dispose() {
    WidgetsBinding.instance
        .removeObserver(this);

    _onlineTimer?.cancel();
    _recordTimer?.cancel();

    _scrollController
        .removeListener(_scrollListener);

    _messageController
        .removeListener(_messageTextChanged);

    _messageController.dispose();
    _scrollController.dispose();

    _recorder.dispose();
    _audioPlayer.dispose();

    _setOffline();

    super.dispose();
  }

  // ============================================================
  // App Lifecycle
  // ============================================================

  @override
  void didChangeAppLifecycleState(
    AppLifecycleState state,
  ) {
    if (state ==
        AppLifecycleState.resumed) {
      _setOnline();
    } else if (state ==
            AppLifecycleState.paused ||
        state ==
            AppLifecycleState.inactive ||
        state ==
            AppLifecycleState.detached) {
      _setOffline();
    }
  }

  // ============================================================
  // Online
  // ============================================================

  Future<void> _setOnline() async {
    final User? user =
        _auth.currentUser;

    if (user == null) return;

    try {
      await _firestore
          .collection('users')
          .doc(user.uid)
          .set(
        {
          'online': true,
          'lastSeen':
              FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    } catch (e) {
      debugPrint(
        'Online error: $e',
      );
    }
  }

  // ============================================================
  // Offline
  // ============================================================

  Future<void> _setOffline() async {
    final User? user =
        _auth.currentUser;

    if (user == null) return;

    try {
      await _firestore
          .collection('users')
          .doc(user.uid)
          .set(
        {
          'online': false,
          'lastSeen':
              FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    } catch (e) {
      debugPrint(
        'Offline error: $e',
      );
    }
  }

  // ============================================================
  // Scroll Listener
  // ============================================================

  void _scrollListener() {
    if (!_scrollController
        .hasClients) {
      return;
    }

    if (_scrollController
            .position.pixels >=
        _scrollController
                .position.maxScrollExtent -
            250) {
      _loadOlderMessages();
    }
  }

  // ============================================================
  // Load Older Messages
  // ============================================================

  Future<void> _loadOlderMessages() async {
    if (_loadingOlder ||
        !_hasMoreMessages ||
        _oldestDocument == null) {
      return;
    }

    if (mounted) {
      setState(() {
        _loadingOlder = true;
      });
    }

    try {
      final QuerySnapshot<
              Map<String, dynamic>>
          snapshot =
          await _messagesCollection
              .orderBy(
                'createdAt',
                descending: true,
              )
              .startAfterDocument(
                _oldestDocument!,
              )
              .limit(_pageSize)
              .get();

      if (snapshot.docs.isEmpty) {
        _hasMoreMessages = false;
      } else {
        _olderMessages.addAll(
          snapshot.docs,
        );

        _oldestDocument =
            snapshot.docs.last;

        if (snapshot.docs.length <
            _pageSize) {
          _hasMoreMessages = false;
        }
      }
    } catch (e) {
      debugPrint(
        'Load older error: $e',
      );
    } finally {
      if (mounted) {
        setState(() {
          _loadingOlder = false;
        });
      }
    }
  }

  // ============================================================
  // User Data
  // ============================================================

  Future<Map<String, dynamic>>
      _getUserData(
    User user,
  ) async {
    try {
      final DocumentSnapshot<
              Map<String, dynamic>>
          doc =
          await _firestore
              .collection('users')
              .doc(user.uid)
              .get();

      return doc.data() ?? {};
    } catch (_) {
      return {};
    }
  }

  // ============================================================
  // User Photo
  // ============================================================

  String _getUserPhoto(
    Map<String, dynamic> data,
    User user,
  ) {
    return (
      data['profilePhotoUrl'] ??
          data['photoUrl'] ??
          data['googlePhotoUrl'] ??
          user.photoURL ??
          ''
    ).toString();
  }

  // ============================================================
  // User Name
  // ============================================================

  String _getUserName(
    Map<String, dynamic> data,
    User user,
  ) {
    return (
      data['name'] ??
          data['displayName'] ??
          user.displayName ??
          'خادم'
    ).toString();
  }

  // ============================================================
  // User Title
  // ============================================================

  String _getUserTitle(
    Map<String, dynamic> data,
  ) {
    return (
      data['title'] ?? ''
    ).toString();
  }

  // ============================================================
  // Send Text Message
  // ============================================================

  Future<void> _sendMessage() async {
    final String text =
        _messageController.text.trim();

    final User? user =
        _auth.currentUser;

    if (text.isEmpty ||
        user == null ||
        _sending) {
      return;
    }

    setState(() {
      _sending = true;
    });

    try {
      final Map<String, dynamic>
          userData =
          await _getUserData(user);

      await _messagesCollection.add({
        'type': 'text',
        'text': text,

        'senderId': user.uid,

        'senderName':
            _getUserName(
          userData,
          user,
        ),

        'senderTitle':
            _getUserTitle(
          userData,
        ),

        'senderPhoto':
            _getUserPhoto(
          userData,
          user,
        ),

        'createdAt':
            FieldValue.serverTimestamp(),

        'seenBy': [user.uid],

        'likes': <String>[],

        'reactions':
            <String, dynamic>{},

        'replyTo':
            _replyingTo,

        'replyToText':
            _replyingToText,

        'replyToSender':
            _replyingToSender,

        'replyToType':
            _replyingToType,
      });

      _messageController.clear();

      _clearReply();

      _scrollToBottom();
    } catch (e) {
      debugPrint(
        'Send message error: $e',
      );

      _showMessage(
        'حدث خطأ أثناء إرسال الرسالة',
      );
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
        });
      }
    }
  }

  // ============================================================
  // Cloudinary Upload
  // ============================================================

  Future<String?> _uploadToCloudinary({
    required File file,
    required String preset,
  }) async {
    try {
      final Uri url = Uri.parse(
        'https://api.cloudinary.com/v1_1/'
        '$_cloudName/auto/upload',
      );

      final http.MultipartRequest
          request =
          http.MultipartRequest(
        'POST',
        url,
      );

      request.fields[
              'upload_preset'] =
          preset;

      request.files.add(
        await http.MultipartFile
            .fromPath(
          'file',
          file.path,
        ),
      );

      final http.StreamedResponse
          response =
          await request.send();

      final String body =
          await response.stream
              .bytesToString();

      if (response.statusCode < 200 ||
          response.statusCode >= 300) {
        debugPrint(
          'Cloudinary response: $body',
        );
        return null;
      }

      final Map<String, dynamic>
          result =
          jsonDecode(body);

      return result['secure_url']
          ?.toString();
    } catch (e) {
      debugPrint(
        'Cloudinary error: $e',
      );

      return null;
    }
  }

  // ============================================================
  // Pick Image
  // ============================================================

  Future<void> _pickImage() async {
    if (_uploading) return;

    try {
      final XFile? picked =
          await _picker.pickImage(
        source:
            ImageSource.gallery,
        imageQuality: 88,
        maxWidth: 1800,
      );

      if (picked == null) {
        return;
      }

      await _sendFile(
        File(picked.path),
        type: 'image',
      );
    } catch (e) {
      debugPrint(
        'Pick image error: $e',
      );

      _showMessage(
        'حدث خطأ أثناء اختيار الصورة',
      );
    }
  }

  // ============================================================
  // Pick Video
  // ============================================================

  Future<void> _pickVideo() async {
    if (_uploading) return;

    try {
      final XFile? picked =
          await _picker.pickVideo(
        source:
            ImageSource.gallery,
      );

      if (picked == null) {
        return;
      }

      await _sendFile(
        File(picked.path),
        type: 'video',
      );
    } catch (e) {
      debugPrint(
        'Pick video error: $e',
      );

      _showMessage(
        'حدث خطأ أثناء اختيار الفيديو',
      );
    }
  }

  // ============================================================
  // Pick File
  // ============================================================

  Future<void> _pickFile() async {
    if (_uploading) return;

    try {
      final FilePickerResult?
          result =
          await FilePicker.platform
              .pickFiles();

      if (result == null ||
          result.files.single.path ==
              null) {
        return;
      }

      final PlatformFile picked =
          result.files.single;

      await _sendFile(
        File(picked.path!),
        type: 'file',
        fileName: picked.name,
      );
    } catch (e) {
      debugPrint(
        'Pick file error: $e',
      );

      _showMessage(
        'حدث خطأ أثناء اختيار الملف',
      );
    }
  }

  // ============================================================
  // Send File
  // ============================================================

  Future<void> _sendFile(
    File file, {
    required String type,
    String? fileName,
  }) async {
    final User? user =
        _auth.currentUser;

    if (user == null ||
        _uploading) {
      return;
    }

    setState(() {
      _uploading = true;
    });

    try {
      final String? url =
          await _uploadToCloudinary(
        file: file,
        preset: _fileUploadPreset,
      );

      if (url == null) {
        _showMessage(
          'فشل رفع الملف',
        );
        return;
      }

      final Map<String, dynamic>
          userData =
          await _getUserData(user);

      await _messagesCollection.add({
        'type': type,
        'text': '',
        'fileUrl': url,

        'fileName':
            fileName ??
                file.path
                    .split(
                      Platform
                          .pathSeparator,
                    )
                    .last,

        'senderId': user.uid,

        'senderName':
            _getUserName(
          userData,
          user,
        ),

        'senderTitle':
            _getUserTitle(
          userData,
        ),

        'senderPhoto':
            _getUserPhoto(
          userData,
          user,
        ),

        'createdAt':
            FieldValue.serverTimestamp(),

        'seenBy': [user.uid],

        'likes': <String>[],

        'reactions':
            <String, dynamic>{},

        'replyTo':
            _replyingTo,

        'replyToText':
            _replyingToText,

        'replyToSender':
            _replyingToSender,

        'replyToType':
            _replyingToType,
      });

      _clearReply();

      _scrollToBottom();
    } catch (e) {
      debugPrint(
        'Send file error: $e',
      );

      _showMessage(
        'حدث خطأ أثناء رفع الملف',
      );
    } finally {
      if (mounted) {
        setState(() {
          _uploading = false;
        });
      }
    }
  }

  // ============================================================
  // Start Recording
  // ============================================================

  Future<void> _startRecording() async {
    if (_recording ||
        _uploading) {
      return;
    }

    try {
      final bool hasPermission =
          await _recorder
              .hasPermission();

      if (!hasPermission) {
        _showMessage(
          'اسمح للتطبيق باستخدام الميكروفون',
        );
        return;
      }

      final Directory directory =
          Directory.systemTemp;

      final String path =
          '${directory.path}/voice_'
          '${DateTime.now().millisecondsSinceEpoch}'
          '.m4a';

      await _recorder.start(
        const RecordConfig(
          encoder:
              AudioEncoder.aacLc,
          bitRate: 128000,
          sampleRate: 44100,
        ),
        path: path,
      );

      _recordPath = path;

      _recordDuration =
          Duration.zero;

      _recordPaused = false;

      _recordTimer?.cancel();

      _recordTimer =
          Timer.periodic(
        const Duration(seconds: 1),
        (_) {
          if (!mounted) return;

          if (!_recordPaused) {
            setState(() {
              _recordDuration +=
                  const Duration(
                seconds: 1,
              );
            });
          }
        },
      );

      setState(() {
        _recording = true;
      });
    } catch (e) {
      debugPrint(
        'Start recording error: $e',
      );

      _showMessage(
        'حدث خطأ أثناء بدء التسجيل',
      );
    }
  }

  // ============================================================
  // Pause Recording
  // ============================================================

  Future<void> _pauseRecording() async {
    if (!_recording) return;

    try {
      if (_recordPaused) {
        await _recorder.resume();

        setState(() {
          _recordPaused = false;
        });
      } else {
        await _recorder.pause();

        setState(() {
          _recordPaused = true;
        });
      }
    } catch (e) {
      debugPrint(
        'Pause recording error: $e',
      );
    }
  }

  // ============================================================
  // Stop Recording
  // ============================================================

  Future<void> _stopRecording({
    bool send = true,
  }) async {
    if (!_recording) {
      return;
    }

    try {
      final String? path =
          await _recorder.stop();

      _recordTimer?.cancel();
      _recordTimer = null;

      setState(() {
        _recording = false;
        _recordPaused = false;
      });

      final String? finalPath =
          path ?? _recordPath;

      if (send &&
          finalPath != null &&
          finalPath.isNotEmpty) {
        await _sendVoice(
          File(finalPath),
        );
      }
    } catch (e) {
      debugPrint(
        'Stop recording error: $e',
      );

      _showMessage(
        'حدث خطأ أثناء إيقاف التسجيل',
      );
    }
  }

  // ============================================================
  // Cancel Recording
  // ============================================================

  Future<void> _cancelRecording() async {
    if (_recording) {
      try {
        await _recorder.stop();
      } catch (_) {}
    }

    _recordTimer?.cancel();
    _recordTimer = null;

    if (_recordPath != null) {
      try {
        final File file =
            File(_recordPath!);

        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _recording = false;
        _recordPaused = false;
        _recordPath = null;
        _recordDuration =
            Duration.zero;
      });
    }
  }

  // ============================================================
  // Send Voice
  // ============================================================

  Future<void> _sendVoice(
    File file,
  ) async {
    final User? user =
        _auth.currentUser;

    if (user == null) {
      return;
    }

    setState(() {
      _uploading = true;
    });

    final int duration =
        _recordDuration.inSeconds;

    try {
      final String? url =
          await _uploadToCloudinary(
        file: file,
        preset: _voiceUploadPreset,
      );

      if (url == null) {
        _showMessage(
          'فشل رفع التسجيل الصوتي',
        );
        return;
      }

      final Map<String, dynamic>
          userData =
          await _getUserData(user);

      await _messagesCollection.add({
        'type': 'voice',
        'text': '',
        'fileUrl': url,
        'duration': duration,

        'senderId': user.uid,

        'senderName':
            _getUserName(
          userData,
          user,
        ),

        'senderTitle':
            _getUserTitle(
          userData,
        ),

        'senderPhoto':
            _getUserPhoto(
          userData,
          user,
        ),

        'createdAt':
            FieldValue.serverTimestamp(),

        'seenBy': [user.uid],

        'likes': <String>[],

        'reactions':
            <String, dynamic>{},

        'replyTo':
            _replyingTo,

        'replyToText':
            _replyingToText,

        'replyToSender':
            _replyingToSender,

        'replyToType':
            _replyingToType,
      });

      try {
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {}

      _recordPath = null;

      _recordDuration =
          Duration.zero;

      _clearReply();

      _scrollToBottom();
    } catch (e) {
      debugPrint(
        'Send voice error: $e',
      );

      _showMessage(
        'حدث خطأ أثناء إرسال الصوت',
      );
    } finally {
      if (mounted) {
        setState(() {
          _uploading = false;
        });
      }
    }
  }

  // ============================================================
  // Mark Seen
  // ============================================================

  Future<void> _markMessageSeen(
    DocumentSnapshot<
            Map<String, dynamic>>
        message,
  ) async {
    final User? user =
        _auth.currentUser;

    if (user == null) return;

    final Map<String, dynamic>
        data =
        message.data() ?? {};

    final String senderId =
        (data['senderId'] ?? '')
            .toString();

    if (senderId == user.uid) {
      return;
    }

    if (_seenMarked
        .contains(message.id)) {
      return;
    }

    final List<dynamic> seenBy =
        List<dynamic>.from(
      data['seenBy'] ?? [],
    );

    if (seenBy.contains(
      user.uid,
    )) {
      _seenMarked.add(
        message.id,
      );
      return;
    }

    _seenMarked.add(
      message.id,
    );

    try {
      await message.reference
          .update({
        'seenBy':
            FieldValue.arrayUnion(
          [user.uid],
        ),
      });
    } catch (_) {
      _seenMarked.remove(
        message.id,
      );
    }
  }

  // ============================================================
  // Toggle Like
  // ============================================================

  Future<void> _toggleLike(
    DocumentSnapshot<
            Map<String, dynamic>>
        message,
  ) async {
    final User? user =
        _auth.currentUser;

    if (user == null) return;

    final Map<String, dynamic>
        data =
        message.data() ?? {};

    final List<dynamic> likes =
        List<dynamic>.from(
      data['likes'] ?? [],
    );

    try {
      if (likes.contains(
        user.uid,
      )) {
        await message.reference
            .update({
          'likes':
              FieldValue.arrayRemove(
            [user.uid],
          ),
        });
      } else {
        await message.reference
            .update({
          'likes':
              FieldValue.arrayUnion(
            [user.uid],
          ),
        });
      }
    } catch (e) {
      debugPrint(
        'Like error: $e',
      );
    }
  }

  // ============================================================
  // Reaction
  // ============================================================

  Future<void> _addReaction(
    DocumentSnapshot<
            Map<String, dynamic>>
        message,
    String emoji,
  ) async {
    final User? user =
        _auth.currentUser;

    if (user == null) return;

    try {
      await _firestore.runTransaction(
        (transaction) async {
          final DocumentSnapshot<
                  Map<String, dynamic>>
              snapshot =
              await transaction.get(
            message.reference,
          );

          final Map<String, dynamic>
              data =
              snapshot.data() ?? {};

          final Map<String, dynamic>
              reactions = {};

          final dynamic raw =
              data['reactions'];

          if (raw is Map) {
            raw.forEach(
              (key, value) {
                reactions[
                        key.toString()] =
                    value.toString();
              },
            );
          }

          reactions[user.uid] =
              emoji;

          transaction.update(
            message.reference,
            {
              'reactions': reactions,
            },
          );
        },
      );
    } catch (e) {
      debugPrint(
        'Reaction error: $e',
      );
    }
  }

  // ============================================================
  // Remove Reaction
  // ============================================================

  Future<void> _removeReaction(
    DocumentSnapshot<
            Map<String, dynamic>>
        message,
  ) async {
    final User? user =
        _auth.currentUser;

    if (user == null) return;

    try {
      await _firestore.runTransaction(
        (transaction) async {
          final DocumentSnapshot<
                  Map<String, dynamic>>
              snapshot =
              await transaction.get(
            message.reference,
          );

          final Map<String, dynamic>
              data =
              snapshot.data() ?? {};

          final Map<String, dynamic>
              reactions = {};

          final dynamic raw =
              data['reactions'];

          if (raw is Map) {
            raw.forEach(
              (key, value) {
                if (key.toString() !=
                    user.uid) {
                  reactions[
                          key.toString()] =
                      value.toString();
                }
              },
            );
          }

          transaction.update(
            message.reference,
            {
              'reactions': reactions,
            },
          );
        },
      );
    } catch (_) {}
  }

  // ============================================================
  // Delete Message
  // ============================================================

  Future<void> _deleteMessage(
    DocumentSnapshot<
            Map<String, dynamic>>
        message,
  ) async {
    final User? user =
        _auth.currentUser;

    if (user == null) return;

    final Map<String, dynamic>
        data =
        message.data() ?? {};

    if (data['senderId'] !=
        user.uid) {
      _showMessage(
        'يمكنك حذف رسائلك فقط',
      );
      return;
    }

    final bool? confirm =
        await showDialog<bool>(
      context: context,
      builder: (_) {
        return AlertDialog(
          backgroundColor:
              const Color(
            0xFF111927,
          ),
          title: const Text(
            'حذف الرسالة',
            style: TextStyle(
              color: Colors.white,
            ),
          ),
          content: const Text(
            'هل تريد حذف هذه الرسالة؟',
            style: TextStyle(
              color: Colors.white70,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(
                  context,
                  false,
                );
              },
              child:
                  const Text('إلغاء'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(
                  context,
                  true,
                );
              },
              child: const Text(
                'حذف',
                style: TextStyle(
                  color:
                      Colors.redAccent,
                ),
              ),
            ),
          ],
        );
      },
    );

    if (confirm != true) {
      return;
    }

    try {
      await message.reference
          .delete();

      _showMessage(
        'تم حذف الرسالة',
      );
    } catch (e) {
      _showMessage(
        'حدث خطأ أثناء حذف الرسالة',
      );
    }
  }

  // ============================================================
  // Emoji Picker
  // ============================================================

  void _showEmojiPicker(
    DocumentSnapshot<
            Map<String, dynamic>>
        message,
  ) {
    const List<String> emojis = [
      '❤️',
      '👍',
      '😂',
      '😍',
      '😢',
      '😮',
      '👏',
      '🙏',
      '🔥',
      '😊',
      '🤣',
      '🥰',
      '😘',
      '😎',
      '💯',
      '🎉',
      '❤️‍🔥',
      '✨',
    ];

    showModalBottomSheet<void>(
      context: context,
      backgroundColor:
          const Color(0xFF111927),
      shape:
          const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(
          top: Radius.circular(25),
        ),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding:
                const EdgeInsets.all(20),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children:
                  emojis.map(
                (emoji) {
                  return InkWell(
                    borderRadius:
                        BorderRadius.circular(
                      15,
                    ),
                    onTap: () {
                      Navigator.pop(
                        sheetContext,
                      );

                      _addReaction(
                        message,
                        emoji,
                      );
                    },
                    child: Container(
                      width: 52,
                      height: 52,
                      alignment:
                          Alignment.center,
                      decoration:
                          BoxDecoration(
                        color: Colors.white
                            .withValues(
                          alpha: 0.06,
                        ),
                        borderRadius:
                            BorderRadius
                                .circular(
                          15,
                        ),
                      ),
                      child: Text(
                        emoji,
                        style:
                            const TextStyle(
                          fontSize: 28,
                        ),
                      ),
                    ),
                  );
                },
              ).toList(),
            ),
          ),
        );
      },
    );
  }

  // ============================================================
  // Message Options
  // ============================================================

  void _showMessageOptions(
    DocumentSnapshot<
            Map<String, dynamic>>
        message,
  ) {
    final Map<String, dynamic>
        data =
        message.data() ?? {};

    final User? user =
        _auth.currentUser;

    final bool isMine =
        user != null &&
            data['senderId'] ==
                user.uid;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor:
          const Color(0xFF111927),
      shape:
          const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(
          top: Radius.circular(25),
        ),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize:
                MainAxisSize.min,
            children: [
              ListTile(
                leading:
                    const Icon(
                  Icons
                      .emoji_emotions_outlined,
                  color:
                      Colors.amber,
                ),
                title: const Text(
                  'إضافة Emoji',
                  style: TextStyle(
                    color:
                        Colors.white,
                  ),
                ),
                onTap: () {
                  Navigator.pop(
                    sheetContext,
                  );

                  Future.delayed(
                    const Duration(
                      milliseconds: 150,
                    ),
                    () {
                      if (mounted) {
                        _showEmojiPicker(
                          message,
                        );
                      }
                    },
                  );
                },
              ),
              ListTile(
                leading:
                    const Icon(
                  Icons.reply_rounded,
                  color:
                      Colors.blueAccent,
                ),
                title: const Text(
                  'الرد على الرسالة',
                  style: TextStyle(
                    color:
                        Colors.white,
                  ),
                ),
                onTap: () {
                  Navigator.pop(
                    sheetContext,
                  );

                  _startReply(
                    message,
                  );
                },
              ),
              ListTile(
                leading:
                    const Icon(
                  Icons.favorite_border,
                  color:
                      Colors.redAccent,
                ),
                title: const Text(
                  'إعجاب',
                  style: TextStyle(
                    color:
                        Colors.white,
                  ),
                ),
                onTap: () {
                  Navigator.pop(
                    sheetContext,
                  );

                  _toggleLike(
                    message,
                  );
                },
              ),
              ListTile(
                leading:
                    const Icon(
                  Icons.visibility_outlined,
                  color:
                      Colors.greenAccent,
                ),
                title: const Text(
                  'من شاهد الرسالة؟',
                  style: TextStyle(
                    color:
                        Colors.white,
                  ),
                ),
                onTap: () {
                  Navigator.pop(
                    sheetContext,
                  );

                  _showSeenBy(
                    message,
                  );
                },
              ),
              if (isMine)
                ListTile(
                  leading:
                      const Icon(
                    Icons
                        .delete_outline,
                    color:
                        Colors.redAccent,
                  ),
                  title:
                      const Text(
                    'حذف الرسالة',
                    style:
                        TextStyle(
                      color:
                          Colors.white,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(
                      sheetContext,
                    );

                    _deleteMessage(
                      message,
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  // ============================================================
  // Start Reply
  // ============================================================

  void _startReply(
    DocumentSnapshot<
            Map<String, dynamic>>
        message,
  ) {
    final Map<String, dynamic>
        data =
        message.data() ?? {};

    final String sender =
        (data['senderName'] ??
                'مستخدم')
            .toString();

    final String type =
        (data['type'] ?? 'text')
            .toString();

    String preview = '';

    switch (type) {
      case 'image':
        preview = '📷 صورة';
        break;

      case 'video':
        preview = '🎥 فيديو';
        break;

      case 'voice':
        preview = '🎤 رسالة صوتية';
        break;

      case 'file':
        preview =
            '📎 ${(data['fileName'] ?? 'ملف').toString()}';
        break;

      default:
        preview =
            (data['text'] ?? '')
                .toString();
    }

    setState(() {
      _replyingTo = message.id;
      _replyingToSender = sender;
      _replyingToText = preview;
      _replyingToType = type;
    });
  }

  // ============================================================
  // Clear Reply
  // ============================================================

  void _clearReply() {
    if (!mounted) {
      _replyingTo = null;
      _replyingToText = null;
      _replyingToSender = null;
      _replyingToType = null;
      return;
    }

    setState(() {
      _replyingTo = null;
      _replyingToText = null;
      _replyingToSender = null;
      _replyingToType = null;
    });
  }

  // ============================================================
  // Seen By
  // ============================================================

  Future<void> _showSeenBy(
    DocumentSnapshot<
            Map<String, dynamic>>
        message,
  ) async {
    final Map<String, dynamic>
        data =
        message.data() ?? {};

    final List<dynamic> seenBy =
        List<dynamic>.from(
      data['seenBy'] ?? [],
    );

    if (seenBy.isEmpty) {
      _showMessage(
        'لم يشاهدها أحد بعد',
      );
      return;
    }

    final List<Map<String, dynamic>>
        users = [];

    for (final dynamic id
        in seenBy) {
      try {
        final DocumentSnapshot<
                Map<String, dynamic>>
            doc =
            await _firestore
                .collection('users')
                .doc(id.toString())
                .get();

        final Map<String, dynamic>?
            userData =
            doc.data();

        if (userData != null) {
          users.add(userData);
        }
      } catch (_) {}
    }

    if (!mounted) return;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor:
          const Color(0xFF111927),
      shape:
          const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(
          top: Radius.circular(25),
        ),
      ),
      builder: (_) {
        return SafeArea(
          child: Padding(
            padding:
                const EdgeInsets.all(20),
            child: Column(
              mainAxisSize:
                  MainAxisSize.min,
              crossAxisAlignment:
                  CrossAxisAlignment
                      .start,
              children: [
                const Text(
                  'تمت مشاهدة الرسالة بواسطة',
                  style: TextStyle(
                    color:
                        Colors.white,
                    fontSize: 19,
                    fontWeight:
                        FontWeight.bold,
                  ),
                ),
                const SizedBox(
                  height: 15,
                ),
                if (users.isEmpty)
                  const Text(
                    'لا توجد بيانات للمشاهدين',
                    style:
                        TextStyle(
                      color:
                          Colors.white54,
                    ),
                  ),
                ...users.map(
                  (user) {
                    final String name =
                        (user['name'] ??
                                user[
                                    'displayName'] ??
                                'مستخدم')
                            .toString();

                    final String photo =
                        (user[
                                    'profilePhotoUrl'] ??
                                user[
                                    'photoUrl'] ??
                                '')
                            .toString();

                    return ListTile(
                      leading:
                          _buildAvatar(
                        photo,
                        22,
                      ),
                      title: Text(
                        name,
                        style:
                            const TextStyle(
                          color:
                              Colors.white,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ============================================================
  // Play Voice
  // ============================================================

  Future<void> _playVoice(
    String messageId,
    String url,
  ) async {
    try {
      if (_playingMessageId ==
          messageId) {
        await _audioPlayer.stop();

        if (mounted) {
          setState(() {
            _playingMessageId = null;
          });
        }

        return;
      }

      await _audioPlayer.stop();

      await _audioPlayer.setUrl(
        url,
      );

      if (mounted) {
        setState(() {
          _playingMessageId =
              messageId;
        });
      }

      await _audioPlayer.play();

      if (mounted) {
        setState(() {
          _playingMessageId = null;
        });
      }
    } catch (e) {
      debugPrint(
        'Audio error: $e',
      );

      if (mounted) {
        setState(() {
          _playingMessageId = null;
        });
      }

      _showMessage(
        'تعذر تشغيل التسجيل الصوتي',
      );
    }
  }

  // ============================================================
  // Open Profile
  // ============================================================

  Future<void> _openProfile(
    String userId,
  ) async {
    try {
      final DocumentSnapshot<
              Map<String, dynamic>>
          doc =
          await _firestore
              .collection('users')
              .doc(userId)
              .get();

      if (!doc.exists ||
          !mounted) {
        return;
      }

      final Map<String, dynamic>
          data =
          doc.data() ?? {};

      showModalBottomSheet<void>(
        context: context,
        backgroundColor:
            const Color(0xFF111927),
        shape:
            const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(
            top: Radius.circular(30),
          ),
        ),
        builder: (_) {
          final String name =
              (data['name'] ??
                      data[
                          'displayName'] ??
                      'مستخدم')
                  .toString();

          final String title =
              (data['title'] ?? '')
                  .toString();

          final String photo =
              (data[
                          'profilePhotoUrl'] ??
                      data[
                          'photoUrl'] ??
                      '')
                  .toString();

          final String email =
              (data['email'] ?? '')
                  .toString();

          final bool online =
              data['online'] == true;

          return SafeArea(
            child: Padding(
              padding:
                  const EdgeInsets
                      .fromLTRB(
                25,
                30,
                25,
                30,
              ),
              child: Column(
                mainAxisSize:
                    MainAxisSize.min,
                children: [
                  _buildAvatar(
                    photo,
                    55,
                  ),
                  const SizedBox(
                    height: 15,
                  ),
                  Text(
                    name,
                    style:
                        const TextStyle(
                      color:
                          Colors.white,
                      fontSize: 23,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),
                  if (title.isNotEmpty)
                    Padding(
                      padding:
                          const EdgeInsets
                              .only(
                        top: 5,
                      ),
                      child: Text(
                        title,
                        style:
                            const TextStyle(
                          color:
                              Colors.blueAccent,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  const SizedBox(
                    height: 10,
                  ),
                  Row(
                    mainAxisAlignment:
                        MainAxisAlignment
                            .center,
                    children: [
                      Container(
                        width: 9,
                        height: 9,
                        decoration:
                            BoxDecoration(
                          color: online
                              ? Colors
                                  .greenAccent
                              : Colors
                                  .grey,
                          shape:
                              BoxShape
                                  .circle,
                        ),
                      ),
                      const SizedBox(
                        width: 7,
                      ),
                      Text(
                        online
                            ? 'متصل الآن'
                            : 'غير متصل',
                        style:
                            TextStyle(
                          color: online
                              ? Colors
                                  .greenAccent
                              : Colors
                                  .white54,
                        ),
                      ),
                    ],
                  ),
                  if (email.isNotEmpty)
                    ...[
                      const SizedBox(
                        height: 10,
                      ),
                      Text(
                        email,
                        style:
                            const TextStyle(
                          color:
                              Colors.white54,
                        ),
                      ),
                    ],
                ],
              ),
            ),
          );
        },
      );
    } catch (e) {
      debugPrint(
        'Profile error: $e',
      );
    }
  }

  // ============================================================
  // Scroll Bottom
  // ============================================================

  void _scrollToBottom() {
    if (!_scrollController
        .hasClients) {
      return;
    }

    Future.delayed(
      const Duration(
        milliseconds: 100,
      ),
      () {
        if (!_scrollController
            .hasClients) {
          return;
        }

        _scrollController.animateTo(
          0,
          duration:
              const Duration(
            milliseconds: 250,
          ),
          curve:
              Curves.easeOut,
        );
      },
    );
  }

  // ============================================================
  // Format Date
  // ============================================================

  String _formatDate(
    dynamic value,
  ) {
    if (value == null) {
      return 'الآن';
    }

    DateTime? date;

    if (value is Timestamp) {
      date = value.toDate();
    } else if (value is DateTime) {
      date = value;
    }

    if (date == null) {
      return 'الآن';
    }

    final DateTime now =
        DateTime.now();

    final String day =
        date.day.toString()
            .padLeft(2, '0');

    final String month =
        date.month.toString()
            .padLeft(2, '0');

    final String hour =
        date.hour.toString()
            .padLeft(2, '0');

    final String minute =
        date.minute.toString()
            .padLeft(2, '0');

    if (date.year == now.year &&
        date.month == now.month &&
        date.day == now.day) {
      return '$hour:$minute';
    }

    return '$day/$month/${date.year}  $hour:$minute';
  }

  // ============================================================
  // File Icon
  // ============================================================

  IconData _fileIcon(
    String fileName,
  ) {
    final String lower =
        fileName.toLowerCase();

    if (lower.endsWith('.pdf')) {
      return Icons.picture_as_pdf;
    }

    if (lower.endsWith('.doc') ||
        lower.endsWith('.docx')) {
      return Icons.description;
    }

    if (lower.endsWith('.xls') ||
        lower.endsWith('.xlsx')) {
      return Icons.table_chart;
    }

    if (lower.endsWith('.ppt') ||
        lower.endsWith('.pptx')) {
      return Icons.slideshow;
    }

    if (lower.endsWith('.zip') ||
        lower.endsWith('.rar') ||
        lower.endsWith('.7z')) {
      return Icons.folder_zip;
    }

    if (lower.endsWith('.mp3') ||
        lower.endsWith('.wav') ||
        lower.endsWith('.m4a')) {
      return Icons.audio_file;
    }

    if (lower.endsWith('.txt')) {
      return Icons.text_snippet;
    }

    return Icons.insert_drive_file;
  }

  // ============================================================
  // Avatar
  // ============================================================

  Widget _buildAvatar(
    String photo,
    double radius,
  ) {
    if (photo.isEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundColor:
            Colors.white10,
        child: Icon(
          Icons.person,
          color:
              Colors.white54,
          size: radius,
        ),
      );
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor:
          Colors.white10,
      backgroundImage:
          NetworkImage(photo),
    );
  }

  // ============================================================
  // Message Body
  // ============================================================

  Widget _buildMessageBody(
    String messageId,
    Map<String, dynamic> data,
    bool isMine,
  ) {
    final String type =
        (data['type'] ?? 'text')
            .toString();

    final String text =
        (data['text'] ?? '')
            .toString();

    final String fileUrl =
        (data['fileUrl'] ?? '')
            .toString();

    final String fileName =
        (data['fileName'] ?? 'ملف')
            .toString();

    switch (type) {
      case 'image':
        return _buildImageMessage(
          fileUrl,
        );

      case 'video':
        return _buildVideoMessage(
          fileUrl,
        );

      case 'voice':
        return _buildVoiceMessage(
          messageId,
          fileUrl,
          data['duration'],
        );

      case 'file':
        return _buildFileMessage(
          fileUrl,
          fileName,
        );

      default:
        final bool isEmojiOnly =
            _isEmojiOnly(text);

        return Text(
          text,
          textDirection:
              TextDirection.rtl,
          style: TextStyle(
            color: Colors.white,
            fontSize:
                isEmojiOnly ? 30 : 15,
            height: 1.35,
            fontWeight:
                FontWeight.w400,
          ),
        );
    }
  }

  // ============================================================
  // Emoji Only
  // ============================================================

  bool _isEmojiOnly(
    String text,
  ) {
    final String clean =
        text.trim();

    if (clean.isEmpty) {
      return false;
    }

    return clean.runes.length <= 4 &&
        !clean.contains(
          RegExp(
            r'[a-zA-Z0-9\u0600-\u06FF]',
          ),
        );
  }

  // ============================================================
  // Image Message
  // ============================================================

  Widget _buildImageMessage(
    String url,
  ) {
    if (url.isEmpty) {
      return const Text(
        'الصورة غير متاحة',
        style: TextStyle(
          color: Colors.white54,
        ),
      );
    }

    return ClipRRect(
      borderRadius:
          BorderRadius.circular(15),
      child: Image.network(
        url,
        width: 250,
        height: 250,
        fit: BoxFit.cover,
        loadingBuilder:
            (
          context,
          child,
          loadingProgress,
        ) {
          if (loadingProgress ==
              null) {
            return child;
          }

          return const SizedBox(
            width: 250,
            height: 220,
            child: Center(
              child:
                  CircularProgressIndicator(),
            ),
          );
        },
        errorBuilder:
            (
          context,
          error,
          stackTrace,
        ) {
          return Container(
            width: 250,
            height: 200,
            alignment:
                Alignment.center,
            color:
                Colors.black26,
            child:
                const Icon(
              Icons
                  .broken_image_outlined,
              color:
                  Colors.white54,
              size: 45,
            ),
          );
        },
      ),
    );
  }

  // ============================================================
  // Video Message
  // ============================================================

  Widget _buildVideoMessage(
    String url,
  ) {
    if (url.isEmpty) {
      return const Text(
        'الفيديو غير متاح',
        style: TextStyle(
          color: Colors.white54,
        ),
      );
    }

    return VideoMessageWidget(
      url: url,
    );
  }

  // ============================================================
  // Voice Message
  // ============================================================

  Widget _buildVoiceMessage(
    String messageId,
    String url,
    dynamic durationValue,
  ) {
    final int duration =
        durationValue is int
            ? durationValue
            : int.tryParse(
                  durationValue
                          ?.toString() ??
                      '0',
                ) ??
                0;

    final bool playing =
        _playingMessageId ==
            messageId;

    return SizedBox(
      width: 220,
      child: Row(
        children: [
          IconButton(
            onPressed: () {
              _playVoice(
                messageId,
                url,
              );
            },
            icon: Icon(
              playing
                  ? Icons.stop_circle
                  : Icons
                      .play_circle_fill,
              color:
                  Colors.blueAccent,
              size: 42,
            ),
          ),
          const SizedBox(
            width: 5,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment
                      .start,
              children: [
                const Text(
                  'رسالة صوتية',
                  style:
                      TextStyle(
                    color:
                        Colors.white,
                    fontWeight:
                        FontWeight.bold,
                  ),
                ),
                const SizedBox(
                  height: 5,
                ),
                Text(
                  _formatDuration(
                    duration,
                  ),
                  style:
                      const TextStyle(
                    color:
                        Colors.white54,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // Format Duration
  // ============================================================

  String _formatDuration(
    int seconds,
  ) {
    final int minutes =
        seconds ~/ 60;

    final int remaining =
        seconds % 60;

    return '${minutes.toString().padLeft(2, '0')}:'
        '${remaining.toString().padLeft(2, '0')}';
  }

  // ============================================================
  // File Message
  // ============================================================

  Widget _buildFileMessage(
    String url,
    String fileName,
  ) {
    return InkWell(
      onTap: () async {
        if (url.isEmpty) {
          return;
        }

        try {
          final Uri uri =
              Uri.parse(url);

          final bool launched =
              await launchUrl(
            uri,
            mode:
                LaunchMode
                    .externalApplication,
          );

          if (!launched) {
            _showMessage(
              'تعذر فتح الملف',
            );
          }
        } catch (e) {
          debugPrint(
            'Open file error: $e',
          );

          _showMessage(
            'تعذر فتح الملف',
          );
        }
      },
      borderRadius:
          BorderRadius.circular(14),
      child: Container(
        width: 250,
        padding:
            const EdgeInsets.all(12),
        decoration:
            BoxDecoration(
          color:
              Colors.black12,
          borderRadius:
              BorderRadius.circular(
            14,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 45,
              height: 45,
              decoration:
                  BoxDecoration(
                color: Colors
                    .blueAccent
                    .withValues(
                  alpha: 0.15,
                ),
                borderRadius:
                    BorderRadius
                        .circular(
                  12,
                ),
              ),
              child: Icon(
                _fileIcon(
                  fileName,
                ),
                color:
                    Colors.blueAccent,
              ),
            ),
            const SizedBox(
              width: 10,
            ),
            Expanded(
              child: Text(
                fileName,
                maxLines: 2,
                overflow:
                    TextOverflow
                        .ellipsis,
                style:
                    const TextStyle(
                  color:
                      Colors.white,
                  fontWeight:
                      FontWeight.w600,
                ),
              ),
            ),
            const Icon(
              Icons
                  .open_in_new_rounded,
              color:
                  Colors.white54,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // Reply Preview
  // ============================================================

  Widget _buildReplyPreview(
    Map<String, dynamic> data,
  ) {
    final dynamic reply =
        data['replyTo'];

    if (reply == null ||
        reply.toString().isEmpty) {
      return const SizedBox();
    }

    final String sender =
        (data['replyToSender'] ??
                'رسالة')
            .toString();

    final String text =
        (data['replyToText'] ??
                '')
            .toString();

    if (text.isEmpty) {
      return const SizedBox();
    }

    return Container(
      width: double.infinity,
      margin:
          const EdgeInsets.only(
        bottom: 8,
      ),
      padding:
          const EdgeInsets.all(8),
      decoration:
          BoxDecoration(
        color:
            Colors.black26,
        borderRadius:
            BorderRadius.circular(
          10,
        ),
        border:
            const Border(
          right:
              BorderSide(
            color:
                Colors.blueAccent,
            width: 3,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment
                .start,
        children: [
          Text(
            sender,
            maxLines: 1,
            overflow:
                TextOverflow.ellipsis,
            style:
                const TextStyle(
              color:
                  Colors.blueAccent,
              fontSize: 12,
              fontWeight:
                  FontWeight.bold,
            ),
          ),
          const SizedBox(
            height: 3,
          ),
          Text(
            text,
            maxLines: 2,
            overflow:
                TextOverflow.ellipsis,
            style:
                const TextStyle(
              color:
                  Colors.white60,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // Reactions
  // ============================================================

  Widget _buildReactions(
    DocumentSnapshot<
            Map<String, dynamic>>
        message,
    Map<String, dynamic> data,
  ) {
    final dynamic raw =
        data['reactions'];

    if (raw is! Map ||
        raw.isEmpty) {
      return const SizedBox();
    }

    final Map<String, int>
        counts = {};

    for (final dynamic value
        in raw.values) {
      final String emoji =
          value.toString();

      counts[emoji] =
          (counts[emoji] ?? 0) + 1;
    }

    if (counts.isEmpty) {
      return const SizedBox();
    }

    return Padding(
      padding:
          const EdgeInsets.only(
        top: 5,
      ),
      child: Wrap(
        spacing: 4,
        children:
            counts.entries.map(
          (entry) {
            return GestureDetector(
              onTap: () {
                final User? user =
                    _auth.currentUser;

                if (user == null) {
                  return;
                }

                final String?
                    myReaction =
                    raw[user.uid]
                        ?.toString();

                if (myReaction ==
                    entry.key) {
                  _removeReaction(
                    message,
                  );
                } else {
                  _addReaction(
                    message,
                    entry.key,
                  );
                }
              },
              child: Container(
                padding:
                    const EdgeInsets
                        .symmetric(
                  horizontal: 7,
                  vertical: 3,
                ),
                decoration:
                    BoxDecoration(
                  color:
                      Colors.black38,
                  borderRadius:
                      BorderRadius
                          .circular(
                    20,
                  ),
                ),
                child: Text(
                  '${entry.key} ${entry.value}',
                  style:
                      const TextStyle(
                    fontSize: 12,
                    color:
                        Colors.white,
                  ),
                ),
              ),
            );
          },
        ).toList(),
      ),
    );
  }

  // ============================================================
  // Message Widget
  // ============================================================

  Widget _buildMessageItem(
    DocumentSnapshot<
            Map<String, dynamic>>
        message,
  ) {
    final Map<String, dynamic>
        data =
        message.data() ?? {};

    final User? currentUser =
        _auth.currentUser;

    final bool isMine =
        currentUser != null &&
            data['senderId'] ==
                currentUser.uid;

    final String senderId =
        (data['senderId'] ?? '')
            .toString();

    final String senderName =
        (data['senderName'] ??
                'مستخدم')
            .toString();

    final String senderPhoto =
        (data['senderPhoto'] ?? '')
            .toString();

    final dynamic createdAt =
        data['createdAt'];

    final List<dynamic> likes =
        List<dynamic>.from(
      data['likes'] ?? [],
    );

    final bool liked =
        currentUser != null &&
            likes.contains(
              currentUser.uid,
            );

    WidgetsBinding.instance
        .addPostFrameCallback(
      (_) {
        if (mounted) {
          _markMessageSeen(
            message,
          );
        }
      },
    );

    final List<dynamic>
        seenBy =
        List<dynamic>.from(
      data['seenBy'] ?? [],
    );

    final bool seen =
        seenBy.length > 1;

    return Padding(
      padding:
          const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 4,
      ),
      child: Row(
        mainAxisAlignment:
            isMine
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
        crossAxisAlignment:
            CrossAxisAlignment.end,
        children: [
          if (!isMine) ...[
            GestureDetector(
              onTap: () {
                _openProfile(
                  senderId,
                );
              },
              child:
                  _buildAvatar(
                senderPhoto,
                19,
              ),
            ),
            const SizedBox(
              width: 7,
            ),
          ],
          Flexible(
            child:
                GestureDetector(
              onLongPress: () {
                _showMessageOptions(
                  message,
                );
              },
              child: Container(
                constraints:
                    const BoxConstraints(
                  maxWidth: 330,
                ),
                padding:
                    const EdgeInsets
                        .fromLTRB(
                  11,
                  9,
                  11,
                  7,
                ),
                decoration:
                    BoxDecoration(
                  color: isMine
                      ? const Color(
                          0xFF075E54,
                        )
                      : const Color(
                          0xFF182333,
                        ),
                  borderRadius:
                      BorderRadius.only(
                    topLeft:
                        const Radius
                            .circular(
                      18,
                    ),
                    topRight:
                        const Radius
                            .circular(
                      18,
                    ),
                    bottomLeft:
                        Radius.circular(
                      isMine ? 18 : 4,
                    ),
                    bottomRight:
                        Radius.circular(
                      isMine ? 4 : 18,
                    ),
                  ),
                ),
                child:
                    Column(
                  crossAxisAlignment:
                      CrossAxisAlignment
                          .start,
                  children: [
                    GestureDetector(
                      onTap: () {
                        _openProfile(
                          senderId,
                        );
                      },
                      child: Text(
                        senderName,
                        style:
                            TextStyle(
                          color: isMine
                              ? Colors
                                  .lightBlueAccent
                              : Colors
                                  .amberAccent,
                          fontSize: 12,
                          fontWeight:
                              FontWeight
                                  .bold,
                        ),
                      ),
                    ),
                    _buildReplyPreview(
                      data,
                    ),
                    _buildMessageBody(
                      message.id,
                      data,
                      isMine,
                    ),
                    _buildReactions(
                      message,
                      data,
                    ),
                    const SizedBox(
                      height: 5,
                    ),
                    Row(
                      mainAxisSize:
                          MainAxisSize.min,
                      children: [
                        Text(
                          _formatDate(
                            createdAt,
                          ),
                          style:
                              const TextStyle(
                            color:
                                Colors.white54,
                            fontSize:
                                10,
                          ),
                        ),
                        const SizedBox(
                          width: 8,
                        ),
                        GestureDetector(
                          onTap: () {
                            _toggleLike(
                              message,
                            );
                          },
                          child: Icon(
                            liked
                                ? Icons
                                    .favorite
                                : Icons
                                    .favorite_border,
                            color: liked
                                ? Colors
                                    .redAccent
                                : Colors
                                    .white54,
                            size: 16,
                          ),
                        ),
                        if (isMine) ...[
                          const SizedBox(
                            width: 7,
                          ),
                          Icon(
                            Icons.done_all,
                            size: 15,
                            color: seen
                                ? Colors
                                    .lightBlueAccent
                                : Colors
                                    .white54,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // Build
  // ============================================================

  @override
  Widget build(
    BuildContext context,
  ) {
    final Query<
            Map<String, dynamic>>
        query =
        _messagesCollection
            .orderBy(
              'createdAt',
              descending: true,
            )
            .limit(_pageSize);

    return Scaffold(
      backgroundColor:
          const Color(0xFF080E17),
      appBar: AppBar(
        backgroundColor:
            const Color(0xFF101A29),
        elevation: 0,
        titleSpacing: 8,
        title: const Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor:
                  Colors.blueAccent,
              child: Icon(
                Icons.groups_rounded,
                color:
                    Colors.white,
              ),
            ),
            SizedBox(
              width: 10,
            ),
            Column(
              crossAxisAlignment:
                  CrossAxisAlignment
                      .start,
              children: [
                Text(
                  'المجموعة',
                  style:
                      TextStyle(
                    color:
                        Colors.white,
                    fontSize: 17,
                    fontWeight:
                        FontWeight.bold,
                  ),
                ),
                Text(
                  'المحادثة الرئيسية',
                  style:
                      TextStyle(
                    color:
                        Colors.white54,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<
                QuerySnapshot<
                    Map<String, dynamic>>>(
              stream:
                  query.snapshots(),
              builder:
                  (
                context,
                snapshot,
              ) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text(
                      'حدث خطأ في تحميل المحادثة',
                      style:
                          TextStyle(
                        color:
                            Colors.white54,
                      ),
                    ),
                  );
                }

                if (!snapshot.hasData) {
                  return const Center(
                    child:
                        CircularProgressIndicator(),
                  );
                }

                final List<
                        DocumentSnapshot<
                            Map<String,
                                dynamic>>>
                    liveMessages =
                    snapshot.data!.docs;

                if (liveMessages
                    .isNotEmpty) {
                  _oldestDocument =
                      liveMessages.last;
                }

                final Map<
                        String,
                        DocumentSnapshot<
                            Map<String,
                                dynamic>>>
                    allMessages = {};

                for (final message
                    in _olderMessages) {
                  allMessages[
                          message.id] =
                      message;
                }

                for (final message
                    in liveMessages) {
                  allMessages[
                          message.id] =
                      message;
                }

                final List<
                        DocumentSnapshot<
                            Map<String,
                                dynamic>>>
                    messages =
                    allMessages
                        .values
                        .toList();

                messages.sort(
                  (
                    a,
                    b,
                  ) {
                    final dynamic
                        aTime =
                        a.data()?[
                            'createdAt'];

                    final dynamic
                        bTime =
                        b.data()?[
                            'createdAt'];

                    if (aTime
                            is Timestamp &&
                        bTime
                            is Timestamp) {
                      return bTime
                          .compareTo(
                        aTime,
                      );
                    }

                    return 0;
                  },
                );

                if (messages.isEmpty) {
                  return const Center(
                    child: Text(
                      'ابدأ المحادثة الآن ❤️',
                      style:
                          TextStyle(
                        color:
                            Colors.white54,
                        fontSize: 16,
                      ),
                    ),
                  );
                }

                return Stack(
                  children: [
                    ListView.builder(
                      controller:
                          _scrollController,
                      reverse: true,
                      physics:
                          const BouncingScrollPhysics(),
                      padding:
                          const EdgeInsets
                              .only(
                        top: 15,
                        bottom: 15,
                      ),
                      itemCount:
                          messages.length,
                      itemBuilder:
                          (
                        context,
                        index,
                      ) {
                        final message =
                            messages[index];

                        return _buildMessageItem(
                          message,
                        );
                      },
                    ),
                    if (_loadingOlder)
                      const Positioned(
                        top: 10,
                        left: 0,
                        right: 0,
                        child: Center(
                          child:
                              SizedBox(
                            width: 25,
                            height: 25,
                            child:
                                CircularProgressIndicator(
                              strokeWidth:
                                  2,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),

          // ======================================================
          // Uploading Indicator
          // ======================================================

          if (_uploading)
            Container(
              width:
                  double.infinity,
              padding:
                  const EdgeInsets
                      .symmetric(
                horizontal: 15,
                vertical: 7,
              ),
              color:
                  const Color(
                0xFF111927,
              ),
              child: const Row(
                children: [
                  SizedBox(
                    width: 17,
                    height: 17,
                    child:
                        CircularProgressIndicator(
                      strokeWidth: 2,
                    ),
                  ),
                  SizedBox(
                    width: 10,
                  ),
                  Text(
                    'جاري رفع الملف...',
                    style:
                        TextStyle(
                      color:
                          Colors.white70,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),

          // ======================================================
          // Reply Bar
          // ======================================================

          if (_replyingTo != null)
            _buildReplyBar(),

          // ======================================================
          // Recording / Input
          // ======================================================

          if (_recording)
            _buildRecordingBar()
          else
            _buildInputBar(),
        ],
      ),
    );
  }

  // ============================================================
  // Reply Bar
  // ============================================================

  Widget _buildReplyBar() {
    return Container(
      width: double.infinity,
      padding:
          const EdgeInsets.symmetric(
        horizontal: 15,
        vertical: 8,
      ),
      color:
          const Color(0xFF111927),
      child: Row(
        children: [
          const Icon(
            Icons.reply,
            color:
                Colors.blueAccent,
          ),
          const SizedBox(
            width: 8,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment
                      .start,
              children: [
                Text(
                  _replyingToSender ??
                      'الرد على الرسالة',
                  maxLines: 1,
                  overflow:
                      TextOverflow.ellipsis,
                  style:
                      const TextStyle(
                    color:
                        Colors.blueAccent,
                    fontSize: 12,
                    fontWeight:
                        FontWeight.bold,
                  ),
                ),
                const SizedBox(
                  height: 2,
                ),
                Text(
                  _replyingToText ??
                      'رسالة',
                  maxLines: 1,
                  overflow:
                      TextOverflow.ellipsis,
                  style:
                      const TextStyle(
                    color:
                        Colors.white70,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed:
                _clearReply,
            icon:
                const Icon(
              Icons.close,
              color:
                  Colors.white54,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // Recording Bar
  // ============================================================

  Widget _buildRecordingBar() {
    return Container(
      padding:
          const EdgeInsets.all(10),
      color:
          const Color(0xFF111927),
      child: Row(
        children: [
          IconButton(
            onPressed:
                _cancelRecording,
            icon:
                const Icon(
              Icons.delete_outline,
              color:
                  Colors.redAccent,
            ),
          ),
          IconButton(
            onPressed:
                _pauseRecording,
            icon: Icon(
              _recordPaused
                  ? Icons.play_arrow
                  : Icons.pause,
              color:
                  Colors.amberAccent,
            ),
          ),
          Expanded(
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration:
                      BoxDecoration(
                    color:
                        _recordPaused
                            ? Colors
                                .amberAccent
                            : Colors
                                .redAccent,
                    shape:
                        BoxShape.circle,
                  ),
                ),
                const SizedBox(
                  width: 10,
                ),
                Text(
                  _formatDuration(
                    _recordDuration
                        .inSeconds,
                  ),
                  style:
                      const TextStyle(
                    color:
                        Colors.white,
                    fontSize: 16,
                    fontWeight:
                        FontWeight.bold,
                  ),
                ),
                const SizedBox(
                  width: 10,
                ),
                Expanded(
                  child: Text(
                    _recordPaused
                        ? 'متوقف مؤقتًا'
                        : 'جاري التسجيل...',
                    style:
                        const TextStyle(
                      color:
                          Colors.white54,
                    ),
                  ),
                ),
              ],
            ),
          ),
          FloatingActionButton(
            heroTag:
                'send_recording',
            mini: true,
            backgroundColor:
                Colors.green,
            onPressed: () {
              _stopRecording();
            },
            child:
                const Icon(
              Icons.send,
              color:
                  Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // Input Bar
  // ============================================================

  Widget _buildInputBar() {
    final bool hasText =
        _messageController.text
            .trim()
            .isNotEmpty;

    return SafeArea(
      top: false,
      child: Container(
        padding:
            const EdgeInsets.fromLTRB(
          8,
          8,
          8,
          8,
        ),
        decoration:
            const BoxDecoration(
          color:
              Color(0xFF101A29),
        ),
        child: Row(
          crossAxisAlignment:
              CrossAxisAlignment.end,
          children: [
            // ==================================================
            // Attach
            // ==================================================

            PopupMenuButton<String>(
              color:
                  const Color(
                0xFF182333,
              ),
              icon:
                  const Icon(
                Icons
                    .add_circle_outline,
                color:
                    Colors.white70,
              ),
              onSelected:
                  (value) {
                switch (value) {
                  case 'image':
                    _pickImage();
                    break;

                  case 'video':
                    _pickVideo();
                    break;

                  case 'file':
                    _pickFile();
                    break;
                }
              },
              itemBuilder:
                  (context) {
                return [
                  const PopupMenuItem(
                    value:
                        'image',
                    child: Row(
                      children: [
                        Icon(
                          Icons
                              .image_outlined,
                          color:
                              Colors
                                  .greenAccent,
                        ),
                        SizedBox(
                          width: 10,
                        ),
                        Text(
                          'صورة',
                          style:
                              TextStyle(
                            color:
                                Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value:
                        'video',
                    child: Row(
                      children: [
                        Icon(
                          Icons
                              .video_library_outlined,
                          color:
                              Colors
                                  .purpleAccent,
                        ),
                        SizedBox(
                          width: 10,
                        ),
                        Text(
                          'فيديو',
                          style:
                              TextStyle(
                            color:
                                Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value:
                        'file',
                    child: Row(
                      children: [
                        Icon(
                          Icons
                              .attach_file,
                          color:
                              Colors
                                  .amberAccent,
                        ),
                        SizedBox(
                          width: 10,
                        ),
                        Text(
                          'ملف',
                          style:
                              TextStyle(
                            color:
                                Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ];
              },
            ),

            // ==================================================
            // Text Field
            // ==================================================

            Expanded(
              child:
                  Container(
                decoration:
                    BoxDecoration(
                  color:
                      const Color(
                    0xFF182333,
                  ),
                  borderRadius:
                      BorderRadius
                          .circular(
                    25,
                  ),
                ),
                child:
                    TextField(
                  controller:
                      _messageController,
                  minLines: 1,
                  maxLines: 5,
                  textDirection:
                      TextDirection.rtl,
                  textInputAction:
                      TextInputAction
                          .newline,
                  style:
                      const TextStyle(
                    color:
                        Colors.white,
                    fontSize: 14,
                  ),
                  decoration:
                      const InputDecoration(
                    hintText:
                        'اكتب رسالة...',
                    hintStyle:
                        TextStyle(
                      color:
                          Colors.white38,
                      fontSize:
                          14,
                    ),
                    border:
                        InputBorder
                            .none,
                    contentPadding:
                        EdgeInsets
                            .symmetric(
                      horizontal:
                          16,
                      vertical:
                          11,
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(
              width: 5,
            ),

            // ==================================================
            // Send / Microphone
            // ==================================================

            GestureDetector(
              onLongPressStart:
                  (_) {
                if (!hasText) {
                  _startRecording();
                }
              },
              onLongPressEnd:
                  (_) {
                if (_recording) {
                  _stopRecording();
                }
              },
              child:
                  IconButton(
                onPressed: () {
                  if (hasText) {
                    _sendMessage();
                  } else {
                    _startRecording();
                  }
                },
                icon: Icon(
                  hasText
                      ? Icons.send
                      : Icons.mic,
                  color:
                      Colors.blueAccent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // Snack Message
  // ============================================================

  void _showMessage(
    String text,
  ) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .hideCurrentSnackBar();

    ScaffoldMessenger.of(context)
        .showSnackBar(
      SnackBar(
        content: Text(
          text,
          textDirection:
              TextDirection.rtl,
        ),
        behavior:
            SnackBarBehavior.floating,
      ),
    );
  }
}

// =================================================================
// VIDEO MESSAGE WIDGET
// =================================================================

class VideoMessageWidget
    extends StatefulWidget {
  final String url;

  const VideoMessageWidget({
    super.key,
    required this.url,
  });

  @override
  State<VideoMessageWidget>
      createState() =>
          _VideoMessageWidgetState();
}

// =================================================================
// VIDEO STATE
// =================================================================

class _VideoMessageWidgetState
    extends State<VideoMessageWidget> {
  VideoPlayerController?
      _controller;

  bool _loading = true;
  bool _error = false;

  @override
  void initState() {
    super.initState();

    _initialize();
  }

  // ============================================================
  // Initialize Video
  // ============================================================

  Future<void> _initialize() async {
    try {
      final VideoPlayerController
          controller =
          VideoPlayerController
              .networkUrl(
        Uri.parse(
          widget.url,
        ),
      );

      _controller = controller;

      await controller.initialize();

      if (!mounted) return;

      setState(() {
        _loading = false;
      });
    } catch (e) {
      debugPrint(
        'Video error: $e',
      );

      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = true;
      });
    }
  }

  // ============================================================
  // Dispose
  // ============================================================

  @override
  void dispose() {
    _controller?.dispose();

    super.dispose();
  }

  // ============================================================
  // Toggle Play
  // ============================================================

  void _togglePlay() {
    final VideoPlayerController?
        controller =
        _controller;

    if (controller == null) {
      return;
    }

    if (controller.value
        .isPlaying) {
      controller.pause();
    } else {
      controller.play();
    }

    setState(() {});
  }

  // ============================================================
  // Build
  // ============================================================

  @override
  Widget build(
    BuildContext context,
  ) {
    if (_loading) {
      return Container(
        width: 270,
        height: 210,
        decoration:
            BoxDecoration(
          color:
              Colors.black26,
          borderRadius:
              BorderRadius.circular(
            15,
          ),
        ),
        child: const Center(
          child:
              CircularProgressIndicator(),
        ),
      );
    }

    if (_error ||
        _controller == null) {
      return Container(
        width: 270,
        height: 180,
        alignment:
            Alignment.center,
        decoration:
            BoxDecoration(
          color:
              Colors.black26,
          borderRadius:
              BorderRadius.circular(
            15,
          ),
        ),
        child: const Column(
          mainAxisSize:
              MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              color:
                  Colors.white54,
              size: 40,
            ),
            SizedBox(
              height: 8,
            ),
            Text(
              'تعذر تشغيل الفيديو',
              style:
                  TextStyle(
                color:
                    Colors.white54,
              ),
            ),
          ],
        ),
      );
    }

    final VideoPlayerController
        controller =
        _controller!;

    final double aspect =
        controller.value
                    .aspectRatio >
                0
            ? controller
                .value
                .aspectRatio
            : 16 / 9;

    return ClipRRect(
      borderRadius:
          BorderRadius.circular(
        15,
      ),
      child: Container(
        width: 270,
        color: Colors.black,
        child: Stack(
          alignment:
              Alignment.center,
          children: [
            AspectRatio(
              aspectRatio:
                  aspect,
              child:
                  VideoPlayer(
                controller,
              ),
            ),

            // ==================================================
            // Play Button
            // ==================================================

            GestureDetector(
              onTap:
                  _togglePlay,
              child:
                  AnimatedOpacity(
                opacity:
                    controller.value
                            .isPlaying
                        ? 0.0
                        : 1.0,
                duration:
                    const Duration(
                  milliseconds:
                      150,
                ),
                child:
                    Container(
                  width: 58,
                  height: 58,
                  decoration:
                      const BoxDecoration(
                    color:
                        Colors.black54,
                    shape:
                        BoxShape
                            .circle,
                  ),
                  child:
                      const Icon(
                    Icons.play_arrow,
                    color:
                        Colors.white,
                    size: 38,
                  ),
                ),
              ),
            ),

            // ==================================================
            // Progress
            // ==================================================

            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child:
                  VideoProgressIndicator(
                controller,
                allowScrubbing:
                    true,
                padding:
                    EdgeInsets.zero,
              ),
            ),
          ],
        ),
      ),
    );
  }
}