import 'dart:io';

import 'package:drift/drift.dart';
import 'package:homesync_mobile/core/logging/app_log.dart';
import 'package:homesync_mobile/features/catalog/data/local_blob_store.dart';
import 'package:homesync_mobile/features/catalog/data/local_db/catalog_database.dart';
import 'package:homesync_mobile/features/catalog/data/models/catalog_models.dart';
import 'package:homesync_mobile/features/catalog/data/sync/device_identity.dart';
import 'package:injectable/injectable.dart';

/// Catalog mirror access for sync + UI (hides Drift details).
@lazySingleton
class CatalogRepository {
  CatalogRepository(
    this._db,
    this._log,
    this._blobs,
    this._identity,
  );

  final CatalogDatabase _db;
  final AppLog _log;
  final LocalBlobStore _blobs;
  final DeviceIdentity _identity;

  CatalogDatabase get database => _db;

  Future<void> close() => _db.close();

  Future<String?> getDeltaCursor() async {
    final row = await (_db.select(_db.syncMetaEntries)
          ..where((t) => t.key.equals(_deltaCursorKey)))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> setDeltaCursor(String cursor) async {
    await _db
        .into(_db.syncMetaEntries)
        .insertOnConflictUpdate(
          SyncMetaEntriesCompanion.insert(key: _deltaCursorKey, value: cursor),
        );
  }

  Future<void> clearDeltaCursor() async {
    await (_db.delete(_db.syncMetaEntries)
          ..where((t) => t.key.equals(_deltaCursorKey)))
        .go();
  }

  Future<String?> getPurgeCursor() async {
    final row = await (_db.select(_db.syncMetaEntries)
          ..where((t) => t.key.equals(_purgeCursorKey)))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> setPurgeCursor(String cursor) async {
    await _db
        .into(_db.syncMetaEntries)
        .insertOnConflictUpdate(
          SyncMetaEntriesCompanion.insert(key: _purgeCursorKey, value: cursor),
        );
  }

  Future<void> clearPurgeCursor() async {
    await (_db.delete(_db.syncMetaEntries)
          ..where((t) => t.key.equals(_purgeCursorKey)))
        .go();
  }

  /// Drop local availability rows for a device (after reclaim / reset).
  Future<void> clearAvailabilityForDevice(String deviceId) async {
    await (_db.delete(_db.catalogAvailability)
          ..where((a) => a.deviceId.equals(deviceId)))
        .go();
  }

  Future<void> applyDelta(CatalogDelta delta) async {
    final deviceId = await _identity.ensureDeviceId();
    await _db.transaction(() async {
      for (final tag in delta.tags) {
        await _db
            .into(_db.catalogTags)
            .insertOnConflictUpdate(
              CatalogTagsCompanion.insert(
                tagId: tag.tagId,
                name: tag.name,
                color: Value(tag.color),
              ),
            );
      }

      for (final file in delta.files) {
        await _db
            .into(_db.catalogFiles)
            .insertOnConflictUpdate(
              CatalogFilesCompanion.insert(
                fileId: file.fileId,
                contentHash: file.contentHash,
                hashAlgo: file.hashAlgo,
                mimeType: Value(file.mimeType),
                sizeBytes: file.sizeBytes,
                title: Value(file.title),
                notes: Value(file.notes),
                takenAt: Value(file.takenAt),
                createdAt: file.createdAt,
                updatedAt: file.updatedAt,
                deletedAt: Value(file.deletedAt),
              ),
            );
        await (_db.delete(_db.catalogFileTags)
              ..where((t) => t.fileId.equals(file.fileId)))
            .go();

        // Tombstone: drop local bytes when bound (pin/CAS + tracked origin paths).
        if (file.deletedAt != null) {
          final bound = await _isBoundToServer(file.fileId);
          if (bound) {
            await _discardLocalMaterialization(
              fileId: file.fileId,
              algo: file.hashAlgo,
              contentHash: file.contentHash,
              includeOrigins: true,
            );
          }
          await clearBoundToServer(file.fileId);
          await _demoteAvailability(file.fileId, deviceId);
        }

        // Default remote files to listed for this device unless server sent a row.
        final existing = await (_db.select(_db.catalogAvailability)
              ..where(
                (a) =>
                    a.fileId.equals(file.fileId) & a.deviceId.equals(deviceId),
              ))
            .getSingleOrNull();
        if (existing == null) {
          await _db.into(_db.catalogAvailability).insert(
                CatalogAvailabilityCompanion.insert(
                  fileId: file.fileId,
                  deviceId: deviceId,
                  mode: AvailabilityMode.listed.wire,
                  updatedAt: file.updatedAt,
                ),
              );
        }
      }

      for (final ft in delta.fileTags) {
        await _db
            .into(_db.catalogFileTags)
            .insertOnConflictUpdate(
              CatalogFileTagsCompanion.insert(
                fileId: ft.fileId,
                tagId: ft.tagId,
              ),
            );
      }

      // Replace mirrored paths for files in this page (provenance).
      final pathFileIds = {
        ...delta.paths.map((p) => p.fileId),
        ...delta.files.map((f) => f.fileId),
      };
      for (final fileId in pathFileIds) {
        await (_db.delete(_db.catalogPaths)
              ..where((t) => t.fileId.equals(fileId)))
            .go();
      }
      for (final path in delta.paths) {
        await _db.into(_db.catalogPaths).insert(
              CatalogPathsCompanion.insert(
                id: path.id,
                fileId: path.fileId,
                rootId: Value(path.rootId),
                relativePath: path.relativePath,
                sourceKind: path.sourceKind,
                sourceDeviceId: Value(path.sourceDeviceId),
                isCurrent: Value(path.isCurrent),
                seenAt: path.seenAt,
                goneAt: Value(path.goneAt),
              ),
            );
      }

      final tombstonedIds = {
        for (final f in delta.files)
          if (f.deletedAt != null) f.fileId,
      };

      for (final avail in delta.availability) {
        // Only persist this phone's availability locally.
        if (avail.deviceId != deviceId) continue;
        // Soft-deleted files are not pinned/cached on the phone.
        if (tombstonedIds.contains(avail.fileId)) continue;
        final local = await (_db.select(_db.catalogFiles)
              ..where((f) => f.fileId.equals(avail.fileId)))
            .getSingleOrNull();
        if (local?.deletedAt != null) continue;
        await _db
            .into(_db.catalogAvailability)
            .insertOnConflictUpdate(
              CatalogAvailabilityCompanion.insert(
                fileId: avail.fileId,
                deviceId: avail.deviceId,
                mode: AvailabilityMode.parse(avail.mode).wire,
                updatedAt: avail.updatedAt,
              ),
            );
      }

      if (delta.nextCursor.isNotEmpty) {
        await _db
            .into(_db.syncMetaEntries)
            .insertOnConflictUpdate(
              SyncMetaEntriesCompanion.insert(
                key: _deltaCursorKey,
                value: delta.nextCursor,
              ),
            );
      }

      for (final purge in delta.purged) {
        await _hardDeleteLocalFile(purge.fileId);
      }
      if (delta.nextPurgeCursor.isNotEmpty) {
        await _db
            .into(_db.syncMetaEntries)
            .insertOnConflictUpdate(
              SyncMetaEntriesCompanion.insert(
                key: _purgeCursorKey,
                value: delta.nextPurgeCursor,
              ),
            );
      }
    });
    _log.info(
      'catalog',
      'applyDelta files=${delta.files.length} tags=${delta.tags.length} '
      'paths=${delta.paths.length} availability=${delta.availability.length} '
      'purged=${delta.purged.length} '
      'cursor=${delta.nextCursor.isEmpty ? "(unchanged)" : delta.nextCursor}',
    );
  }

  /// Hard-delete a local catalog row and related mirrors (no server call).
  ///
  /// Local pin/CAS bytes are removed only when **Bound to server** (same as
  /// soft-delete tombstones). Unbound leftovers keep their on-device files.
  Future<void> forgetLocalFile(String fileId) async {
    await _hardDeleteLocalFile(fileId);
    _log.info('catalog', 'forgot local file $fileId');
  }

  /// Drop every soft-deleted local catalog row (Removed from PC list).
  Future<int> forgetAllTombstones() async {
    final rows = await (_db.select(_db.catalogFiles)
          ..where((f) => f.deletedAt.isNotNull()))
        .get();
    for (final row in rows) {
      await _hardDeleteLocalFile(row.fileId);
    }
    _log.info('catalog', 'forgot ${rows.length} local tombstones');
    return rows.length;
  }

  Future<void> _hardDeleteLocalFile(String fileId) async {
    final row = await (_db.select(_db.catalogFiles)
          ..where((f) => f.fileId.equals(fileId)))
        .getSingleOrNull();
    final bound = await _isBoundToServer(fileId);
    if (row != null) {
      if (bound) {
        await _discardLocalMaterialization(
          fileId: fileId,
          algo: row.hashAlgo,
          contentHash: row.contentHash,
          includeOrigins: true,
        );
      } else {
        // Drop mapping only — leave custom pin path / CAS bytes on disk.
        await clearPinLocalPath(fileId, deleteFile: false);
      }
    }
    await clearBoundToServer(fileId);
    await (_db.delete(_db.catalogFileTags)..where((t) => t.fileId.equals(fileId)))
        .go();
    await (_db.delete(_db.catalogPaths)..where((t) => t.fileId.equals(fileId)))
        .go();
    await (_db.delete(_db.catalogAvailability)
          ..where((t) => t.fileId.equals(fileId)))
        .go();
    await (_db.delete(_db.catalogFiles)..where((t) => t.fileId.equals(fileId)))
        .go();
  }

  Future<void> upsertAvailability({
    required String fileId,
    required String deviceId,
    required AvailabilityMode mode,
    required String updatedAt,
  }) async {
    await _db
        .into(_db.catalogAvailability)
        .insertOnConflictUpdate(
          CatalogAvailabilityCompanion.insert(
            fileId: fileId,
            deviceId: deviceId,
            mode: mode.wire,
            updatedAt: updatedAt,
          ),
        );
  }

  /// Upsert a single catalog file row (e.g. after phone ingest).
  Future<void> upsertFile(CatalogFile file) async {
    await _db.transaction(() async {
      await _db.into(_db.catalogFiles).insertOnConflictUpdate(
            CatalogFilesCompanion.insert(
              fileId: file.fileId,
              contentHash: file.contentHash,
              hashAlgo: file.hashAlgo,
              mimeType: Value(file.mimeType),
              sizeBytes: file.sizeBytes,
              title: Value(file.title),
              notes: Value(file.notes),
              takenAt: Value(file.takenAt),
              createdAt: file.createdAt,
              updatedAt: file.updatedAt,
              deletedAt: Value(file.deletedAt),
            ),
          );
    });
  }

  /// Apply a soft-delete tombstone locally (after `DELETE /v1/files/{id}`).
  /// Explicit phone-initiated remove always drops local bytes.
  Future<void> applyTombstone(CatalogFile file) async {
    await upsertFile(file);
    if (file.deletedAt != null) {
      await _discardLocalMaterialization(
        fileId: file.fileId,
        algo: file.hashAlgo,
        contentHash: file.contentHash,
        includeOrigins: true,
      );
      await clearBoundToServer(file.fileId);
      final deviceId = await _identity.ensureDeviceId();
      await _demoteAvailability(file.fileId, deviceId);
    }
  }

  /// Soft-deleted files are not pinned/cached anymore — keep mode as listed.
  Future<void> _demoteAvailability(String fileId, String deviceId) async {
    await upsertAvailability(
      fileId: fileId,
      deviceId: deviceId,
      mode: AvailabilityMode.listed,
      updatedAt: DateTime.now().toUtc().toIso8601String(),
    );
  }

  /// Drop local materialization for a tombstoned (or any) file without
  /// talking to the server. Catalog row stays.
  Future<void> discardLocalBytes(CatalogFile file) async {
    await _discardLocalMaterialization(
      fileId: file.fileId,
      algo: file.hashAlgo,
      contentHash: file.contentHash,
      includeOrigins: true,
    );
    await clearBoundToServer(file.fileId);
    final deviceId = await _identity.ensureDeviceId();
    await _demoteAvailability(file.fileId, deviceId);
    _log.info('catalog', 'discarded local bytes ${file.fileId}');
  }

  /// Delete pin/CAS bytes and, when requested, tracked phone-origin paths.
  Future<void> _discardLocalMaterialization({
    required String fileId,
    required String algo,
    required String contentHash,
    required bool includeOrigins,
  }) async {
    await clearPinLocalPath(fileId);
    await _deleteBlobIfUnreferenced(
      algo: algo,
      contentHash: contentHash,
      exceptFileId: fileId,
    );
    if (!includeOrigins) return;
    for (final origin in await originPathsForFileId(fileId)) {
      final originFile = File(origin);
      if (await originFile.exists()) {
        await originFile.delete();
        _log.info('catalog', 'discarded origin path $origin');
      }
      await (_db.update(_db.localTrackedFiles)
            ..where((t) => t.localPath.equals(origin)))
          .write(
        const LocalTrackedFilesCompanion(
          fileId: Value(null),
          contentHash: Value(null),
          ingestStatus: Value('pending'),
        ),
      );
    }
  }

  /// Opt-in: PC tombstone also deletes this pin's local bytes.
  Future<void> setBoundToServer(String fileId, {required bool bound}) async {
    if (!bound) {
      await clearBoundToServer(fileId);
      return;
    }
    await _db.into(_db.pinServerBinds).insertOnConflictUpdate(
          PinServerBindsCompanion.insert(
            fileId: fileId,
            deleteOnTombstone: const Value(true),
          ),
        );
    _log.info('catalog', 'bound to server $fileId');
  }

  Future<void> clearBoundToServer(String fileId) async {
    await (_db.delete(_db.pinServerBinds)
          ..where((t) => t.fileId.equals(fileId)))
        .go();
  }

  Future<String?> pinLocalPathForFileId(String fileId) async {
    final row = await (_db.select(_db.pinLocalPaths)
          ..where((t) => t.fileId.equals(fileId)))
        .getSingleOrNull();
    return row?.absolutePath;
  }

  /// All custom pin destination mappings (for folder-pin orphan cleanup).
  Future<List<({String fileId, String absolutePath})>> listPinLocalPaths() async {
    final rows = await _db.select(_db.pinLocalPaths).get();
    return [
      for (final r in rows) (fileId: r.fileId, absolutePath: r.absolutePath),
    ];
  }

  Future<void> setPinLocalPath(String fileId, String absolutePath) async {
    await _db.into(_db.pinLocalPaths).insertOnConflictUpdate(
          PinLocalPathsCompanion.insert(
            fileId: fileId,
            absolutePath: absolutePath,
          ),
        );
  }

  /// Delete the materialised file on disk (if any) and clear the mapping.
  Future<void> clearPinLocalPath(
    String fileId, {
    bool deleteFile = true,
  }) async {
    final path = await pinLocalPathForFileId(fileId);
    if (deleteFile && path != null) {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
        _log.info('catalog', 'deleted pin local path $path');
      }
    }
    await (_db.delete(_db.pinLocalPaths)
          ..where((t) => t.fileId.equals(fileId)))
        .go();
  }

  Future<bool> _isBoundToServer(String fileId) async {
    final row = await (_db.select(_db.pinServerBinds)
          ..where((t) => t.fileId.equals(fileId)))
        .getSingleOrNull();
    return row?.deleteOnTombstone ?? false;
  }

  /// All phone-origin paths for [fileId] (newest [seenAt] first).
  ///
  /// `local_tracked_files` is keyed by path, so one catalog file can have
  /// several origins (copies / re-scans). Never use getSingle* here.
  Future<List<String>> originPathsForFileId(String fileId) async {
    final rows = await (_db.select(_db.localTrackedFiles)
          ..where((t) => t.fileId.equals(fileId))
          ..orderBy([(t) => OrderingTerm.desc(t.seenAt)]))
        .get();
    return [for (final row in rows) row.localPath];
  }

  /// Preferred phone-origin path: an existing file, else newest tracked path.
  Future<String?> originPathForFileId(String fileId) async {
    final paths = await originPathsForFileId(fileId);
    if (paths.isEmpty) return null;
    for (final path in paths) {
      if (await File(path).exists()) return path;
    }
    return paths.first;
  }

  /// Best catalog relative path for display (provenance), if mirrored.
  Future<String?> primaryRelativePath(String fileId) async {
    final path = await _primaryPathRow(fileId);
    return path?.relativePath;
  }

  /// Primary relative path for many files (one paths table read).
  Future<Map<String, String>> mapPrimaryRelativePaths(
    Iterable<String> fileIds,
  ) async {
    final want = fileIds.toSet();
    if (want.isEmpty) return {};
    final rows = await _db.select(_db.catalogPaths).get();
    final byFile = <String, List<CatalogPathRow>>{};
    for (final row in rows) {
      if (!want.contains(row.fileId)) continue;
      byFile.putIfAbsent(row.fileId, () => []).add(row);
    }
    final out = <String, String>{};
    for (final e in byFile.entries) {
      final paths = e.value;
      paths.sort((a, b) => _pathRank(b).compareTo(_pathRank(a)));
      out[e.key] = paths.first.relativePath;
    }
    return out;
  }

  /// Active (non-tombstoned) files with a primary relative path, if any.
  Future<List<({CatalogFile file, String relativePath})>>
      listActiveFilesWithPrimaryPaths() async {
    final files = await listActiveFiles();
    if (files.isEmpty) return const [];
    final paths = await mapPrimaryRelativePaths(files.map((f) => f.fileId));
    return [
      for (final f in files)
        if (paths.containsKey(f.fileId))
          (file: f, relativePath: paths[f.fileId]!),
    ];
  }

  int _pathRank(CatalogPathRow p) {
    var score = 0;
    if (p.isCurrent && p.goneAt == null) score += 100;
    score += switch (p.sourceKind.toLowerCase()) {
      'whatsapp' => 50,
      'camera' => 40,
      'download' => 30,
      'misc' => 20,
      'manual' => 10,
      _ => 0,
    };
    return score;
  }

  Future<CatalogPathRow?> _primaryPathRow(String fileId) async {
    final paths = await (_db.select(_db.catalogPaths)
          ..where((p) => p.fileId.equals(fileId)))
        .get();
    if (paths.isEmpty) return null;
    paths.sort((a, b) => _pathRank(b).compareTo(_pathRank(a)));
    return paths.first;
  }

  Future<CatalogFile?> getFile(String fileId) async {
    final row = await (_db.select(_db.catalogFiles)
          ..where((f) => f.fileId.equals(fileId)))
        .getSingleOrNull();
    if (row == null) return null;
    final mapped = await _mapFilesWithTags([row]);
    return mapped.first;
  }

  /// Batch load catalog rows by id (one map pass — avoids N× getFile).
  Future<Map<String, CatalogFile>> mapFilesByIds(Iterable<String> fileIds) async {
    final want = fileIds.toSet();
    if (want.isEmpty) return {};
    final rows = await (_db.select(_db.catalogFiles)
          ..where((f) => f.fileId.isIn(want.toList())))
        .get();
    final mapped = await _mapFilesWithTags(rows);
    return {for (final f in mapped) f.fileId: f};
  }

  Future<List<CatalogFile>> listActiveFiles() async {
    final rows = await (_db.select(_db.catalogFiles)
          ..where((f) => f.deletedAt.isNull())
          ..orderBy([
            (f) => OrderingTerm.desc(f.updatedAt),
            (f) => OrderingTerm.desc(f.fileId),
          ]))
        .get();
    return _mapFilesWithTags(rows);
  }

  /// Soft-deleted rows still mirrored locally (drawer: Removed from PC).
  Future<List<CatalogFile>> listTombstonedFiles() async {
    final rows = await (_db.select(_db.catalogFiles)
          ..where((f) => f.deletedAt.isNotNull())
          ..orderBy([
            (f) => OrderingTerm.desc(f.deletedAt),
            (f) => OrderingTerm.desc(f.fileId),
          ]))
        .get();
    return _mapFilesWithTags(rows);
  }

  Stream<List<CatalogFile>> watchActiveFiles() {
    final query = _db.select(_db.catalogFiles)
      ..where((f) => f.deletedAt.isNull())
      ..orderBy([
        (f) => OrderingTerm.desc(f.updatedAt),
        (f) => OrderingTerm.desc(f.fileId),
      ]);
    return query.watch().asyncMap(_mapFilesWithTags);
  }

  Future<List<CatalogFile>> _mapFilesWithTags(List<CatalogFileRow> rows) async {
    if (rows.isEmpty) return const [];
    // SQLite variable limit (~999); keep bulk `isIn` queries under the cap.
    const chunkSize = 400;
    if (rows.length > chunkSize) {
      final out = <CatalogFile>[];
      for (var i = 0; i < rows.length; i += chunkSize) {
        final end = i + chunkSize > rows.length ? rows.length : i + chunkSize;
        out.addAll(await _mapFilesWithTags(rows.sublist(i, end)));
      }
      return out;
    }
    final deviceId = await _identity.ensureDeviceId();
    final ids = [for (final r in rows) r.fileId];

    // Bulk joins — avoid per-row round-trips on every watch/list.
    final tagByFile = await _tagNamesForMany(ids);
    final availRows = await (_db.select(_db.catalogAvailability)
          ..where(
            (a) => a.deviceId.equals(deviceId) & a.fileId.isIn(ids),
          ))
        .get();
    final modeByFile = {
      for (final a in availRows) a.fileId: AvailabilityMode.parse(a.mode),
    };
    final pinLocalRows = await (_db.select(_db.pinLocalPaths)
          ..where((t) => t.fileId.isIn(ids)))
        .get();
    final pinLocalByFile = {
      for (final r in pinLocalRows) r.fileId: r.absolutePath,
    };
    final bindRows = await (_db.select(_db.pinServerBinds)
          ..where((t) => t.fileId.isIn(ids)))
        .get();
    final boundByFile = {
      for (final r in bindRows) r.fileId: r.deleteOnTombstone,
    };
    final pathRows = await (_db.select(_db.catalogPaths)
          ..where((p) => p.fileId.isIn(ids)))
        .get();
    final pathsByFile = <String, List<CatalogPathRow>>{};
    for (final row in pathRows) {
      pathsByFile.putIfAbsent(row.fileId, () => []).add(row);
    }
    final originRows = await (_db.select(_db.localTrackedFiles)
          ..where((t) => t.fileId.isIn(ids))
          ..orderBy([(t) => OrderingTerm.desc(t.seenAt)]))
        .get();
    final originsByFile = <String, List<String>>{};
    for (final row in originRows) {
      final fileId = row.fileId;
      if (fileId == null) continue;
      originsByFile.putIfAbsent(fileId, () => []).add(row.localPath);
    }

    final blobHits = await Future.wait([
      for (final row in rows) _blobs.has(row.hashAlgo, row.contentHash),
    ]);
    final pinExists = await Future.wait([
      for (final row in rows)
        () async {
          final path = pinLocalByFile[row.fileId];
          if (path == null) return false;
          return File(path).exists();
        }(),
    ]);
    final originExists = await Future.wait([
      for (final row in rows)
        () async {
          final paths = originsByFile[row.fileId];
          if (paths == null || paths.isEmpty) return false;
          for (final path in paths) {
            if (await File(path).exists()) return true;
          }
          return false;
        }(),
    ]);

    final result = <CatalogFile>[];
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      final pathList = pathsByFile[row.fileId];
      String? sourceKind;
      if (pathList != null && pathList.isNotEmpty) {
        pathList.sort((a, b) => _pathRank(b).compareTo(_pathRank(a)));
        final kind = pathList.first.sourceKind.trim().toLowerCase();
        if (kind.isNotEmpty && kind != 'unknown') sourceKind = kind;
      }
      result.add(
        CatalogFile(
          fileId: row.fileId,
          contentHash: row.contentHash,
          hashAlgo: row.hashAlgo,
          mimeType: row.mimeType,
          sizeBytes: row.sizeBytes,
          title: row.title,
          notes: row.notes,
          takenAt: row.takenAt,
          createdAt: row.createdAt,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
          tags: tagByFile[row.fileId] ?? const [],
          availabilityMode: modeByFile[row.fileId] ?? AvailabilityMode.listed,
          hasLocalBytes: blobHits[i] || originExists[i] || pinExists[i],
          primarySourceKind: sourceKind,
          boundToServer: boundByFile[row.fileId] ?? false,
        ),
      );
    }
    return result;
  }

