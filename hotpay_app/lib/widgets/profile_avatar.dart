import 'dart:typed_data';
import 'package:flutter/material.dart';

/// Avatar profil: foto bila ada, kalau tidak (atau gagal dimuat) tampilkan inisial.
///
/// Foto memakai `foregroundImage`, bukan `backgroundImage`: inisial tetap terlihat
/// selama foto belum selesai dimuat atau bila URL-nya gagal (mis. server mati),
/// sehingga avatar tidak pernah tampak "kosong".
class ProfileAvatar extends StatelessWidget {
  final double radius;
  final Uint8List? photo;
  final String initials;
  final String? photoUrl;

  const ProfileAvatar({
    super.key,
    required this.radius,
    required this.photo,
    required this.initials,
    this.photoUrl,
  });

  ImageProvider? get _provider {
    if (photo != null) return MemoryImage(photo!);
    final url = photoUrl;
    if (url != null && url.startsWith('http')) return NetworkImage(url);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final provider = _provider;
    return CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFFFFD7C8),
      foregroundImage: provider,
      onForegroundImageError: provider != null ? (_, _) {} : null,
      child: Text(
        initials,
        style: TextStyle(
          fontSize: radius * 0.7,
          fontWeight: FontWeight.w800,
          color: const Color(0xFF5B4A44),
        ),
      ),
    );
  }
}
