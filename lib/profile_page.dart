import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import 'auth_service.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() =>
      _ProfilePageState();
}

class _ProfilePageState
    extends State<ProfilePage> {
  final ImagePicker _picker =
      ImagePicker();

  bool _uploadingImage = false;

  // ============================================================
  // Cloudinary
  // ============================================================

  static const String _cloudName =
      'zy9tcll7';

  static const String _uploadPreset =
      'tony_profile';

  // ============================================================
  // Change Profile Image
  // ============================================================

  Future<void> _changeProfileImage() async {
    if (_uploadingImage) {
      return;
    }

    final XFile? pickedImage =
        await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1200,
      maxHeight: 1200,
    );

    if (pickedImage == null) {
      return;
    }

    if (!mounted) {
      return;
    }

    setState(() {
      _uploadingImage = true;
    });

    try {
      final File imageFile =
          File(pickedImage.path);

      final Uri uploadUrl = Uri.parse(
        'https://api.cloudinary.com/v1_1/'
        '$_cloudName/image/upload',
      );

      final http.MultipartRequest request =
          http.MultipartRequest(
        'POST',
        uploadUrl,
      );

      request.fields['upload_preset'] =
          _uploadPreset;

      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          imageFile.path,
        ),
      );

      final http.StreamedResponse
          streamedResponse =
          await request.send();

      final http.Response response =
          await http.Response.fromStream(
        streamedResponse,
      );

      if (response.statusCode < 200 ||
          response.statusCode >= 300) {
        throw Exception(
          'Cloudinary upload failed:\n'
          '${response.body}',
        );
      }

      final Map<String, dynamic> result =
          jsonDecode(response.body)
              as Map<String, dynamic>;

      final String? imageUrl =
          result['secure_url']?.toString();

      if (imageUrl == null ||
          imageUrl.isEmpty) {
        throw Exception(
          'لم يتم الحصول على رابط الصورة',
        );
      }

      final User? user =
          FirebaseAuth.instance.currentUser;

      if (user == null) {
        throw Exception(
          'المستخدم غير مسجل الدخول',
        );
      }

      // حفظ الرابط في Firestore
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .set(
        {
          'photoUrl': imageUrl,
          'updatedAt':
              FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context)
          .showSnackBar(
        const SnackBar(
          content: Text(
            'تم تغيير صورة البروفايل بنجاح',
          ),
          behavior:
              SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context)
          .showSnackBar(
        SnackBar(
          content: Text(
            'حدث خطأ أثناء تغيير الصورة\n$e',
          ),
          behavior:
              SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _uploadingImage = false;
        });
      }
    }
  }

  // ============================================================
  // Logout
  // ============================================================

  Future<void> _logout() async {
    try {
      await AuthService.instance
          .signOut();
    } catch (e) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context)
          .showSnackBar(
        SnackBar(
          content: Text(
            'حدث خطأ أثناء تسجيل الخروج\n$e',
          ),
        ),
      );

      return;
    }

    if (!mounted) {
      return;
    }

    Navigator.of(context)
        .pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) =>
            const LoggedOutPage(),
      ),
      (route) => false,
    );
  }

  // ============================================================
  // Build
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final User? user =
        FirebaseAuth.instance.currentUser;

    if (user == null) {
      return const Scaffold(
        backgroundColor:
            Color(0xFF080C14),
        body: Center(
          child: Text(
            'لم يتم تسجيل الدخول',
            style: TextStyle(
              fontSize: 18,
              fontWeight:
                  FontWeight.bold,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor:
          const Color(0xFF080C14),
      body: StreamBuilder<
          DocumentSnapshot<
              Map<String, dynamic>>>(
        stream: FirebaseFirestore
            .instance
            .collection('users')
            .doc(user.uid)
            .snapshots(),
        builder:
            (context, snapshot) {
          final Map<String, dynamic>
              data =
              snapshot.data?.data() ??
                  {};

          final String name =
              (data['name'] ??
                      user.displayName ??
                      'الخادم')
                  .toString();

          final String email =
              (data['email'] ??
                      user.email ??
                      '')
                  .toString();

          final String photoUrl =
              (data['photoUrl'] ??
                      user.photoURL ??
                      '')
                  .toString();

          final String title =
              (data['title'] ?? '')
                  .toString()
                  .trim();

          final String displayTitle =
              title.isNotEmpty
                  ? title
                  : 'الخادم';

          return SafeArea(
            child: CustomScrollView(
              physics:
                  const BouncingScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: _buildHeader(
                    name: name,
                    title: displayTitle,
                    photoUrl: photoUrl,
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding:
                        const EdgeInsets.fromLTRB(
                      20,
                      10,
                      20,
                      20,
                    ),
                    child: Column(
                      children: [
                        _buildWelcomeCard(
                          title: displayTitle,
                          name: name,
                        ),

                        const SizedBox(
                          height: 18,
                        ),

                        _buildSectionTitle(
                          'بيانات الحساب',
                        ),

                        const SizedBox(
                          height: 12,
                        ),

                        _buildInfoCard(
                          icon:
                              Icons.person_rounded,
                          title: 'الاسم',
                          value: name,
                        ),

                        const SizedBox(
                          height: 12,
                        ),

                        _buildInfoCard(
                          icon:
                              Icons.badge_rounded,
                          title: 'اللقب',
                          value:
                              displayTitle,
                        ),

                        const SizedBox(
                          height: 12,
                        ),

                        _buildInfoCard(
                          icon:
                              Icons.email_rounded,
                          title:
                              'البريد الإلكتروني',
                          value:
                              email.isNotEmpty
                                  ? email
                                  : 'غير متوفر',
                        ),

                        const SizedBox(
                          height: 12,
                        ),

                        _buildInfoCard(
                          icon: Icons
                              .volunteer_activism_rounded,
                          title:
                              'نوع الحساب',
                          value: 'خادم',
                        ),

                        const SizedBox(
                          height: 12,
                        ),

                        _buildInfoCard(
                          icon:
                              Icons.verified_rounded,
                          title:
                              'حالة الحساب',
                          value: 'نشط',
                          valueColor:
                              Colors.greenAccent,
                        ),

                        const SizedBox(
                          height: 30,
                        ),

                        _buildLogoutButton(),

                        const SizedBox(
                          height: 25,
                        ),

                        const Text(
                          'Tony App',
                          style: TextStyle(
                            color:
                                Colors.white24,
                            fontSize: 13,
                            fontWeight:
                                FontWeight.w600,
                            letterSpacing: 1,
                          ),
                        ),

                        const SizedBox(
                          height: 8,
                        ),

                        const Text(
                          'خدمة الخدام',
                          style: TextStyle(
                            color:
                                Colors.white12,
                            fontSize: 11,
                          ),
                        ),

                        const SizedBox(
                          height: 20,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ============================================================
  // Header
  // ============================================================

  Widget _buildHeader({
    required String name,
    required String title,
    required String photoUrl,
  }) {
    return Container(
      width: double.infinity,
      padding:
          const EdgeInsets.fromLTRB(
        20,
        25,
        20,
        35,
      ),
      decoration:
          const BoxDecoration(
        gradient:
            LinearGradient(
          begin:
              Alignment.topCenter,
          end:
              Alignment.bottomCenter,
          colors: [
            Color(0xFF14233B),
            Color(0xFF0C1422),
            Color(0xFF080C14),
          ],
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration:
                    BoxDecoration(
                  color:
                      Colors.white.withValues(
                    alpha: 0.06,
                  ),
                  borderRadius:
                      BorderRadius.circular(
                    15,
                  ),
                ),
                child: const Icon(
                  Icons.person_rounded,
                  color:
                      Colors.white70,
                ),
              ),

              const Spacer(),

              const Text(
                'البروفايل',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight:
                      FontWeight.w800,
                  color: Colors.white,
                ),
              ),

              const Spacer(),

              Container(
                width: 46,
                height: 46,
                decoration:
                    BoxDecoration(
                  color:
                      Colors.white.withValues(
                    alpha: 0.06,
                  ),
                  borderRadius:
                      BorderRadius.circular(
                    15,
                  ),
                ),
                child: const Icon(
                  Icons
                      .verified_user_outlined,
                  color:
                      Colors.white54,
                ),
              ),
            ],
          ),

          const SizedBox(
            height: 35,
          ),

          Stack(
            alignment:
                Alignment.bottomRight,
            children: [
              GestureDetector(
                onTap: _uploadingImage
                    ? null
                    : _changeProfileImage,
                child: Container(
                  padding:
                      const EdgeInsets.all(5),
                  decoration:
                      const BoxDecoration(
                    shape:
                        BoxShape.circle,
                    gradient:
                        LinearGradient(
                      colors: [
                        Color(0xFF5B9CFF),
                        Color(0xFF246BCE),
                      ],
                    ),
                  ),
                  child: CircleAvatar(
                    radius: 67,
                    backgroundColor:
                        const Color(
                      0xFF111B2B,
                    ),
                    backgroundImage:
                        photoUrl.isNotEmpty
                            ? NetworkImage(
                                photoUrl,
                              )
                            : null,
                    child:
                        _uploadingImage
                            ? const CircularProgressIndicator(
                                color:
                                    Colors.white,
                              )
                            : photoUrl.isEmpty
                                ? const Icon(
                                    Icons
                                        .person_rounded,
                                    size: 70,
                                    color: Colors
                                        .white38,
                                  )
                                : null,
                  ),
                ),
              ),

              GestureDetector(
                onTap: _uploadingImage
                    ? null
                    : _changeProfileImage,
                child: Container(
                  width: 42,
                  height: 42,
                  decoration:
                      BoxDecoration(
                    color:
                        const Color(
                      0xFF111927,
                    ),
                    shape:
                        BoxShape.circle,
                    border:
                        Border.all(
                      color:
                          const Color(
                        0xFF080C14,
                      ),
                      width: 3,
                    ),
                  ),
                  child: const Icon(
                    Icons
                        .camera_alt_rounded,
                    color:
                        Colors.white,
                    size: 20,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(
            height: 12,
          ),

          const Text(
            'اضغط على الصورة لتغييرها',
            style: TextStyle(
              color:
                  Colors.white38,
              fontSize: 12,
            ),
          ),

          const SizedBox(
            height: 15,
          ),

          Text(
            name,
            textAlign:
                TextAlign.center,
            style:
                const TextStyle(
              fontSize: 27,
              fontWeight:
                  FontWeight.w900,
              color: Colors.white,
            ),
          ),

          const SizedBox(
            height: 7,
          ),

          Container(
            padding:
                const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 7,
            ),
            decoration:
                BoxDecoration(
              color:
                  Colors.blueAccent
                      .withValues(
                alpha: 0.10,
              ),
              borderRadius:
                  BorderRadius.circular(
                30,
              ),
            ),
            child: Text(
              title,
              style:
                  const TextStyle(
                color:
                    Colors.blueAccent,
                fontSize: 15,
                fontWeight:
                    FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // Welcome
  // ============================================================

  Widget _buildWelcomeCard({
    required String title,
    required String name,
  }) {
    return Container(
      width: double.infinity,
      padding:
          const EdgeInsets.all(20),
      decoration:
          BoxDecoration(
        gradient:
            const LinearGradient(
          begin:
              Alignment.topRight,
          end:
              Alignment.bottomLeft,
          colors: [
            Color(0xFF162B4A),
            Color(0xFF101A2A),
          ],
        ),
        borderRadius:
            BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration:
                BoxDecoration(
              color: Colors.blueAccent
                  .withValues(
                alpha: 0.12,
              ),
              borderRadius:
                  BorderRadius.circular(
                17,
              ),
            ),
            child: const Icon(
              Icons
                  .waving_hand_rounded,
              color:
                  Colors.amberAccent,
              size: 28,
            ),
          ),

          const SizedBox(
            width: 15,
          ),

          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                const Text(
                  'أهلاً يا',
                  style: TextStyle(
                    color:
                        Colors.white54,
                    fontSize: 14,
                  ),
                ),

                const SizedBox(
                  height: 3,
                ),

                Text(
                  '$title $name',
                  maxLines: 2,
                  overflow:
                      TextOverflow.ellipsis,
                  style:
                      const TextStyle(
                    color:
                        Colors.white,
                    fontSize: 19,
                    fontWeight:
                        FontWeight.w900,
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
  // Section Title
  // ============================================================

  Widget _buildSectionTitle(
    String text,
  ) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 22,
          decoration:
              BoxDecoration(
            color:
                Colors.blueAccent,
            borderRadius:
                BorderRadius.circular(
              10,
            ),
          ),
        ),

        const SizedBox(
          width: 10,
        ),

        Text(
          text,
          style:
              const TextStyle(
            fontSize: 19,
            fontWeight:
                FontWeight.w800,
            color:
                Colors.white,
          ),
        ),
      ],
    );
  }

  // ============================================================
  // Info Card
  // ============================================================

  Widget _buildInfoCard({
    required IconData icon,
    required String title,
    required String value,
    Color? valueColor,
  }) {
    return Container(
      width: double.infinity,
      padding:
          const EdgeInsets.all(17),
      decoration:
          BoxDecoration(
        color:
            const Color(0xFF101722),
        borderRadius:
            BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration:
                BoxDecoration(
              color: Colors.blueAccent
                  .withValues(
                alpha: 0.09,
              ),
              borderRadius:
                  BorderRadius.circular(
                15,
              ),
            ),
            child: Icon(
              icon,
              color:
                  Colors.blueAccent,
              size: 24,
            ),
          ),

          const SizedBox(
            width: 14,
          ),

          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style:
                      const TextStyle(
                    color:
                        Colors.white38,
                    fontSize: 12,
                  ),
                ),

                const SizedBox(
                  height: 5,
                ),

                Text(
                  value,
                  maxLines: 2,
                  overflow:
                      TextOverflow.ellipsis,
                  style:
                      TextStyle(
                    color:
                        valueColor ??
                            Colors.white,
                    fontSize: 16,
                    fontWeight:
                        FontWeight.w800,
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
  // Logout Button
  // ============================================================

  Widget _buildLogoutButton() {
    return SizedBox(
      width: double.infinity,
      height: 58,
      child:
          ElevatedButton.icon(
        onPressed: _logout,
        icon: const Icon(
          Icons.logout_rounded,
        ),
        label: const Text(
          'تسجيل الخروج',
          style: TextStyle(
            fontSize: 16,
            fontWeight:
                FontWeight.w800,
          ),
        ),
        style:
            ElevatedButton.styleFrom(
          backgroundColor:
              const Color(
            0xFF32191D,
          ),
          foregroundColor:
              Colors.redAccent,
          elevation: 0,
          shape:
              RoundedRectangleBorder(
            borderRadius:
                BorderRadius.circular(
              18,
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// Logged Out Page
// ============================================================

class LoggedOutPage
    extends StatelessWidget {
  const LoggedOutPage({
    super.key,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    return Scaffold(
      backgroundColor:
          const Color(0xFF080C14),
      body: Center(
        child: Padding(
          padding:
              const EdgeInsets.all(25),
          child: Column(
            mainAxisAlignment:
                MainAxisAlignment.center,
            children: [
              Container(
                width: 100,
                height: 100,
                decoration:
                    BoxDecoration(
                  color:
                      Colors.blueAccent
                          .withValues(
                    alpha: 0.08,
                  ),
                  shape:
                      BoxShape.circle,
                ),
                child: const Icon(
                  Icons.logout_rounded,
                  size: 48,
                  color:
                      Colors.blueAccent,
                ),
              ),

              const SizedBox(
                height: 25,
              ),

              const Text(
                'تم تسجيل الخروج',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight:
                      FontWeight.w900,
                ),
              ),

              const SizedBox(
                height: 10,
              ),

              const Text(
                'يمكنك تسجيل الدخول مرة أخرى',
                textAlign:
                    TextAlign.center,
                style: TextStyle(
                  color:
                      Colors.white54,
                  fontSize: 15,
                ),
              ),

              const SizedBox(
                height: 30,
              ),

              SizedBox(
                width: double.infinity,
                height: 55,
                child:
                    ElevatedButton(
                  onPressed: () {
                    Navigator.pop(
                      context,
                    );
                  },
                  child:
                      const Text(
                    'رجوع',
                    style:
                        TextStyle(
                      fontSize: 16,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}