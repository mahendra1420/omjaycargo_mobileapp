/// Response model for `POST /api/customer/complain_category`.
class ComplainCategoryResponse {
  final bool? result;
  final String? message;
  final List<ComplainCategoryItem> data;

  const ComplainCategoryResponse({
    this.result,
    this.message,
    this.data = const [],
  });

  factory ComplainCategoryResponse.fromJson(Map<String, dynamic> json) {
    return ComplainCategoryResponse(
      result: json['result'] as bool?,
      message: json['message']?.toString(),
      data: _parseObjectList(json['data'], ComplainCategoryItem.fromJson),
    );
  }
}

/// Individual category item returned by `/customer/complain_category`.
class ComplainCategoryItem {
  final int? id;
  final String? title;
  final String? description;
  final String? complainName;

  const ComplainCategoryItem({
    this.id,
    this.title,
    this.description,
    this.complainName,
  });

  factory ComplainCategoryItem.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    return ComplainCategoryItem(
      id: rawId is int ? rawId : int.tryParse(rawId?.toString() ?? ''),
      title: json['title']?.toString(),
      description: json['description']?.toString(),
      complainName: json['complain_name']?.toString(),
    );
  }
}

/// Response model for `POST /api/customer/complain_sub_category`.
class ComplainSubCategoryResponse {
  final bool? result;
  final String? message;
  final List<ComplainSubCategoryItem> data;

  const ComplainSubCategoryResponse({
    this.result,
    this.message,
    this.data = const [],
  });

  factory ComplainSubCategoryResponse.fromJson(Map<String, dynamic> json) {
    return ComplainSubCategoryResponse(
      result: json['result'] as bool?,
      message: json['message']?.toString(),
      data: _parseObjectList(json['data'], ComplainSubCategoryItem.fromJson),
    );
  }
}

/// Individual sub-category item returned by `/customer/complain_sub_category`.
class ComplainSubCategoryItem {
  final int? id;
  final String? categoryName;
  final String? subCategoryName;
  final String? description;

  const ComplainSubCategoryItem({
    this.id,
    this.categoryName,
    this.subCategoryName,
    this.description,
  });

  factory ComplainSubCategoryItem.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    return ComplainSubCategoryItem(
      id: rawId is int ? rawId : int.tryParse(rawId?.toString() ?? ''),
      categoryName: json['category_name']?.toString(),
      subCategoryName: json['sub_category_name']?.toString(),
      description: json['description']?.toString(),
    );
  }
}

/// Response model for `POST /api/customer/add_complain`.
class AddComplainResponse {
  final bool? result;
  final String? message;
  final dynamic data;

  const AddComplainResponse({
    this.result,
    this.message,
    this.data,
  });

  factory AddComplainResponse.fromJson(Map<String, dynamic> json) {
    return AddComplainResponse(
      result: _parseBool(json['result'] ?? json['status']),
      message: json['message']?.toString(),
      data: json['data'],
    );
  }
}

/// Response model for `POST /api/customer/complains`.
class ComplainHistoryResponse {
  final bool? result;
  final String? message;
  final List<ComplainHistoryItem> data;

  const ComplainHistoryResponse({
    this.result,
    this.message,
    this.data = const [],
  });

  factory ComplainHistoryResponse.fromJson(Map<String, dynamic> json) {
    return ComplainHistoryResponse(
      result: _parseBool(json['result'] ?? json['status']),
      message: json['message']?.toString(),
      data: _parseObjectList(json['data'], ComplainHistoryItem.fromJson),
    );
  }
}

/// Individual complaint record returned by `/customer/complains`.
class ComplainHistoryItem {
  final int? id;
  final String? complainNo;
  final String? barcode;
  final String? name;
  final String? description;
  final String? image;
  final String? status;
  final String? typeName;
  final String? categoryName;
  final String? subCategoryName;
  final String? date;
  final int chatCount;

  const ComplainHistoryItem({
    this.id,
    this.complainNo,
    this.barcode,
    this.name,
    this.description,
    this.image,
    this.status,
    this.typeName,
    this.categoryName,
    this.subCategoryName,
    this.date,
    this.chatCount = 0,
  });

