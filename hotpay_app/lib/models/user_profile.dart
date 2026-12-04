class UserProfile {
  String name;
  String id;
  String phone;
  String email;
  String initials;
  int totalOrders;
  String favoriteMenu;
  bool isEmailVerified;
  String? avatarUrl;

  /// Akun Google yang belum menautkan nomor WhatsApp.
  bool needsPhone;
  bool hasGoogle;

  UserProfile({
    required this.name,
    required this.id,
    required this.phone,
    required this.email,
    required this.initials,
    this.totalOrders = 0,
    this.favoriteMenu = '-',
    this.isEmailVerified = false,
    this.avatarUrl,
    this.needsPhone = false,
    this.hasGoogle = false,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      name: json['name']?.toString() ?? '',
      id: json['id']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      initials: json['initials']?.toString() ?? '?',
      totalOrders: (json['totalOrders'] is num)
          ? (json['totalOrders'] as num).toInt()
          : int.tryParse(json['totalOrders']?.toString() ?? '0') ?? 0,
      favoriteMenu: (json['favoriteMenu']?.toString().trim().isNotEmpty ?? false)
          ? json['favoriteMenu'].toString()
          : '-',
      isEmailVerified: json['isEmailVerified'] == true || json['isEmailVerified'] == 1,
      avatarUrl: json['avatar_url']?.toString(),
      needsPhone: json['needs_phone'] == true,
      hasGoogle: json['has_google'] == true,
    );
  }
}
