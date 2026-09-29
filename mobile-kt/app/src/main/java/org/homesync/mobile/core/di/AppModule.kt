package org.homesync.mobile.core.di

import android.content.Context
import androidx.room.Room
import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.android.qualifiers.ApplicationContext
import dagger.hilt.components.SingletonComponent
import okhttp3.OkHttpClient
import okhttp3.logging.HttpLoggingInterceptor
import org.homesync.mobile.data.db.CatalogDatabase
import org.homesync.mobile.data.db.dao.CatalogDao
import org.homesync.mobile.data.db.dao.FolderPinDao
import org.homesync.mobile.data.db.dao.IngestQueueDao
import org.homesync.mobile.data.db.dao.TrackingDao
import java.util.concurrent.TimeUnit
import javax.inject.Singleton

@Module
@InstallIn(SingletonComponent::class)
object AppModule {

    @Provides
    @Singleton
    fun provideDatabase(@ApplicationContext context: Context): CatalogDatabase {
        return Room.databaseBuilder(
            context,
            CatalogDatabase::class.java,
            "catalog.db"
        ).fallbackToDestructiveMigration().build()
    }

    @Provides
    fun provideCatalogDao(db: CatalogDatabase): CatalogDao = db.catalogDao()

    @Provides
    fun provideTrackingDao(db: CatalogDatabase): TrackingDao = db.trackingDao()

    @Provides
    fun provideIngestQueueDao(db: CatalogDatabase): IngestQueueDao = db.ingestQueueDao()

    @Provides
    fun provideFolderPinDao(db: CatalogDatabase): FolderPinDao = db.folderPinDao()

    @Provides
    @Singleton
    fun provideOkHttpClient(): OkHttpClient {
        val logging = HttpLoggingInterceptor().apply {
            level = HttpLoggingInterceptor.Level.BASIC
        }
        return OkHttpClient.Builder()
            .addInterceptor(logging)
            .connectTimeout(15, TimeUnit.SECONDS)
            .readTimeout(120, TimeUnit.SECONDS)
            .writeTimeout(120, TimeUnit.SECONDS)
            .build()
    }
}
