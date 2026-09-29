package org.homesync.mobile.domain.tracking

import android.os.Build
import android.os.FileObserver
import java.io.File

class FolderObserver(
    private val rootDir: File,
    private val onFileChanged: (File) -> Unit
) {
    private var observer: FileObserver? = null

    fun startWatching() {
        if (!rootDir.exists() || !rootDir.isDirectory) return

        val mask = FileObserver.CREATE or FileObserver.MODIFY or FileObserver.MOVED_TO
        observer = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            object : FileObserver(rootDir, mask) {
                override fun onEvent(event: Int, path: String?) {
                    if (path != null) {
                        onFileChanged(File(rootDir, path))
                    }
                }
            }
        } else {
            @Suppress("DEPRECATION")
            object : FileObserver(rootDir.absolutePath, mask) {
                override fun onEvent(event: Int, path: String?) {
                    if (path != null) {
                        onFileChanged(File(rootDir, path))
                    }
                }
            }
        }
        observer?.startWatching()
    }

    fun stopWatching() {
        observer?.stopWatching()
        observer = null
    }
}