  Future<Map<String, List<String>>> _tagNamesForMany(List<String> fileIds) async {
    if (fileIds.isEmpty) return {};
    final query = _db.select(_db.catalogFileTags).join([
      innerJoin(
        _db.catalogTags,
        _db.catalogTags.tagId.equalsExp(_db.catalogFileTags.tagId),
      ),
    ])
      ..where(_db.catalogFileTags.fileId.isIn(fileIds))
      ..orderBy([OrderingTerm.asc(_db.catalogTags.name)]);
    final rows = await query.get();
    final out = <String, List<String>>{};
    for (final r in rows) {
      final ft = r.readTable(_db.catalogFileTags);
      final tag = r.readTable(_db.catalogTags);
      out.putIfAbsent(ft.fileId, () => []).add(tag.name);
    }
    return out;
  }

  /// Update mirrored provenance after ``PATCH /files/{id}`` source_kind.
  Future<void> setLocalSourceKind(String fileId, String sourceKind) async {
    final kind = sourceKind.trim().toLowerCase();
    await (_db.update(_db.catalogPaths)..where((t) => t.fileId.equals(fileId)))
        .write(CatalogPathsCompanion(sourceKind: Value(kind)));
  }

  Future<void> _deleteBlobIfUnreferenced({
    required String algo,
    required String contentHash,
    required String exceptFileId,
  }) async {
    final others = await (_db.select(_db.catalogFiles)
          ..where(
            (f) =>
                f.contentHash.equals(contentHash) &
                f.hashAlgo.equals(algo) &
                f.deletedAt.isNull() &
                f.fileId.isNotValue(exceptFileId),
          ))
        .get();
    if (others.isEmpty) {
      await _blobs.delete(algo, contentHash);
    }
  }

