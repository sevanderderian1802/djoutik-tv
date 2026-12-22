import 'dart:convert';
import 'dart:io';

import 'package:xml/xml.dart' show XmlException;
import 'package:xml/xml_events.dart';

import '../../domain/titles.dart';
import '../database/schema.dart';

final _time = RegExp(
  r'^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})?\s*([+-])?(\d{2})?:?(\d{2})?',
);

DateTime? parseXmltvTime(String? value) {
  final m = value == null ? null : _time.firstMatch(value.trim());
  if (m == null) return null;
  final utc = DateTime.utc(
    int.parse(m[1]!),
    int.parse(m[2]!),
    int.parse(m[3]!),
    int.parse(m[4]!),
    int.parse(m[5]!),
    int.parse(m[6] ?? '0'),
  );
  if (m[7] == null) return utc;
  final offset = Duration(
    hours: int.parse(m[8] ?? '0'),
    minutes: int.parse(m[9] ?? '0'),
  );
  return m[7] == '+' ? utc.subtract(offset) : utc.add(offset);
}

Future<int> importXmltv(
  String databasePath,
  String sourceId,
  String filePath, {
  DateTime? now,
}) async {
  final file = File(filePath);
  final head = await file.openRead(0, 2).expand((e) => e).toList();
  final gzipped = head.length == 2 && head[0] == 0x1f && head[1] == 0x8b;
  final bytes = gzipped
      ? file.openRead().transform(gzip.decoder)
      : file.openRead();
  final reference = now ?? DateTime.now();
  final from = reference.subtract(const Duration(days: 7));
  final until = reference.add(const Duration(days: 4));

  final db = openDatabase(databasePath);
  try {
    final wanted = {
      for (final r in db.select(
        'SELECT DISTINCT epg_id FROM items WHERE source_id = ? AND epg_id IS NOT NULL',
        [sourceId],
      ))
        (r['epg_id'] as String).toLowerCase(),
    };
    db.execute(
      'CREATE TEMP TABLE staged(epg_id TEXT, start INTEGER, stop INTEGER, title TEXT, norm TEXT, description TEXT)',
    );
    db.execute('BEGIN');
    final insert = db.prepare('INSERT INTO staged VALUES(?,?,?,?,?,?)');
    String? channel;
    DateTime? start;
    DateTime? stop;
    String? field;
    var title = StringBuffer();
    var description = StringBuffer();
    var count = 0;

    final events = bytes
        .transform(const Utf8Decoder(allowMalformed: true))
        .toXmlEvents()
        .expand((e) => e);
    try {
      await for (final event in events) {
        switch (event) {
          case XmlStartElementEvent(name: 'programme'):
            String? attribute(String name) => event.attributes
                .where((a) => a.name == name)
                .firstOrNull
                ?.value;
            final id = attribute('channel')?.toLowerCase();
            start = parseXmltvTime(attribute('start'));
            stop = parseXmltvTime(attribute('stop'));
            channel =
                id != null &&
                    wanted.contains(id) &&
                    start != null &&
                    stop != null &&
                    stop.isAfter(from) &&
                    start.isBefore(until)
                ? id
                : null;
            title = StringBuffer();
            description = StringBuffer();
          case XmlStartElementEvent() when channel != null:
            field =
                !event.isSelfClosing &&
                    ((event.name == 'title' && title.isEmpty) ||
                        (event.name == 'desc' && description.isEmpty))
                ? event.name
                : null;
          case XmlTextEvent() when field != null:
            (field == 'title' ? title : description).write(event.value);
          case XmlCDATAEvent() when field != null:
            (field == 'title' ? title : description).write(event.value);
          case XmlEndElementEvent(name: 'programme'):
            final text = title.toString().trim();
            if (channel != null && text.isNotEmpty) {
              insert.execute([
                channel,
                start!.millisecondsSinceEpoch,
                stop!.millisecondsSinceEpoch,
                text,
                normalizeText(text),
                description.toString().trim(),
              ]);
              count++;
            }
            channel = null;
            field = null;
          case XmlEndElementEvent():
            field = null;
          default:
        }
      }
    } on XmlException {
      if (count == 0) rethrow;
    } finally {
      insert.close();
    }
    db.execute('COMMIT');
    if (count == 0) return 0;
    db.execute('BEGIN IMMEDIATE');
    db.execute('DELETE FROM programmes WHERE source_id = ?', [sourceId]);
    db.execute(
      'INSERT OR REPLACE INTO programmes SELECT ?, epg_id, start, stop, title, norm, description FROM staged',
      [sourceId],
    );
    db.execute(
      'INSERT INTO sync_state(source_id, epg_refreshed) VALUES(?,?) ON CONFLICT(source_id) DO UPDATE SET epg_refreshed = excluded.epg_refreshed',
      [sourceId, DateTime.now().millisecondsSinceEpoch],
    );
    db.execute('COMMIT');
    return count;
  } finally {
    db.close();
  }
}
