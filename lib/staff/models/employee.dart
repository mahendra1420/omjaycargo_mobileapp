import 'dart:convert';

/// Staff employee profile and face embeddings used for face attendance.
class Employee {
  final String uid;
  final String id;
  final String name;
  final String? email;
  final String? mobileNo;
  final Map<String, List<double>> embeddings;
  final DateTime registeredAt;

  const Employee({
    required this.uid,
    required this.id,
    required this.name,
    this.email,
    this.mobileNo,
    required this.embeddings,
    required this.registeredAt,
  });

  /// Returns all stored face embedding vectors as a flat list.
  List<List<double>> get embeddingList =>
      embeddings.values.toList(growable: false);

  Employee copyWith({
    String? uid,
    String? id,
    String? name,
    String? email,
    String? mobileNo,
    Map<String, List<double>>? embeddings,
    DateTime? registeredAt,
  }) {
    return Employee(
      uid: uid ?? this.uid,
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      mobileNo: mobileNo ?? this.mobileNo,
      embeddings: embeddings ?? this.embeddings,
      registeredAt: registeredAt ?? this.registeredAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'id': id,
        'employeeId': id,
        'name': name,
        if (email != null) 'email': email,
        if (mobileNo != null) 'mobile_no': mobileNo,
        'embeddings': embeddings,
        'registeredAt': registeredAt.toIso8601String(),
      };

  factory Employee.fromJson(
    Map<String, dynamic> json, {
    String? documentId,
  }) {
    final parsedEmbeddings = _parseEmbeddings(json);

    final rawId = (json['employeeId'] ??
            json['employee_id'] ??
            json['user_id'] ??
            documentId ??
            json['id'] ??
            '')
        .toString();
    final rawUid = (json['uid'] ?? json['user_id'] ?? documentId ?? rawId).toString();
    final rawName =
        (json['name'] ?? json['customer_name'] ?? json['employee_name'] ?? 'Staff')
            .toString();

    return Employee(
      uid: rawUid,
      id: rawId,
      name: rawName,
      email: json['email']?.toString(),
      mobileNo: (json['mobile_no'] ?? json['mobileNo'])?.toString(),
      embeddings: parsedEmbeddings,
      registeredAt: _parseDateTime(
        json['registeredAt'] ?? json['updated_at'] ?? json['created_at'],
      ),
    );
  }

  static Map<String, List<double>> _parseEmbeddings(Map<String, dynamic> json) {
    final parsed = <String, List<double>>{};
    dynamic rawEmbeddings = json['embeddings'];
    if (rawEmbeddings is String && rawEmbeddings.trim().isNotEmpty) {
      try {
        rawEmbeddings = jsonDecode(rawEmbeddings);
      } catch (_) {}
    }

    if (rawEmbeddings is Map) {
      for (final entry in rawEmbeddings.entries) {
        final key = entry.key.toString();
        final value = entry.value;
        if (value is List) {
          parsed[key] = value
              .whereType<num>()
              .map((v) => v.toDouble())
              .toList(growable: false);
        }
      }
      return parsed;
    }

    for (final angle in const ['front', 'left', 'right']) {
      final value = json[angle];
      if (value is List) {
        parsed[angle] = value
            .whereType<num>()
            .map((v) => v.toDouble())
            .toList(growable: false);
      }
    }
    return parsed;
  }

  factory Employee.fromFirestoreMap(
    Map<String, dynamic> map, {
    String? documentId,
  }) =>
      Employee.fromJson(map, documentId: documentId);

  static DateTime _parseDateTime(dynamic value) {
    if (value is DateTime) return value;
    if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
    if (value is String) {
      return DateTime.tryParse(value) ?? DateTime.now();
    }
    return DateTime.now();
  }

  static List<Employee> listFromJson(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return [];
    return decoded
        .whereType<Map>()
        .map((e) => Employee.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  static String listToJson(List<Employee> employees) =>
      jsonEncode(employees.map((e) => e.toJson()).toList());
}
