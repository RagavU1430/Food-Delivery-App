enum AddressLabel {
  pg('PG'),
  home('Home'),
  other('Other');

  const AddressLabel(this.displayName);
  final String displayName;

  static AddressLabel fromString(String? value) {
    return AddressLabel.values.firstWhere(
      (label) =>
          label.name.toLowerCase() == value?.toLowerCase() ||
          label.displayName.toLowerCase() == value?.toLowerCase(),
      orElse: () => AddressLabel.pg,
    );
  }
}

class DeliveryAddress {
  const DeliveryAddress({
    required this.id,
    required this.userId,
    required this.label,
    required this.pgName,
    required this.roomNo,
    required this.street,
    required this.area,
    required this.pincode,
    this.landmark,
    this.lat,
    this.lng,
    this.isDefault = false,
  });

  final String id;
  final String userId;
  final AddressLabel label;
  final String pgName;
  final String roomNo;
  final String street;
  final String area;
  final String? landmark;
  final String pincode;
  final double? lat;
  final double? lng;
  final bool isDefault;

  String get shortSummary => '$pgName, Room $roomNo';

  String get fullFormatted {
    final parts = [
      'Room $roomNo, $pgName',
      street,
      area,
      if (landmark != null && landmark!.trim().isNotEmpty) 'Near $landmark',
      pincode,
    ];
    return parts.join(', ');
  }

  DeliveryAddress copyWith({
    String? id,
    String? userId,
    AddressLabel? label,
    String? pgName,
    String? roomNo,
    String? street,
    String? area,
    String? landmark,
    String? pincode,
    double? lat,
    double? lng,
    bool? isDefault,
  }) {
    return DeliveryAddress(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      label: label ?? this.label,
      pgName: pgName ?? this.pgName,
      roomNo: roomNo ?? this.roomNo,
      street: street ?? this.street,
      area: area ?? this.area,
      landmark: landmark ?? this.landmark,
      pincode: pincode ?? this.pincode,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      isDefault: isDefault ?? this.isDefault,
    );
  }

  factory DeliveryAddress.fromJson(Map<String, dynamic> json) {
    return DeliveryAddress(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      label: AddressLabel.fromString(json['label'] as String?),
      pgName: (json['pg_name'] as String?) ?? '',
      roomNo: (json['room_no'] as String?) ?? '',
      street: (json['street'] as String?) ?? '',
      area: (json['area'] as String?) ?? '',
      landmark: json['landmark'] as String?,
      pincode: (json['pincode'] as String?) ?? '',
      lat: (json['lat'] as num?)?.toDouble(),
      lng: (json['lng'] as num?)?.toDouble(),
      isDefault: (json['is_default'] as bool?) ?? false,
    );
  }

  Map<String, dynamic> toJson({bool includeId = true}) {
    return {
      if (includeId && id.isNotEmpty) 'id': id,
      'user_id': userId,
      'label': label.displayName,
      'pg_name': pgName,
      'room_no': roomNo,
      'street': street,
      'area': area,
      'landmark': landmark,
      'pincode': pincode,
      'lat': lat,
      'lng': lng,
      'is_default': isDefault,
    };
  }
}

