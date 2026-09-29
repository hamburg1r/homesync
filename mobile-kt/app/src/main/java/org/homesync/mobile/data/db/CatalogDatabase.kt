package org.homesync.mobile.data.db

import androidx.room.Database
import androidx.room.RoomDatabase
import org.homesync.mobile.data.db.dao.CatalogDao
import org.homesync.mobile.data.db.dao.FolderPinDao
import org.homesync.mobile.data.db.dao.IngestQueueDao
import org.homesync.mobile.data.db.dao.TrackingDao
import org.homesync.mobile.data.db.entities.CatalogFileEntity
import org.homesync.mobile.data.db.entities.CatalogTagEntity
import org.homesync.mobile.data.db.entities.FileAvailabilityEntity
import org.homesync.mobile.data.db.entities.FolderPinSubscriptionEntity
import org.homesync.mobile.data.db.entities.IngestQueueEntity
import org.homesync.mobile.data.db.entities.LocalTrackedFileEntity
import org.homesync.mobile.data.db.entities.ScanDirCacheEntity
import org.homesync.mobile.data.db.entities.SyncCursorEntity
import org.homesync.mobile.data.db.entities.TrackingRuleEntity

@Database(
    entities = [
        CatalogFileEntity::class,
        CatalogTagEntity::class,
        FileAvailabilityEntity::class,
        SyncCursorEntity::class,
        TrackingRuleEntity::class,
        LocalTrackedFileEntity::class,
        ScanDirCacheEntity::class,
        FolderPinSubscriptionEntity::class,
        IngestQueueEntity::class
    ],
    version = 1,
    exportSchema = false
)
abstract class CatalogDatabase : RoomDatabase() {
    abstract fun catalogDao(): CatalogDao
    abstract fun trackingDao(): TrackingDao
    abstract fun ingestQueueDao(): IngestQueueDao
    abstract fun folderPinDao(): FolderPinDao
}
