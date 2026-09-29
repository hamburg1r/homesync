package org.homesync.mobile.data.db.dao

import androidx.room.Dao
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query
import androidx.room.Transaction
import kotlinx.coroutines.flow.Flow
import org.homesync.mobile.data.db.entities.CatalogFileEntity
import org.homesync.mobile.data.db.entities.CatalogTagEntity
import org.homesync.mobile.data.db.entities.FileAvailabilityEntity
import org.homesync.mobile.data.db.entities.FolderPinSubscriptionEntity
import org.homesync.mobile.data.db.entities.IngestQueueEntity
import org.homesync.mobile.data.db.entities.LocalTrackedFileEntity
import org.homesync.mobile.data.db.entities.ScanDirCacheEntity
import org.homesync.mobile.data.db.entities.SyncCursorEntity
import org.homesync.mobile.data.db.entities.TrackingRuleEntity

@Dao
interface CatalogDao {
    @Query("SELECT * FROM catalog_files WHERE file_id = :fileId")
    suspend fun getFile(fileId: String): CatalogFileEntity?

    @Query("SELECT * FROM catalog_files WHERE deleted_at IS NULL ORDER BY updated_at DESC")
    fun watchActiveFiles(): Flow<List<CatalogFileEntity>>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertFile(file: CatalogFileEntity)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertFiles(files: List<CatalogFileEntity>)

    @Query("DELETE FROM catalog_files WHERE file_id = :fileId")
    suspend fun deleteFile(fileId: String)

    @Query("SELECT tag FROM catalog_tags WHERE file_id = :fileId ORDER BY tag ASC")
    suspend fun getTagsForFile(fileId: String): List<String>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertTags(tags: List<CatalogTagEntity>)

    @Query("DELETE FROM catalog_tags WHERE file_id = :fileId")
    suspend fun deleteTagsForFile(fileId: String)

    @Transaction
    suspend fun setFileTags(fileId: String, tags: List<String>) {
        deleteTagsForFile(fileId)
        insertTags(tags.map { CatalogTagEntity(fileId, it) })
    }

    // Availability
    @Query("SELECT * FROM file_availability WHERE file_id = :fileId AND device_id = :deviceId")
    suspend fun getAvailability(fileId: String, deviceId: String): FileAvailabilityEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertAvailability(availability: FileAvailabilityEntity)

    @Query("DELETE FROM file_availability WHERE device_id = :deviceId")
    suspend fun clearAvailabilityForDevice(deviceId: String)

    // Cursors
    @Query("SELECT cursor_value FROM sync_cursors WHERE `key` = :key")
    suspend fun getCursor(key: String): String?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun setCursor(cursor: SyncCursorEntity)

    @Query("DELETE FROM sync_cursors WHERE `key` = :key")
    suspend fun clearCursor(key: String)
}

@Dao
interface TrackingDao {
    @Query("SELECT * FROM tracking_rules ORDER BY created_at ASC")
    fun watchRules(): Flow<List<TrackingRuleEntity>>

    @Query("SELECT * FROM tracking_rules ORDER BY created_at ASC")
    suspend fun listRules(): List<TrackingRuleEntity>

    @Query("SELECT * FROM tracking_rules WHERE id = :id")
    suspend fun getRule(id: String): TrackingRuleEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertRule(rule: TrackingRuleEntity)

    @Query("DELETE FROM tracking_rules WHERE id = :id OR parent_id = :id")
    suspend fun deleteRuleAndChildren(id: String)

    @Query("UPDATE tracking_rules SET enabled = :enabled WHERE id = :id")
    suspend fun setRuleEnabled(id: String, enabled: Boolean)

    // Local tracked files
    @Query("SELECT * FROM local_tracked_files ORDER BY seen_at DESC")
    fun watchLocalFiles(): Flow<List<LocalTrackedFileEntity>>

    @Query("SELECT * FROM local_tracked_files WHERE local_path = :path")
    suspend fun getLocalFile(path: String): LocalTrackedFileEntity?

    @Query("SELECT * FROM local_tracked_files")
    suspend fun listLocalFiles(): List<LocalTrackedFileEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertLocalFile(file: LocalTrackedFileEntity)

    @Query("DELETE FROM local_tracked_files WHERE local_path = :path")
    suspend fun deleteLocalFile(path: String)

    @Query("SELECT * FROM local_tracked_files WHERE ingest_status IN ('pending', 'failed') AND rule_id IS NOT NULL")
    suspend fun listNeedingIngest(): List<LocalTrackedFileEntity>

    // Scan dir cache
    @Query("DELETE FROM scan_dir_cache")
    suspend fun clearScanDirCache()

    @Query("DELETE FROM scan_dir_cache WHERE dir_path LIKE :prefix || '%'")
    suspend fun clearScanDirCachePrefix(prefix: String)
}

@Dao
interface IngestQueueDao {
    @Query("SELECT * FROM ingest_queue ORDER BY created_at ASC")
    suspend fun list(): List<IngestQueueEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun enqueue(item: IngestQueueEntity)

    @Query("DELETE FROM ingest_queue WHERE id = :id")
    suspend fun remove(id: String)

    @Query("DELETE FROM ingest_queue WHERE source_path IN (:paths)")
    suspend fun removeBySourcePaths(paths: List<String>)
}

@Dao
interface FolderPinDao {
    @Query("SELECT * FROM folder_pin_subscriptions ORDER BY created_at ASC")
    fun watchSubscriptions(): Flow<List<FolderPinSubscriptionEntity>>

    @Query("SELECT * FROM folder_pin_subscriptions WHERE enabled = 1")
    suspend fun listActive(): List<FolderPinSubscriptionEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertSubscription(sub: FolderPinSubscriptionEntity)

    @Query("DELETE FROM folder_pin_subscriptions WHERE id = :id")
    suspend fun deleteSubscription(id: String)
}
