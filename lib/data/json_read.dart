String? readString(Object? v) {
  if (v == null || v is Map || v is List) return null;
  final s = v.toString().trim();
  return s.isEmpty || s == 'null' ? null : s;
}

int? readInt(Object? v) {
  if (v is int) return v;
  if (v is double) return v.isFinite ? v.toInt() : null;
  if (v is bool) return v ? 1 : 0;
  final s = readString(v);
  return s == null ? null : int.tryParse(s) ?? double.tryParse(s)?.toInt();
}

double? readDouble(Object? v) {
  if (v is num) return v.toDouble();
  final s = readString(v);
  return s == null ? null : double.tryParse(s.replaceAll(',', '.'));
}

Map<String, dynamic> readMap(Object? v) => v is Map
    ? v.map((k, value) => MapEntry(k.toString(), value))
    : <String, dynamic>{};

List<Map<String, dynamic>> readMaps(Object? v) {
  final values = switch (v) {
    List l => l,
    Map m => m.values,
    _ => const <Object?>[],
  };
  return [
    for (final e in values)
      if (e is Map) readMap(e),
  ];
}

String? readImage(Object? v) {
  final s = v is List
      ? (v.isEmpty ? null : readString(v.first))
      : readString(v);
  if (s == null) return null;
  final uri = Uri.tryParse(s);
  return uri != null && uri.scheme.startsWith('http') && uri.host.isNotEmpty
      ? s
      : null;
}
