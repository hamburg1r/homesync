# Homesync Android (Kotlin + Jetpack Compose) Porting Roadmap & Specification

This document defines the functional and architectural requirements for porting `mobile/` (Flutter) to `mobile-kt/` (native Kotlin + Android Jetpack Compose + Room + Coroutines).

---

## 1. Architectural Principles & Invariants

1. **Selective Materialization**: The phone holds the catalog metadata replica (`listed` mode) and only downloads blobs for `cached` or `pinned` files.
2. **Content-Addressed Bytes (CAS)**: Files are identified by `file_id` + `content_hash` (Blake3). Blobs are stored under `blobs/blake3/ab/cd/<hash>` without file extensions.
3. **Database as Truth for Meaning**: The local SQLite (Room) DB is the source of truth for file metadata, tracking rules, local index, availability, and ingest queues.
4. **Resumable Uploads**: Uploading phone-tracked files uses chunked resumable `PATCH /v1/blob-uploads/{id}` to survive network blips.
5. **Background Reliability**: Background uploads run in an Android Foreground Service (`FOREGROUND_SERVICE_DATA_SYNC`) with persistent notifications and battery optimization exemptions.
6. **Active File Observation**: Along with storage scanning, Android `FileObserver` (inotify-backed) monitors configured tracking folders to react to new/modified files in real time.

---

## 2. Flutter to Kotlin Module Mapping

| Flutter Component (`mobile/`) | Kotlin Target (`mobile-kt/`) | Responsibility |
|---|---|---|
| `lib/features/catalog/data/api/homesync_api.dart` | `org.homesync.mobile.data.api.HomesyncApi` | HTTP client for `/v1` endpoints (Retrofit / OkHttp + resumable PATCH) |
| `lib/features/catalog/data/content_hash.dart` | `org.homesync.mobile.core.crypto.Blake3Hasher` | Blake3 256-bit hash calculation for files & streams |
| `lib/features/catalog/data/local_blob_store.dart` | `org.homesync.mobile.data.storage.LocalBlobStore` | On-device CAS blob storage (`blobs/blake3/ab/cd/<hash>`) |
| `lib/features/catalog/data/local_thumb_store.dart` | `org.homesync.mobile.data.storage.LocalThumbStore` | On-device thumbnail cache storage |
| `lib/features/catalog/data/local_db/*` | `org.homesync.mobile.data.db.*` | Room DB (`CatalogDatabase`), DAOs, and Entities |
| `lib/features/catalog/data/sync/catalog_sync.dart` | `org.homesync.mobile.domain.sync.CatalogSync` | Pull delta sync from PC catalog, handle cursors, device register/reclaim/reset |
| `lib/features/catalog/data/sync/pin_service.dart` | `org.homesync.mobile.domain.sync.PinService` | Materialize/pin file bytes from server CAS to local storage |
| `lib/features/catalog/data/sync/folder_pin_service.dart` | `org.homesync.mobile.domain.sync.FolderPinService` | Auto-pin new server files matching subscribed folder paths |
| `lib/features/catalog/data/sync/ingest_service.dart` | `org.homesync.mobile.domain.sync.IngestService` | Hash & upload local files to server CAS store |
| `lib/features/catalog/data/sync/ingest_queue.dart` | `org.homesync.mobile.data.db.dao.IngestQueueDao` | Durable queue of pending blob uploads |
| `lib/features/catalog/data/sync/deletion_outbox.dart` | `org.homesync.mobile.domain.sync.DeletionOutbox` | Outbox for local deletions to sync to server |
| `lib/features/catalog/data/sync/background_ingest_runner.dart` | `org.homesync.mobile.service.BackgroundIngestService` | Foreground service for 24/7 background syncing |
| `lib/features/tracking/data/device_scanner.dart` | `org.homesync.mobile.domain.tracking.DeviceScanner` | Scan storage roots, match rules, detect mtime/size changes |
| `lib/features/tracking/data/tracking_pattern.dart` | `org.homesync.mobile.domain.tracking.TrackingPattern` | Rule glob/regex pattern matcher |
| *New (inotify)* | `org.homesync.mobile.domain.tracking.FolderObserver` | Native `FileObserver` for real-time folder change detection |
| `lib/features/settings/data/settings_store.dart` | `org.homesync.mobile.data.settings.SettingsStore` | Preferences DataStore (URL, device name/id, background toggles) |
| `lib/features/catalog/presentation/*` | `org.homesync.mobile.ui.catalog.*` | Jetpack Compose screens for Catalog browse, tree/flat, drawer, details |
| `lib/features/settings/presentation/*` | `org.homesync.mobile.ui.settings.*` | Jetpack Compose screens for Server config, Tracking rules, Folder pins |

---

## 3. Database Schema Specification (Room)

The database schema must maintain parity with Drift schema version 7:

1. **`catalog_files`**:
   - `file_id` (TEXT PK), `content_hash` (TEXT), `hash_algo` (TEXT), `size_bytes` (INTEGER), `mime_type` (TEXT?), `title` (TEXT?), `notes` (TEXT?), `source_kind` (TEXT), `source_device_id` (TEXT?), `relative_path` (TEXT?), `created_at` (TEXT), `updated_at` (TEXT), `deleted_at` (TEXT?), `bound_to_server` (INTEGER).