  /// All mirrored tags (for suggestions / autocomplete).
  Future<List<CatalogTag>> listAllTags() async {
    final rows = await (_db.select(_db.catalogTags)
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .get();
    return rows
        .map(
          (r) => CatalogTag(
            tagId: r.tagId,
            name: r.name,
            color: r.color,
          ),
        )
        .toList();
  }

  /// Replace local tags for a file using server tag rows; bump `updated_at`.
  Future<void> replaceFileTags({
    required String fileId,
    required List<CatalogTag> tags,
    required String updatedAt,
  }) async {
    await _db.transaction(() async {
      for (final tag in tags) {
        await _db.into(_db.catalogTags).insertOnConflictUpdate(
              CatalogTagsCompanion.insert(
                tagId: tag.tagId,
                name: tag.name,
                color: Value(tag.color),
              ),
            );
      }
      await (_db.delete(_db.catalogFileTags)
            ..where((t) => t.fileId.equals(fileId)))
          .go();
      for (final tag in tags) {
        await _db.into(_db.catalogFileTags).insert(
              CatalogFileTagsCompanion.insert(
                fileId: fileId,
                tagId: tag.tagId,
              ),
            );
      }
      await (_db.update(_db.catalogFiles)
            ..where((f) => f.fileId.equals(fileId)))
          .write(CatalogFilesCompanion(updatedAt: Value(updatedAt)));
    });
  }

  static const _deltaCursorKey = 'delta_cursor';
  static const _purgeCursorKey = 'purge_cursor';
}
