/// Response model for `POST /api/customer/barcode`.
class BarcodeResponse {
  final bool? result;
  final String? message;
  final List<BarcodeItem> data;

  const BarcodeResponse({
    this.result,
    this.message,
    this.data = const [],
  });

  factory BarcodeResponse.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    final items = <BarcodeItem>[];
    if (rawData is List) {
      for (final item in rawData) {
        if (item is Map<String, dynamic>) {
          items.add(BarcodeItem.fromJson(item));
        } else if (item is Map) {
          items.add(BarcodeItem.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }

    return BarcodeResponse(
      result: json['result'] as bool?,
      message: json['message']?.toString(),
      data: items,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'result': result,
      'message': message,
      'data': data.map((e) => e.toJson()).toList(),
    };
  }
}

/// Individual barcode record returned by `POST /api/customer/barcode`.
class BarcodeItem {
  final int? id;
  final String? stateName;
  final String? cityName;
  final String? barcode;
  final String? status;

  const BarcodeItem({
    this.id,
    this.stateName,
    this.cityName,
    this.barcode,
    this.status,
  });

  factory BarcodeItem.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    return BarcodeItem(
      id: rawId is int ? rawId : int.tryParse(rawId?.toString() ?? ''),
      stateName: json['state_name']?.toString(),
      cityName: json['city_name']?.toString(),
      barcode: json['barcode']?.toString(),
      status: json['status']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'state_name': stateName,
      'city_name': cityName,
      'barcode': barcode,
      'status': status,
    };
  }
}