2. **`catalog_tags`**:
   - `file_id` (TEXT), `tag` (TEXT). PK: `(file_id, tag)`.
3. **`file_availability`**:
   - `file_id` (TEXT), `device_id` (TEXT), `mode` (TEXT: listed/cached/pinned), `pinned_path` (TEXT?), `pinned_at` (TEXT?), `last_accessed_at` (TEXT?), `updated_at` (TEXT). PK: `(file_id, device_id)`.
4. **`sync_cursors`**:
   - `key` (TEXT PK), `cursor_value` (TEXT). Keys: `delta_cursor`, `purge_cursor`.
5. **`tracking_rules`**:
   - `id` (TEXT PK), `name` (TEXT), `kind` (TEXT: regex/folder/file), `pattern_or_uri` (TEXT), `enabled` (INTEGER), `created_at` (TEXT), `parent_id` (TEXT?), `tags_json` (TEXT), `source_kind` (TEXT?), `bind_to_server` (INTEGER).
6. **`local_tracked_files`**:
   - `local_path` (TEXT PK), `rule_id` (TEXT?), `file_id` (TEXT?), `content_hash` (TEXT?), `title` (TEXT?), `size_bytes` (INTEGER), `mtime_ms` (INTEGER?), `mime_type` (TEXT?), `source_kind` (TEXT), `seen_at` (TEXT), `ingest_status` (TEXT: pending/synced/failed/untracked).
7. **`scan_dir_cache`**:
   - `dir_path` (TEXT PK), `mtime_ms` (INTEGER), `scanned_at` (TEXT).
8. **`folder_pin_subscriptions`**:
   - `id` (TEXT PK), `folder_prefix` (TEXT), `destination_dir` (TEXT?), `enabled` (INTEGER), `created_at` (TEXT).
9. **`ingest_queue`**:
   - `id` (TEXT PK), `content_hash` (TEXT), `hash_algo` (TEXT), `size_bytes` (INTEGER), `mime_type` (TEXT?), `title` (TEXT?), `source_kind` (TEXT), `relative_path` (TEXT?), `source_path` (TEXT?), `replace_file_id` (TEXT?), `tags_json` (TEXT), `created_at` (TEXT).

---

## 4. Porting Roadmap & Milestones

### Milestone 1: Core Foundation & Tooling
- [ ] Gradle build setup (Android Gradle Plugin, Kotlin 2.x, Compose, KSP, Room, Hilt).
- [ ] Blake3 native/Java hashing implementation (`Blake3Hasher`).
- [ ] Room Database setup with DAOs and migrations.
- [ ] DataStore / SharedPreferences settings store (`SettingsStore`).
- [ ] OkHttp / Retrofit API client (`HomesyncApi`) with resumable blob upload support.

### Milestone 2: Catalog Synchronization & Identity
- [ ] Device identity lifecycle (UUID generation, registration, reclaim, reset).
- [ ] `CatalogSync` implementation for incremental `GET /v1/catalog/delta` with cursors.
- [ ] Availability tracking and soft-delete/tombstone handling.
- [ ] Unit & Scenario tests for catalog synchronization.

### Milestone 3: Tracking, Ingest & Real-Time Monitoring
- [ ] Tracking rule engine with regex and glob compilation (`TrackingPattern`).
- [ ] Storage scanner (`DeviceScanner`) with mtime/size caching and digest reuse.
- [ ] Ingest service (`IngestService`) with durable queue (`IngestQueue`).
- [ ] Android `FileObserver` (`FolderObserver`) for inotify-backed live folder observation.
- [ ] Outbox synchronization for deletes (`DeletionOutbox`).

### Milestone 4: Background Execution & Materialization
- [ ] Foreground Service (`BackgroundIngestService`) for 24/7 background syncing.
- [ ] Persistent notification channel with live progress reporting.
- [ ] Battery optimization exemption flow and system settings intents.
- [ ] Blob download & pin service (`PinService`) with integrity verification.
- [ ] Folder pin subscriptions (`FolderPinService`) to auto-pin matching server files.

### Milestone 5: Jetpack Compose UI
- [ ] Dynamic Color Material 3 theme (`Theme.kt`, `Color.kt`).
- [ ] Catalog browse screen with flat list and tree folder drill-down views.
- [ ] Navigation drawer with filter modes (All, Tracked, Untracked, Groups, Removed from PC).
- [ ] File details bottom sheet with metadata, pin/unpin action, and local file open.
- [ ] Settings sheet:
  - Server connection & device identity management (Reclaim/Reset).
  - Background sync 24/7 toggle & battery optimization status.
  - Tracking rules list, add/edit dialogs (Regex, Folder, File, include-rules).
  - Folder pin subscriptions management.
  - Server maintenance triggers (GC, status).
- [ ] KeePass conflict resolution bottom sheet.

### Milestone 6: Test Parity & Verification
- [ ] Port all scenario test suites from Flutter (`mobile/test/scenarios/`) to JUnit/Robolectric.
- [ ] Verify background sync resilience against process kill and network disconnects.
