import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class LocalDatabase {
  Database? _db;
  String _ownerKey = 'unassigned';
  void setOwner(String ownerKey) { _ownerKey = ownerKey; }
  String get ownerKey => _ownerKey;
  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await openDatabase(p.join(await getDatabasesPath(), 'chorus_mobile.db'), version: 3, onCreate: (db, version) async {
      await db.execute('CREATE TABLE cache (cache_key TEXT PRIMARY KEY, json_value TEXT NOT NULL, updated_at INTEGER NOT NULL)');
      await db.execute('CREATE TABLE reading_positions (user_key TEXT NOT NULL, resource_id TEXT NOT NULL, file_id TEXT NOT NULL, page_number INTEGER NOT NULL DEFAULT 1, updated_at INTEGER NOT NULL, PRIMARY KEY (user_key, resource_id, file_id))');
      await db.execute('CREATE TABLE downloads (user_key TEXT NOT NULL, file_id TEXT NOT NULL, space_id TEXT NOT NULL, work_id TEXT NOT NULL, local_path TEXT NOT NULL, mime_type TEXT, size_bytes INTEGER NOT NULL DEFAULT 0, checksum TEXT, file_name TEXT, space_name TEXT, work_title TEXT, purpose TEXT, downloaded_at INTEGER NOT NULL, PRIMARY KEY (user_key, file_id))');
    }, onUpgrade: (db, oldVersion, newVersion) async {
      if (oldVersion < 2) {
        await db.execute('ALTER TABLE downloads RENAME TO downloads_v1');
        await db.execute('CREATE TABLE downloads (user_key TEXT NOT NULL, file_id TEXT NOT NULL, space_id TEXT NOT NULL, work_id TEXT NOT NULL, local_path TEXT NOT NULL, mime_type TEXT, size_bytes INTEGER NOT NULL DEFAULT 0, checksum TEXT, downloaded_at INTEGER NOT NULL, PRIMARY KEY (user_key, file_id))');
        await db.execute("INSERT INTO downloads (user_key,file_id,space_id,work_id,local_path,mime_type,size_bytes,checksum,downloaded_at) SELECT 'legacy',file_id,space_id,work_id,local_path,mime_type,size_bytes,checksum,downloaded_at FROM downloads_v1");
        await db.execute('DROP TABLE downloads_v1');
      }
      if (oldVersion < 3) {
        await db.execute('ALTER TABLE downloads ADD COLUMN file_name TEXT');
        await db.execute('ALTER TABLE downloads ADD COLUMN space_name TEXT');
        await db.execute('ALTER TABLE downloads ADD COLUMN work_title TEXT');
        await db.execute('ALTER TABLE downloads ADD COLUMN purpose TEXT');
      }
    });
    return _db!;
  }
  Future<void> putJson(String key, Object? value) async {
    await (await database).insert('cache', {'cache_key':'$_ownerKey:$key','json_value':jsonEncode(value),'updated_at':DateTime.now().millisecondsSinceEpoch}, conflictAlgorithm: ConflictAlgorithm.replace);
  }
  Future<dynamic> getJson(String key) async {
    final rows = await (await database).query('cache', columns:['json_value'], where:'cache_key = ?', whereArgs:['$_ownerKey:$key'], limit:1);
    return rows.isEmpty ? null : jsonDecode(rows.first['json_value']! as String);
  }
  Future<void> saveReadingPosition({required String userKey, required String resourceId, required String fileId, required int page}) async {
    await (await database).insert('reading_positions', {'user_key':userKey,'resource_id':resourceId,'file_id':fileId,'page_number':page,'updated_at':DateTime.now().millisecondsSinceEpoch}, conflictAlgorithm: ConflictAlgorithm.replace);
  }
  Future<void> saveDownload({required String fileId, required String spaceId, required String workId, required String localPath, String? mimeType, required int sizeBytes, String? checksum, String? fileName, String? spaceName, String? workTitle, String? purpose}) async {
    await (await database).insert('downloads', {'user_key':_ownerKey,'file_id':fileId,'space_id':spaceId,'work_id':workId,'local_path':localPath,'mime_type':mimeType,'size_bytes':sizeBytes,'checksum':checksum,'file_name':fileName,'space_name':spaceName,'work_title':workTitle,'purpose':purpose,'downloaded_at':DateTime.now().millisecondsSinceEpoch}, conflictAlgorithm: ConflictAlgorithm.replace);
  }
  Future<Map<String, Object?>?> findDownload(String fileId) async {
    final rows = await (await database).query('downloads', where:'user_key = ? AND file_id = ?', whereArgs:[_ownerKey,fileId], limit:1);
    return rows.isEmpty ? null : rows.first;
  }
  Future<List<Map<String, Object?>>> listDownloads() async => (await database).query('downloads', where:'user_key = ?', whereArgs:[_ownerKey], orderBy:'downloaded_at DESC');
  Future<int> deleteDownload(String fileId) async {
    final db = await database;
    final rows = await db.query('downloads', columns: ['local_path'], where: 'user_key = ? AND file_id = ?', whereArgs: [_ownerKey, fileId], limit: 1);
    if (rows.isEmpty) return 0;
    final file = File(rows.first['local_path']! as String);
    if (await file.exists()) await file.delete();
    return db.delete('downloads', where: 'user_key = ? AND file_id = ?', whereArgs: [_ownerKey, fileId]);
  }
  Future<int> pruneMissingDownloads() async {
    final db = await database;
    final rows = await listDownloads();
    var removed = 0;
    for (final row in rows) {
      final file = File(row['local_path']! as String);
      if (!await file.exists()) {
        removed += await db.delete('downloads', where: 'user_key = ? AND file_id = ?', whereArgs: [_ownerKey, row['file_id']]);
      }
    }
    return removed;
  }
  Future<int> clearOwnerData() async { final db = await database; final rows = await db.query('downloads', columns:['local_path'], where:'user_key = ?', whereArgs:[_ownerKey]); for (final row in rows) { final file = File(row['local_path']! as String); if (await file.exists()) await file.delete(); } await db.delete('cache', where:'substr(cache_key, 1, ?) = ?', whereArgs:[_ownerKey.length + 1, '$_ownerKey:']); await db.delete('downloads', where:'user_key = ?', whereArgs:[_ownerKey]); await db.delete('reading_positions', where:'user_key = ?', whereArgs:[_ownerKey]); return rows.length; }
  Future<int> removeWorkDownloads(String workId) async {
    final db = await database;
    final rows = await db.query('downloads', columns: ['local_path'], where: 'user_key = ? AND work_id = ?', whereArgs: [_ownerKey, workId]);
    for (final row in rows) {
      final file = File(row['local_path']! as String);
      if (await file.exists()) await file.delete();
    }
    return db.delete('downloads', where: 'user_key = ? AND work_id = ?', whereArgs: [_ownerKey, workId]);
  }
  Future<int?> readPage({required String userKey, required String resourceId, required String fileId}) async {
    final rows = await (await database).query('reading_positions', columns:['page_number'], where:'user_key = ? AND resource_id = ? AND file_id = ?', whereArgs:[userKey,resourceId,fileId], limit:1);
    return rows.isEmpty ? null : rows.first['page_number'] as int;
  }
}
