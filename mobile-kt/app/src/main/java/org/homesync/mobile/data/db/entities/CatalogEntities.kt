package org.homesync.mobile.data.db.entities

import androidx.room.ColumnInfo
import androidx.room.Entity
import androidx.room.Index
import androidx.room.PrimaryKey

@Entity(
    tableName = "catalog_files",
    indices = [
        Index(value = ["relative_path"]),
        Index(value = ["deleted_at"])
    ]
)
data class CatalogFileEntity(
    @PrimaryKey
    @ColumnInfo(name = "file_id")
    val fileId: String,

    @ColumnInfo(name = "content_hash")
    val contentHash: String,

    @ColumnInfo(name = "hash_algo")
    val hashAlgo: String = "blake3",

    @ColumnInfo(name = "size_bytes")
    val sizeBytes: Long,

    @ColumnInfo(name = "mime_type")
    val mimeType: String? = null,

    @ColumnInfo(name = "title")
    val title: String? = null,

    @ColumnInfo(name = "notes")
    val notes: String? = null,

    @ColumnInfo(name = "source_kind")
    val sourceKind: String = "misc",

    @ColumnInfo(name = "source_device_id")
    val sourceDeviceId: String? = null,

    @ColumnInfo(name = "relative_path")
    val relativePath: String? = null,

    @ColumnInfo(name = "created_at")
    val createdAt: String,

    @ColumnInfo(name = "updated_at")
    val updatedAt: String,

    @ColumnInfo(name = "deleted_at")
    val deletedAt: String? = null,

    @ColumnInfo(name = "bound_to_server")
    val boundToServer: Boolean = false
)

@Entity(
    tableName = "catalog_tags",
    primaryKeys = ["file_id", "tag"]
)
data class CatalogTagEntity(
    @ColumnInfo(name = "file_id")
    val fileId: String,

    @ColumnInfo(name = "tag")
    val tag: String
)

@Entity(
    tableName = "file_availability",
    primaryKeys = ["file_id", "device_id"]
)
data class FileAvailabilityEntity(
    @ColumnInfo(name = "file_id")
    val fileId: String,

    @ColumnInfo(name = "device_id")
    val deviceId: String,

    @ColumnInfo(name = "mode")
    val mode: String, // listed, cached, pinned

    @ColumnInfo(name = "pinned_path")
    val pinnedPath: String? = null,

    @ColumnInfo(name = "pinned_at")
    val pinnedAt: String? = null,

    @ColumnInfo(name = "last_accessed_at")
    val lastAccessedAt: String? = null,

    @ColumnInfo(name = "updated_at")
    val updatedAt: String
)

@Entity(tableName = "sync_cursors")
data class SyncCursorEntity(
    @PrimaryKey
    @ColumnInfo(name = "key")
    val key: String,

    @ColumnInfo(name = "cursor_value")
    val cursorValue: String
)

@Entity(
    tableName = "tracking_rules",
    indices = [Index(value = ["parent_id"])]
)
data class TrackingRuleEntity(
    @PrimaryKey
    @ColumnInfo(name = "id")
    val id: String,

    @ColumnInfo(name = "name")
    val name: String,

    @ColumnInfo(name = "kind")
    val kind: String, // regex, folder, file

    @ColumnInfo(name = "pattern_or_uri")
    val patternOrUri: String,

    @ColumnInfo(name = "enabled")
    val enabled: Boolean,

    @ColumnInfo(name = "created_at")
    val createdAt: String,

    @ColumnInfo(name = "parent_id")
    val parentId: String? = null,

    @ColumnInfo(name = "tags_json")
    val tagsJson: String = "[]",

    @ColumnInfo(name = "source_kind")
    val sourceKind: String? = null,

    @ColumnInfo(name = "bind_to_server")
    val bindToServer: Boolean = false
)

@Entity(
    tableName = "local_tracked_files",
    indices = [
        Index(value = ["rule_id"]),
        Index(value = ["ingest_status"])
    ]
)
data class LocalTrackedFileEntity(
    @PrimaryKey
    @ColumnInfo(name = "local_path")
    val localPath: String,

    @ColumnInfo(name = "rule_id")
    val ruleId: String? = null,

    @ColumnInfo(name = "file_id")
    val fileId: String? = null,

    @ColumnInfo(name = "content_hash")
    val contentHash: String? = null,

    @ColumnInfo(name = "title")
    val title: String? = null,

    @ColumnInfo(name = "size_bytes")
    val sizeBytes: Long,

    @ColumnInfo(name = "mtime_ms")
    val mtimeMs: Long? = null,

    @ColumnInfo(name = "mime_type")
    val mimeType: String? = null,

    @ColumnInfo(name = "source_kind")
    val sourceKind: String = "misc",

    @ColumnInfo(name = "seen_at")
    val seenAt: String,

    @ColumnInfo(name = "ingest_status")
    val ingestStatus: String = "pending" // pending, synced, failed, untracked
)

@Entity(tableName = "scan_dir_cache")
data class ScanDirCacheEntity(
    @PrimaryKey
    @ColumnInfo(name = "dir_path")
    val dirPath: String,

    @ColumnInfo(name = "mtime_ms")
    val mtimeMs: Long,

    @ColumnInfo(name = "scanned_at")
    val scannedAt: String
)

@Entity(tableName = "folder_pin_subscriptions")
data class FolderPinSubscriptionEntity(
    @PrimaryKey
    @ColumnInfo(name = "id")
    val id: String,

    @ColumnInfo(name = "folder_prefix")
    val folderPrefix: String,

    @ColumnInfo(name = "destination_dir")
    val destinationDir: String? = null,

    @ColumnInfo(name = "enabled")
    val enabled: Boolean = true,

    @ColumnInfo(name = "created_at")
    val createdAt: String
)

@Entity(tableName = "ingest_queue")
data class IngestQueueEntity(
    @PrimaryKey
    @ColumnInfo(name = "id")
    val id: String,

    @ColumnInfo(name = "content_hash")
    val contentHash: String,

    @ColumnInfo(name = "hash_algo")
    val hashAlgo: String = "blake3",

    @ColumnInfo(name = "size_bytes")
    val sizeBytes: Long,

    @ColumnInfo(name = "mime_type")
    val mimeType: String? = null,

    @ColumnInfo(name = "title")
    val title: String? = null,

    @ColumnInfo(name = "source_kind")
    val sourceKind: String = "misc",

    @ColumnInfo(name = "relative_path")
    val relativePath: String? = null,

    @ColumnInfo(name = "source_path")
    val sourcePath: String? = null,

    @ColumnInfo(name = "replace_file_id")
    val replaceFileId: String? = null,

    @ColumnInfo(name = "tags_json")
    val tagsJson: String = "[]",

    @ColumnInfo(name = "created_at")
    val createdAt: String
)
