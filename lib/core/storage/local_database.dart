import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class LocalDatabase {
  Database? _db;
  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await openDatabase(p.join(await getDatabasesPath(), 'chorus_mobile.db'), version: 1, onCreate: (db, version) async {
      await db.execute('CREATE TABLE cache (cache_key TEXT PRIMARY KEY, json_value TEXT NOT NULL, updated_at INTEGER NOT NULL)');
      await db.execute('CREATE TABLE reading_positions (user_key TEXT NOT NULL, resource_id TEXT NOT NULL, file_id TEXT NOT NULL, page_number INTEGER NOT NULL DEFAULT 1, updated_at INTEGER NOT NULL, PRIMARY KEY (user_key, resource_id, file_id))');
      await db.execute('CREATE TABLE downloads (file_id TEXT PRIMARY KEY, space_id TEXT NOT NULL, work_id TEXT NOT NULL, local_path TEXT NOT NULL, mime_type TEXT, size_bytes INTEGER NOT NULL DEFAULT 0, checksum TEXT, downloaded_at INTEGER NOT NULL)');
    });
    return _db!;
  }
  Future<void> putJson(String key, Object? value) async => (await database).insert('cache', {'cache_key':key,'json_value':jsonEncode(value),'updated_at':DateTime.now().millisecondsSinceEpoch}, conflictAlgorithm: ConflictAlgorithm.replace);
  Future<dynamic> getJson(String key) async {
    final rows = await (await database).query('cache', columns:['json_value'], where:'cache_key = ?', whereArgs:[key], limit:1);
    return rows.isEmpty ? null : jsonDecode(rows.first['json_value']! as String);
  }
  Future<void> saveReadingPosition({required String userKey, required String resourceId, required String fileId, required int page}) async => (await database).insert('reading_positions', {'user_key':userKey,'resource_id':resourceId,'file_id':fileId,'page_number':page,'updated_at':DateTime.now().millisecondsSinceEpoch}, conflictAlgorithm: ConflictAlgorithm.replace);
  Future<int?> readPage({required String userKey, required String resourceId, required String fileId}) async {
    final rows = await (await database).query('reading_positions', columns:['page_number'], where:'user_key = ? AND resource_id = ? AND file_id = ?', whereArgs:[userKey,resourceId,fileId], limit:1);
    return rows.isEmpty ? null : rows.first['page_number'] as int;
  }
}
