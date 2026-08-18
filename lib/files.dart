import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

class FilesPage extends StatefulWidget {
  const FilesPage({super.key});

  @override
  State<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends State<FilesPage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  static const Color _background = Color(0xFF070B12);
  static const Color _card = Color(0xFF101722);
  static const Color _card2 = Color(0xFF151E2D);
  static const Color _blue = Color(0xFF4D8DFF);

  final TextEditingController _searchController =
      TextEditingController();

  String _search = '';
  bool _creatingFolder = false;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    if (!mounted) return;

    setState(() {
      _search = _searchController.text.trim().toLowerCase();
    });
  }

  User? get _currentUser => _auth.currentUser;

  // ============================================================
  // MESSAGE
  // ============================================================

  void _showMessage(
    String message, {
    bool error = false,
  }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            textDirection: TextDirection.rtl,
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor:
              error ? Colors.red.shade700 : const Color(0xFF1E3A63),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
        ),
      );
  }

  // ============================================================
  // USER DATA
  // ============================================================

  Future<Map<String, dynamic>> _getUserData(User user) async {
    try {
      final DocumentSnapshot<Map<String, dynamic>> doc =
          await _firestore.collection('users').doc(user.uid).get();

      return doc.data() ?? <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  Future<String> _getUserName(User user) async {
    final Map<String, dynamic> data = await _getUserData(user);

    final String name = (data['name'] ??
            data['displayName'] ??
            user.displayName ??
            user.email ??
            'خادم')
        .toString()
        .trim();

    return name.isEmpty ? 'خادم' : name;
  }

  Future<String> _getUserPhoto(User user) async {
    final Map<String, dynamic> data = await _getUserData(user);

    return (data['profilePhotoUrl'] ??
            data['photoUrl'] ??
            data['googlePhotoUrl'] ??
            user.photoURL ??
            '')
        .toString();
  }

  // ============================================================
  // DATE
  // ============================================================

  String _monthName(int month) {
    const List<String> months = [
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];

    if (month < 1 || month > 12) return '';

    return months[month - 1];
  }

  String _dayName(int weekday) {
    const List<String> days = [
      'الإثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
    ];

    if (weekday < 1 || weekday > 7) return '';

    return days[weekday - 1];
  }

  String _formatDate(dynamic value) {
    DateTime? date;

    if (value is Timestamp) {
      date = value.toDate();
    } else if (value is DateTime) {
      date = value;
    }

    if (date == null) {
      return 'بدون تاريخ';
    }

    return '${_dayName(date.weekday)} '
        '${date.day} '
        '${_monthName(date.month)} '
        '${date.year}';
  }

  // ============================================================
  // CREATE FOLDER
  // ============================================================

  Future<void> _createFolder() async {
    if (_creatingFolder) return;

    final User? user = _currentUser;

    if (user == null) {
      _showMessage(
        'يجب تسجيل الدخول أولاً',
        error: true,
      );
      return;
    }

    final String? name = await _showCreateFolderDialog();

    if (!mounted) return;

    if (name == null || name.trim().isEmpty) {
      return;
    }

    final DateTime? selectedDate = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      builder: (
        BuildContext dialogContext,
        Widget? child,
      ) {
        return Theme(
          data: Theme.of(dialogContext).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: _blue,
              surface: _card,
            ),
          ),
          child: child!,
        );
      },
    );

    if (!mounted || selectedDate == null) {
      return;
    }

    setState(() {
      _creatingFolder = true;
    });

    try {
      final String userName = await _getUserName(user);
      final String userPhoto = await _getUserPhoto(user);

      final DocumentReference<Map<String, dynamic>> folderRef =
          _firestore.collection('file_folders').doc();

      await folderRef.set({
        'id': folderRef.id,
        'name': name.trim(),
        'date': Timestamp.fromDate(selectedDate),
        'day': selectedDate.day,
        'month': selectedDate.month,
        'year': selectedDate.year,
        'dateKey':
            '${selectedDate.year.toString().padLeft(4, '0')}-'
            '${selectedDate.month.toString().padLeft(2, '0')}-'
            '${selectedDate.day.toString().padLeft(2, '0')}',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'createdByUid': user.uid,
        'createdByName': userName,
        'createdByEmail': user.email ?? '',
        'createdByPhoto': userPhoto,
        'filesCount': 0,
      });

      if (!mounted) return;

      _showMessage('تم إنشاء الفولدر بنجاح');
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'حدث خطأ أثناء إنشاء الفولدر\n$e',
        error: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          _creatingFolder = false;
        });
      }
    }
  }

  // ============================================================
  // FOLDER DIALOG
  // ============================================================

  Future<String?> _showCreateFolderDialog() async {
    final TextEditingController controller =
        TextEditingController();

    final String? result = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            backgroundColor: _card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            title: const Text(
              'إنشاء فولدر أسبوع',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
              ),
            ),
            content: TextField(
              controller: controller,
              autofocus: true,
              style: const TextStyle(
                color: Colors.white,
              ),
              decoration: InputDecoration(
                hintText: 'مثال: اجتماع الخدام',
                hintStyle: const TextStyle(
                  color: Colors.white38,
                ),
                filled: true,
                fillColor: _card2,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogContext);
                },
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () {
                  final String value =
                      controller.text.trim();

                  if (value.isEmpty) return;

                  Navigator.pop(
                    dialogContext,
                    value,
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: _blue,
                  foregroundColor: Colors.white,
                ),
                child: const Text('اختيار التاريخ'),
              ),
            ],
          ),
        );
      },
    );

    controller.dispose();

    return result;
  }

  // ============================================================
  // DELETE CONFIRM
  // ============================================================

  Future<bool?> _confirmDelete({
    required String title,
    required String message,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            backgroundColor: _card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
            title: Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
              ),
            ),
            content: Text(
              message,
              style: const TextStyle(
                color: Colors.white70,
                height: 1.6,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(
                    dialogContext,
                    false,
                  );
                },
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(
                    dialogContext,
                    true,
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  foregroundColor: Colors.white,
                ),
                child: const Text('حذف'),
              ),
            ],
          ),
        );
      },
    );
  }

  // ============================================================
  // DELETE FOLDER
  // ============================================================

  Future<void> _deleteFolder(
    DocumentSnapshot<Map<String, dynamic>> folder,
  ) async {
    final bool? confirmed = await _confirmDelete(
      title: 'حذف الفولدر',
      message:
          'هل تريد حذف الفولدر وكل سجلات الملفات الموجودة بداخله؟',
    );

    if (!mounted || confirmed != true) {
      return;
    }

    try {
      final CollectionReference<Map<String, dynamic>> filesRef =
          _firestore
              .collection('file_folders')
              .doc(folder.id)
              .collection('files');

      final QuerySnapshot<Map<String, dynamic>> files =
          await filesRef.get();

      WriteBatch batch = _firestore.batch();
      int operations = 0;

      for (final DocumentSnapshot<Map<String, dynamic>> file
          in files.docs) {
        batch.delete(file.reference);
        operations++;

        if (operations >= 450) {
          await batch.commit();
          batch = _firestore.batch();
          operations = 0;
        }
      }

      batch.delete(folder.reference);

      await batch.commit();

      if (!mounted) return;

      _showMessage('تم حذف الفولدر');
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'حدث خطأ أثناء حذف الفولدر\n$e',
        error: true,
      );
    }
  }

  // ============================================================
  // OPEN FOLDER
  // ============================================================

  void _openFolder(
    QueryDocumentSnapshot<Map<String, dynamic>> folder,
  ) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FolderDetailsPage(
          folderId: folder.id,
          folderData: folder.data(),
        ),
      ),
    );
  }

  // ============================================================
  // SEARCH
  // ============================================================

  Widget _buildSearch() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        16,
        5,
        16,
        14,
      ),
      child: TextField(
        controller: _searchController,
        textDirection: TextDirection.rtl,
        style: const TextStyle(
          color: Colors.white,
        ),
        decoration: InputDecoration(
          hintText: 'ابحث باسم الفولدر أو الشخص...',
          hintStyle: const TextStyle(
            color: Colors.white30,
          ),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: Colors.white54,
          ),
          suffixIcon: _search.isEmpty
              ? null
              : IconButton(
                  onPressed: () {
                    _searchController.clear();
                  },
                  icon: const Icon(
                    Icons.clear_rounded,
                    color: Colors.white54,
                  ),
                ),
          filled: true,
          fillColor: _card,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(17),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _background,
        body: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              _buildSearch(),
              Expanded(
                child: _buildFolders(),
              ),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _creatingFolder ? null : _createFolder,
          backgroundColor: _blue,
          foregroundColor: Colors.white,
          icon: _creatingFolder
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(
                  Icons.create_new_folder_rounded,
                ),
          label: Text(
            _creatingFolder ? 'جاري الإنشاء...' : 'فولدر جديد',
            style: const TextStyle(
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // HEADER
  // ============================================================

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color(0xFF142641),
            Color(0xFF0C1422),
            _background,
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: const Row(
        children: [
          Icon(
            Icons.folder_copy_rounded,
            color: _blue,
            size: 32,
          ),
          SizedBox(
            width: 14,
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ملفات الخدمة',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                ),
              ),
              SizedBox(
                height: 4,
              ),
              Text(
                'أرشيف الأسابيع والملفات',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // FOLDERS
  // ============================================================

  Widget _buildFolders() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _firestore
          .collection('file_folders')
          .orderBy(
            'date',
            descending: true,
          )
          .snapshots(),
      builder: (
        BuildContext context,
        AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>>
            snapshot,
      ) {
        if (snapshot.connectionState ==
            ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(
              color: _blue,
            ),
          );
        }

        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(25),
              child: Text(
                'حدث خطأ في تحميل الفولدرات\n\n${snapshot.error}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white54,
                ),
              ),
            ),
          );
        }

        final QuerySnapshot<Map<String, dynamic>>? result =
            snapshot.data;

        if (result == null || result.docs.isEmpty) {
          return _emptyState();
        }

        final List<QueryDocumentSnapshot<Map<String, dynamic>>>
            folders = result.docs.where(
          (
            QueryDocumentSnapshot<Map<String, dynamic>> doc,
          ) {
            if (_search.isEmpty) {
              return true;
            }

            final Map<String, dynamic> data = doc.data();

            final String name =
                (data['name'] ?? '').toString().toLowerCase();

            final String creator =
                (data['createdByName'] ?? '')
                    .toString()
                    .toLowerCase();

            final String date =
                _formatDate(data['date']).toLowerCase();

            return name.contains(_search) ||
                creator.contains(_search) ||
                date.contains(_search);
          },
        ).toList();

        if (folders.isEmpty) {
          return const Center(
            child: Text(
              'لا توجد نتائج',
              style: TextStyle(
                color: Colors.white54,
                fontSize: 15,
              ),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(
            16,
            0,
            16,
            110,
          ),
          itemCount: folders.length,
          itemBuilder: (
            BuildContext context,
            int index,
          ) {
            return _folderCard(folders[index]);
          },
        );
      },
    );
  }

  Widget _folderCard(
    QueryDocumentSnapshot<Map<String, dynamic>> folder,
  ) {
    final Map<String, dynamic> data = folder.data();

    final String name =
        (data['name'] ?? 'فولدر').toString();

    final String creator =
        (data['createdByName'] ?? 'خادم').toString();

    final int count = _toInt(data['filesCount']);

    final String date = _formatDate(data['date']);

    return Container(
      margin: const EdgeInsets.only(
        bottom: 13,
      ),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: Colors.white.withValues(
            alpha: 0.05,
          ),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => _openFolder(folder),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: Colors.amberAccent.withValues(
                    alpha: 0.09,
                  ),
                  borderRadius: BorderRadius.circular(17),
                ),
                child: const Icon(
                  Icons.folder_rounded,
                  color: Colors.amberAccent,
                  size: 33,
                ),
              ),
              const SizedBox(
                width: 13,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(
                      height: 6,
                    ),
                    Text(
                      date,
                      style: const TextStyle(
                        color: _blue,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(
                      height: 4,
                    ),
                    Text(
                      'أضافه: $creator',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white38,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(
                width: 8,
              ),
              Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _blue.withValues(
                        alpha: 0.09,
                      ),
                      borderRadius:
                          BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$count ملف',
                      style: const TextStyle(
                        color: _blue,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    color: _card2,
                    icon: const Icon(
                      Icons.more_vert_rounded,
                      color: Colors.white38,
                    ),
                    onSelected: (String value) {
                      if (value == 'delete') {
                        _deleteFolder(folder);
                      }
                    },
                    itemBuilder: (
                      BuildContext context,
                    ) {
                      return const [
                        PopupMenuItem<String>(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(
                                Icons.delete_outline_rounded,
                                color: Colors.redAccent,
                              ),
                              SizedBox(
                                width: 10,
                              ),
                              Text('حذف الفولدر'),
                            ],
                          ),
                        ),
                      ];
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  int _toInt(dynamic value) {
    if (value is int) return value;

    if (value is num) {
      return value.toInt();
    }

    return int.tryParse(
          value?.toString() ?? '',
        ) ??
        0;
  }

  Widget _emptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.folder_open_rounded,
            color: Colors.white24,
            size: 60,
          ),
          const SizedBox(
            height: 15,
          ),
          const Text(
            'لا توجد فولدرات بعد',
            style: TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(
            height: 7,
          ),
          const Text(
            'أنشئ أول فولدر من زر "فولدر جديد"',
            style: TextStyle(
              color: Colors.white38,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// FOLDER DETAILS PAGE
// ============================================================================

class FolderDetailsPage extends StatefulWidget {
  final String folderId;
  final Map<String, dynamic> folderData;

  const FolderDetailsPage({
    super.key,
    required this.folderId,
    required this.folderData,
  });

  @override
  State<FolderDetailsPage> createState() =>
      _FolderDetailsPageState();
}

class _FolderDetailsPageState
    extends State<FolderDetailsPage> {
  final FirebaseFirestore _firestore =
      FirebaseFirestore.instance;

  final FirebaseAuth _auth =
      FirebaseAuth.instance;

  static const String _cloudName = 'zy9tcll7';
  static const String _uploadPreset = 'tony_files';

  static const Color _background =
      Color(0xFF070B12);

  static const Color _card =
      Color(0xFF101722);

  static const Color _blue =
      Color(0xFF4D8DFF);

  bool _uploading = false;

  // ============================================================
  // DATE
  // ============================================================

  String _formatDate(dynamic value) {
    DateTime? date;

    if (value is Timestamp) {
      date = value.toDate();
    } else if (value is DateTime) {
      date = value;
    }

    if (date == null) {
      return 'بدون تاريخ';
    }

    const List<String> months = [
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];

    const List<String> days = [
      'الإثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
    ];

    return '${days[date.weekday - 1]} '
        '${date.day} '
        '${months[date.month - 1]} '
        '${date.year}';
  }

  // ============================================================
  // MESSAGE
  // ============================================================

  void _showMessage(
    String message, {
    bool error = false,
  }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          textDirection: TextDirection.rtl,
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            error ? Colors.red.shade700 : const Color(0xFF1E3A63),
      ),
    );
  }

  // ============================================================
  // USER
  // ============================================================

  Future<Map<String, dynamic>> _getUserData(
    User user,
  ) async {
    try {
      final DocumentSnapshot<Map<String, dynamic>> doc =
          await _firestore.collection('users').doc(user.uid).get();

      return doc.data() ?? <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  Future<String> _getUserName(
    User user,
  ) async {
    final Map<String, dynamic> data =
        await _getUserData(user);

    return (data['name'] ??
            data['displayName'] ??
            user.displayName ??
            user.email ??
            'خادم')
        .toString();
  }

  Future<String> _getUserPhoto(
    User user,
  ) async {
    final Map<String, dynamic> data =
        await _getUserData(user);

    return (data['profilePhotoUrl'] ??
            data['photoUrl'] ??
            data['googlePhotoUrl'] ??
            user.photoURL ??
            '')
        .toString();
  }

  // ============================================================
  // PICK + UPLOAD
  // ============================================================

  Future<void> _pickAndUploadFiles() async {
    if (_uploading) return;

    final User? user = _auth.currentUser;

    if (user == null) {
      _showMessage(
        'يجب تسجيل الدخول أولاً',
        error: true,
      );
      return;
    }

    try {
      final FilePickerResult? result =
          await FilePicker.platform.pickFiles(
        allowMultiple: true,
        withData: false,
      );

      if (!mounted) return;

      if (result == null || result.files.isEmpty) {
        return;
      }

      setState(() {
        _uploading = true;
      });

      final String userName =
          await _getUserName(user);

      final String userPhoto =
          await _getUserPhoto(user);

      final String folderName =
          (widget.folderData['name'] ?? 'الفولدر').toString();

      int success = 0;

      for (final PlatformFile selected in result.files) {
        if (selected.path == null ||
            selected.path!.isEmpty) {
          continue;
        }

        final File file = File(selected.path!);

        final String? url =
            await _uploadToCloudinary(file);

        if (url == null || url.isEmpty) {
          continue;
        }

        final String extension =
            _getExtension(selected.name);

        final String resourceType =
            _detectResourceType(extension);

        final DocumentReference<Map<String, dynamic>> fileRef =
            await _firestore
                .collection('file_folders')
                .doc(widget.folderId)
                .collection('files')
                .add({
          'name': selected.name,
          'url': url,
          'secureUrl': url,
          'extension': extension,
          'resourceType': resourceType,
          'size': selected.size,
          'sizeText': _formatBytes(selected.size),
          'uploadedByUid': user.uid,
          'uploadedByName': userName,
          'uploadedByEmail': user.email ?? '',
          'uploadedByPhoto': userPhoto,
          'folderId': widget.folderId,
          'folderName': folderName,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });

        // طلب إشعار OneSignal / السيرفر
        await _firestore
            .collection('notification_requests')
            .add({
          'type': 'new_file',
          'title': '📁 ملف جديد',
          'body':
              '$userName أضاف الملف ${selected.name} إلى فولدر $folderName',
          'fileName': selected.name,
          'fileId': fileRef.id,
          'folderId': widget.folderId,
          'folderName': folderName,
          'uploadedByUid': user.uid,
          'uploadedByName': userName,
          'uploadedByPhoto': userPhoto,
          'createdAt': FieldValue.serverTimestamp(),
          'processed': false,
        });

        success++;
      }

      if (success > 0) {
        await _firestore
            .collection('file_folders')
            .doc(widget.folderId)
            .update({
          'filesCount': FieldValue.increment(success),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      if (!mounted) return;

      _showMessage(
        success == 0
            ? 'لم يتم رفع أي ملف'
            : 'تم رفع $success ملف بنجاح',
        error: success == 0,
      );
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'حدث خطأ أثناء الرفع\n$e',
        error: true,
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
  // CLOUDINARY
  // ============================================================

  Future<String?> _uploadToCloudinary(
    File file,
  ) async {
    try {
      final Uri uri = Uri.parse(
        'https://api.cloudinary.com/v1_1/'
        '$_cloudName/auto/upload',
      );

      final http.MultipartRequest request =
          http.MultipartRequest(
        'POST',
        uri,
      );

      request.fields['upload_preset'] =
          _uploadPreset;

      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          file.path,
        ),
      );

      final http.StreamedResponse response =
          await request.send();

      final String body =
          await response.stream.bytesToString();

      if (response.statusCode < 200 ||
          response.statusCode >= 300) {
        debugPrint(
          'Cloudinary error: $body',
        );
        return null;
      }

      final dynamic decoded = jsonDecode(body);

      if (decoded is! Map<String, dynamic>) {
        return null;
      }

      return decoded['secure_url']?.toString();
    } catch (e) {
      debugPrint(
        'Cloudinary exception: $e',
      );
      return null;
    }
  }

  // ============================================================
  // OPEN FILE
  // ============================================================

  Future<void> _openFile(
    String url,
  ) async {
    try {
      final Uri? uri = Uri.tryParse(url);

      if (uri == null) {
        _showMessage(
          'رابط الملف غير صحيح',
          error: true,
        );
        return;
      }

      final bool opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!mounted) return;

      if (!opened) {
        _showMessage(
          'تعذر فتح الملف',
          error: true,
        );
      }
    } catch (_) {
      if (!mounted) return;

      _showMessage(
        'تعذر فتح الملف',
        error: true,
      );
    }
  }

  // ============================================================
  // DELETE FILE
  // ============================================================

  Future<void> _deleteFile(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            backgroundColor: _card,
            title: const Text(
              'حذف الملف؟',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
              ),
            ),
            content: const Text(
              'هل تريد إزالة الملف من الفولدر؟',
              style: TextStyle(
                color: Colors.white70,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(
                    dialogContext,
                    false,
                  );
                },
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(
                    dialogContext,
                    true,
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  foregroundColor: Colors.white,
                ),
                child: const Text('حذف'),
              ),
            ],
          ),
        );
      },
    );

    if (!mounted || confirmed != true) {
      return;
    }

    try {
      await document.reference.delete();

      await _firestore
          .collection('file_folders')
          .doc(widget.folderId)
          .update({
        'filesCount': FieldValue.increment(-1),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      _showMessage('تم حذف الملف');
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'حدث خطأ أثناء حذف الملف\n$e',
        error: true,
      );
    }
  }

  // ============================================================
  // HELPERS
  // ============================================================

  String _getExtension(String name) {
    final int index = name.lastIndexOf('.');

    if (index < 0) {
      return '';
    }

    return name
        .substring(index + 1)
        .toLowerCase();
  }

  String _detectResourceType(
    String extension,
  ) {
    const List<String> images = [
      'jpg',
      'jpeg',
      'png',
      'gif',
      'webp',
      'bmp',
      'heic',
    ];

    const List<String> videos = [
      'mp4',
      'mov',
      'avi',
      'mkv',
      'webm',
      'm4v',
    ];

    const List<String> audio = [
      'mp3',
      'wav',
      'aac',
      'm4a',
      'ogg',
      'flac',
    ];

    const List<String> documents = [
      'pdf',
      'doc',
      'docx',
      'xls',
      'xlsx',
      'ppt',
      'pptx',
      'txt',
    ];

    if (images.contains(extension)) {
      return 'image';
    }

    if (videos.contains(extension)) {
      return 'video';
    }

    if (audio.contains(extension)) {
      return 'audio';
    }

    if (documents.contains(extension)) {
      return 'document';
    }

    return 'file';
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) {
      return '0 B';
    }

    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }

    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    }

    if (bytes >= 1024) {
      return '${(bytes / 1024).toStringAsFixed(2)} KB';
    }

    return '$bytes B';
  }

  IconData _fileIcon(
    String type,
    String extension,
  ) {
    switch (type) {
      case 'image':
        return Icons.image_rounded;

      case 'video':
        return Icons.movie_rounded;

      case 'audio':
        return Icons.music_note_rounded;

      case 'document':
        if (extension == 'pdf') {
          return Icons.picture_as_pdf_rounded;
        }

        return Icons.description_rounded;

      default:
        return Icons.insert_drive_file_rounded;
    }
  }

  Color _fileColor(
    String type,
    String extension,
  ) {
    switch (type) {
      case 'image':
        return Colors.purpleAccent;

      case 'video':
        return Colors.redAccent;

      case 'audio':
        return Colors.orangeAccent;

      case 'document':
        return extension == 'pdf'
            ? Colors.redAccent
            : _blue;

      default:
        return Colors.white70;
    }
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final String folderName =
        (widget.folderData['name'] ?? 'الفولدر')
            .toString();

    final String date =
        _formatDate(widget.folderData['date']);

    final String creator =
        (widget.folderData['createdByName'] ?? 'خادم')
            .toString();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _background,
        appBar: AppBar(
          backgroundColor: _background,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                folderName,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                date,
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 10,
                ),
              ),
            ],
          ),
          actions: [
            if (_uploading)
              const Padding(
                padding: EdgeInsets.all(16),
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _blue,
                  ),
                ),
              ),
          ],
        ),
        floatingActionButton:
            FloatingActionButton.extended(
          onPressed:
              _uploading ? null : _pickAndUploadFiles,
          backgroundColor: _blue,
          foregroundColor: Colors.white,
          icon: const Icon(
            Icons.add_to_drive_rounded,
          ),
          label: Text(
            _uploading
                ? 'جاري الرفع...'
                : 'إضافة ملفات',
            style: const TextStyle(
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        body: Column(
          children: [
            Container(
              margin: const EdgeInsets.fromLTRB(
                16,
                6,
                16,
                12,
              ),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _card,
                borderRadius:
                    BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.person_rounded,
                    color: _blue,
                  ),
                  const SizedBox(
                    width: 10,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment:
                          CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'أنشأ الفولدر',
                          style: TextStyle(
                            color: Colors.white38,
                            fontSize: 10,
                          ),
                        ),
                        const SizedBox(
                          height: 4,
                        ),
                        Text(
                          creator,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight:
                                FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _buildFiles(),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // FILES STREAM
  // ============================================================

  Widget _buildFiles() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _firestore
          .collection('file_folders')
          .doc(widget.folderId)
          .collection('files')
          .orderBy(
            'createdAt',
            descending: true,
          )
          .snapshots(),
      builder: (
        BuildContext context,
        AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>>
            snapshot,
      ) {
        if (snapshot.connectionState ==
            ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(
              color: _blue,
            ),
          );
        }

        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(25),
              child: Text(
                'حدث خطأ في تحميل الملفات\n\n${snapshot.error}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white54,
                  height: 1.5,
                ),
              ),
            ),
          );
        }

        final QuerySnapshot<Map<String, dynamic>>? result =
            snapshot.data;

        if (result == null || result.docs.isEmpty) {
          return const Center(
            child: Column(
              mainAxisAlignment:
                  MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.folder_open_rounded,
                  color: Colors.white24,
                  size: 60,
                ),
                SizedBox(
                  height: 15,
                ),
                Text(
                  'الفولدر فارغ',
                  style: TextStyle(
                    color: Colors.white54,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(
                  height: 7,
                ),
                Text(
                  'اضغط إضافة ملفات من الجهاز',
                  style: TextStyle(
                    color: Colors.white30,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(
            16,
            0,
            16,
            110,
          ),
          itemCount: result.docs.length,
          itemBuilder: (
            BuildContext context,
            int index,
          ) {
            return _fileCard(
              result.docs[index],
            );
          },
        );
      },
    );
  }

  // ============================================================
  // FILE CARD
  // ============================================================

  Widget _fileCard(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final Map<String, dynamic> data =
        document.data() ?? <String, dynamic>{};

    final String name =
        (data['name'] ?? 'ملف').toString();

    final String url =
        (data['url'] ?? data['secureUrl'] ?? '')
            .toString();

    final String type =
        (data['resourceType'] ?? 'file').toString();

    final String extension =
        (data['extension'] ?? '').toString();

    final String size =
        (data['sizeText'] ?? '').toString();

    final String addedBy =
        (data['uploadedByName'] ?? 'خادم').toString();

    final Color color =
        _fileColor(type, extension);

    return Container(
      margin: const EdgeInsets.only(
        bottom: 10,
      ),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: _card,
        borderRadius:
            BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(
            alpha: 0.05,
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: color.withValues(
                alpha: 0.10,
              ),
              borderRadius:
                  BorderRadius.circular(15),
            ),
            child: Icon(
              _fileIcon(
                type,
                extension,
              ),
              color: color,
              size: 27,
            ),
          ),
          const SizedBox(
            width: 12,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 2,
                  overflow:
                      TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight:
                        FontWeight.w800,
                  ),
                ),
                const SizedBox(
                  height: 6,
                ),
                Row(
                  children: [
                    if (extension.isNotEmpty)
                      Text(
                        extension.toUpperCase(),
                        style: TextStyle(
                          color: color,
                          fontSize: 10,
                          fontWeight:
                              FontWeight.w900,
                        ),
                      ),
                    if (size.isNotEmpty)
                      Padding(
                        padding:
                            const EdgeInsets.only(
                          right: 8,
                        ),
                        child: Text(
                          size,
                          style:
                              const TextStyle(
                            color:
                                Colors.white38,
                            fontSize: 10,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(
                  height: 4,
                ),
                Text(
                  'أضافه: $addedBy',
                  maxLines: 1,
                  overflow:
                      TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white30,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'فتح',
            onPressed: url.isEmpty
                ? null
                : () {
                    _openFile(url);
                  },
            icon: const Icon(
              Icons.open_in_new_rounded,
              color: Colors.white54,
            ),
          ),
          IconButton(
            tooltip: 'حذف',
            onPressed: () {
              _deleteFile(document);
            },
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: Colors.redAccent,
            ),
          ),
        ],
      ),
    );
  }
}