  /// Resolves relative image paths returned by the backend to a full HTTPS URL.
  String? get resolvedImageUrl {
    final raw = image?.trim();
    if (raw == null || raw.isEmpty) return null;
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return raw;
    }
    final cleaned = raw.startsWith('/') ? raw.substring(1) : raw;
    if (cleaned.startsWith('public/')) {
      return 'https://luckyenterprise.co/$cleaned';
    }
    return 'https://luckyenterprise.co/public/$cleaned';
  }

  factory ComplainHistoryItem.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final rawCount =
        json['unread_count'] ?? json['chat_count'] ?? json['message_count'];
    final parsedCount = rawCount is int
        ? rawCount
        : (int.tryParse(rawCount?.toString() ?? '') ?? 0);
    return ComplainHistoryItem(
      id: rawId is int ? rawId : int.tryParse(rawId?.toString() ?? ''),
      complainNo: json['complain_no']?.toString(),
      barcode: json['barcode']?.toString(),
      name: json['name']?.toString(),
      description: json['description']?.toString(),
      image: json['image']?.toString(),
      status: json['status']?.toString(),
      typeName: json['type_name']?.toString(),
      categoryName: json['category_name']?.toString(),
      subCategoryName: json['sub_category_name']?.toString(),
      date: json['date']?.toString(),
      chatCount: parsedCount,
    );
  }
}

/// Response model for `POST /api/customer/message_chat_list`.
class ComplainMessageListResponse {
  final bool? result;
  final String? message;
  final List<ComplainMessageItem> data;

  const ComplainMessageListResponse({
    this.result,
    this.message,
    this.data = const [],
  });

  factory ComplainMessageListResponse.fromJson(Map<String, dynamic> json) {
    return ComplainMessageListResponse(
      result: _parseBool(json['result'] ?? json['status']),
      message: json['message']?.toString(),
      data: _parseObjectList(json['data'], ComplainMessageItem.fromJson),
    );
  }
}

/// Individual chat message entry returned by `/customer/message_chat_list`.
class ComplainMessageItem {
  final int? id;
  final int? complainId;
  final String? senderId;
  final String? senderName;
  final String? senderType;
  final String? message;
  final String? date;

  const ComplainMessageItem({
    this.id,
    this.complainId,
    this.senderId,
    this.senderName,
    this.senderType,
    this.message,
    this.date,
  });

  bool isSentByCustomer(String currentCustomerId) {
    final normalizedType = senderType?.trim().toLowerCase() ?? '';
    if (normalizedType == 'admin' ||
        normalizedType == 'staff' ||
        normalizedType == 'support') {
      return false;
    }
    final normalizedSender = senderId?.trim() ?? '';
    if (normalizedSender.isEmpty) {
      return normalizedType == 'customer' || normalizedType == 'user';
    }
    final normalizedCustomer = currentCustomerId.trim();
    if (normalizedCustomer.isNotEmpty && normalizedCustomer != '0') {
      return normalizedSender == normalizedCustomer;
    }
    return true;
  }

  factory ComplainMessageItem.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final rawComplainId = json['complain_id'];
    final rawSenderId = json['sender'] ??
        json['sender_id'] ??
        json['user_id'] ??
        json['customer_id'];
    return ComplainMessageItem(
      id: rawId is int ? rawId : int.tryParse(rawId?.toString() ?? ''),
      complainId: rawComplainId is int
          ? rawComplainId
          : int.tryParse(rawComplainId?.toString() ?? ''),
      senderId: rawSenderId?.toString(),
      senderName: (json['sender_name'] ?? json['name'] ?? json['user_name'])
          ?.toString(),
      senderType:
          (json['sender_type'] ?? json['type'] ?? json['user_type'] ?? json['role'])
              ?.toString(),
      message: (json['message'] ??
              json['msg'] ??
              json['text'] ??
              json['comment'] ??
              json['body'])
          ?.toString(),
      date: (json['date'] ??
              json['created_at'] ??
              json['date_time'] ??
              json['time'])
          ?.toString(),
    );
  }
}

bool? _parseBool(dynamic rawResult) {
  if (rawResult is bool) return rawResult;
  final normalized = rawResult?.toString().trim().toLowerCase();
  if (normalized == 'true' || normalized == '1') return true;
  if (normalized == 'false' || normalized == '0') return false;
  return null;
}

List<T> _parseObjectList<T>(
  dynamic rawData,
  T Function(Map<String, dynamic>) fromJson,
) {
  final items = <T>[];
  if (rawData is List) {
    for (final entry in rawData) {
      if (entry is Map<String, dynamic>) {
        items.add(fromJson(entry));
      } else if (entry is Map) {
        items.add(fromJson(Map<String, dynamic>.from(entry)));
      }
    }
  }
  return items;
}
