import '../core/utils/food_images.dart';

class MenuItem {
  final String id;
  final String name;
  final String category;
  final String subCategory;
  final String description;
  final String fullDescription;
  final int price;
  final int availablePortions;
  final double rating;
  final String temperature;
  final bool isAvailable;
  final String imageAsset;
  final String portionWeight;
  final String cookTime;
  final String hygieneSpec;
  final String noticeText;

  /// Foto yang dipakai di layar: sesuai nama menu yang dipesan.
  String get photo => FoodImages.resolve(name, imageAsset);

  const MenuItem({
    required this.id,
    required this.name,
    required this.category,
    this.subCategory = 'Makanan Berat • Siap Saji Otomatis',
    required this.description,
    required this.fullDescription,
    required this.price,
    required this.availablePortions,
    required this.rating,
    this.temperature = '85°C',
    this.isAvailable = true,
    required this.imageAsset,
    this.portionWeight = '1 Mangkok (350g)',
    this.cookTime = '< 3 Menit Otomatis',
    this.hygieneSpec = 'Food Grade 100°C',
    this.noticeText = 'Pesanan langsung disiapkan dan dipanaskan otomatis oleh modul dispenser kios setelah konfirmasi.',
  });

  static const MenuItem empty = MenuItem(
    id: '',
    name: '-',
    category: '',
    description: '',
    fullDescription: '',
    price: 0,
    availablePortions: 0,
    rating: 0,
    imageAsset: '',
  );

  factory MenuItem.fromJson(Map<String, dynamic> json) {
    return MenuItem(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      category: json['category']?.toString() ?? 'Makanan Berat',
      subCategory: json['subCategory']?.toString() ?? 'Makanan Berat • Siap Saji Otomatis',
      description: json['description']?.toString() ?? '',
      fullDescription: json['fullDescription']?.toString() ?? json['description']?.toString() ?? '',
      price: (json['price'] is num) ? (json['price'] as num).toInt() : int.tryParse(json['price']?.toString() ?? '0') ?? 0,
      availablePortions: (json['availablePortions'] is num) ? (json['availablePortions'] as num).toInt() : int.tryParse(json['availablePortions']?.toString() ?? '0') ?? 0,
      rating: (json['rating'] is num) ? (json['rating'] as num).toDouble() : double.tryParse(json['rating']?.toString() ?? '0') ?? 0,
      temperature: json['temperature']?.toString() ?? '-',
      isAvailable: json['isAvailable'] == true || json['isAvailable'] == 1,
      imageAsset: json['imageAsset']?.toString() ?? '',
      portionWeight: json['portionWeight']?.toString() ?? '-',
      cookTime: json['cookTime']?.toString() ?? '-',
      hygieneSpec: json['hygieneSpec']?.toString() ?? '-',
      noticeText: json['noticeText']?.toString() ?? 'Pesanan langsung disiapkan dan dipanaskan otomatis oleh modul dispenser kios setelah konfirmasi.',
    );
  }

}
