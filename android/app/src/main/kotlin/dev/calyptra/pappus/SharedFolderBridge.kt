package dev.calyptra.pappus

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.FileNotFoundException
import java.io.IOException
import java.util.concurrent.Executors

/**
 * Reads and writes files in a folder the user picked in the system's dialog.
 *
 * The Storage Access Framework and not a path: it needs no permission in the
 * manifest, and the app gets to see that one folder and nothing else. The grant
 * is kept across restarts until `release`.
 *
 * Whoever serves the folder decides what it can do, so little is taken for
 * granted: not that a file can be renamed, nor that a new one gets the name
 * that was asked for. Fails with [UNAVAILABLE] when the folder itself cannot be
 * reached, and with [FAILED] for everything else.
 */
class SharedFolderBridge(private val activity: Activity, messenger: BinaryMessenger) {
    companion object {
        const val CHANNEL = "dev.calyptra.pappus/shared_folder"
        const val UNAVAILABLE = "unavailable"
        const val FAILED = "failed"
        private const val TAG = "SharedFolder"

        /** Ours among whatever else the activity starts for a result. */
        const val REQUEST_CODE = 0x910A

        private const val GRANT =
            Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION

        /** The device's own storage, whose ids are paths. */
        private const val DEVICE_STORAGE = "com.android.externalstorage.documents"
        private const val ANY_TYPE = "application/octet-stream"

        /** How often, and how far apart, to ask a cloud that is still loading. */
        private const val LOADING_TRIES = 10
        private const val LOADING_PAUSE_MS = 500L
    }

    private class UnavailableException(cause: Throwable? = null) : IOException(cause)

    private class Entry(
        val id: String,
        val name: String,
        val size: Long,
        val modified: Long,
        val isFolder: Boolean,
    )

    private val resolver = activity.contentResolver
    private val mainHandler = Handler(Looper.getMainLooper())

    /** One call after another, away from the main thread. */
    private val worker = Executors.newSingleThreadExecutor()

    /** The `pick` call waiting for the dialog. */
    private var pending: MethodChannel.Result? = null

    /**
     * What a folder held when it was last listed, by tree and folder. Only on
     * [worker]. Finding a file by name means listing its folder, which would be
     * done for every photo otherwise.
     */
    private val listed = HashMap<Pair<Uri, String>, Map<String, Entry>>()

    init {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler(::onMethodCall)
    }

    /** Lets what is under way finish; nothing new is accepted. */
    fun dispose() = worker.shutdown()

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "pick") {
            pick(result)
            return
        }
        val tree = Uri.parse(call.argument<String>("tree")!!)
        val folder = call.argument<String>("folder") ?: ""
        val name = call.argument<String>("name") ?: ""
        when (call.method) {
            "list" -> answer(result) {
                list(tree, folder).values.filter { !it.isFolder }.map {
                    mapOf("name" to it.name, "size" to it.size, "modified" to it.modified)
                }
            }
            "read" -> answer(result) { read(tree, folder, name) }
            "write" -> {
                val bytes = call.argument<ByteArray>("bytes")!!
                answer(result) { write(tree, folder, name, bytes) }
            }
            "delete" -> answer(result) { delete(tree, folder, name) }
            "release" -> answer(result) {
                listed.keys.removeAll { it.first == tree }
                try {
                    resolver.releasePersistableUriPermission(tree, GRANT)
                } catch (e: SecurityException) {
                    // Taken back in the system settings already.
                }
            }
            else -> result.notImplemented()
        }
    }

    /** Runs [action] on [worker] and hands its value to [result]. */
    private fun answer(result: MethodChannel.Result, action: () -> Any?) = worker.execute {
        val reply: () -> Unit = try {
            val value = action().let { if (it == Unit) null else it }
            ({ result.success(value) })
        } catch (e: Exception) {
            Log.w(TAG, "The shared folder did not work", e)
            // A SecurityException is a grant that is gone.
            val code = if (e is UnavailableException || e is SecurityException) {
                UNAVAILABLE
            } else {
                FAILED
            }
            ({ result.error(code, e.message, null) })
        }
        mainHandler.post(reply)
    }

    private fun pick(result: MethodChannel.Result) {
        // One dialog at a time; a second press is answered rather than left
        // waiting for a result that never comes.
        if (pending != null) {
            result.success(null)
            return
        }
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
                .addFlags(GRANT or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
            activity.startActivityForResult(intent, REQUEST_CODE)
            pending = result
        } catch (e: ActivityNotFoundException) {
            result.error(FAILED, "No app lets a folder be picked", null)
        }
    }

    /** The dialog's answer. Returns whether it was ours. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val result = pending ?: return true
        pending = null
        val tree = data?.data
        if (resultCode != Activity.RESULT_OK || tree == null) {
            result.success(null)
            return true
        }
        answer(result) {
            resolver.takePersistableUriPermission(tree, GRANT)
            mapOf("tree" to tree.toString(), "name" to describe(tree))
        }
        return true
    }

    /** What to call the folder: its path on the device, or else its name. */
    private fun describe(tree: Uri): String {
        val id = DocumentsContract.getTreeDocumentId(tree)
        if (tree.authority == DEVICE_STORAGE) return id.substringAfter(':').ifEmpty { id }
        return try {
            nameOf(document(tree, id))
        } catch (e: Exception) {
            null
        } ?: id
    }

    private fun document(tree: Uri, id: String): Uri =
        DocumentsContract.buildDocumentUriUsingTree(tree, id)

    private fun nameOf(document: Uri): String? =
        resolver.query(document, arrayOf(Document.COLUMN_DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }

    /** The id of [folder], or null when there is no such folder. */
    private fun folderId(tree: Uri, folder: String): String? {
        if (folder.isEmpty()) return DocumentsContract.getTreeDocumentId(tree)
        val known = listed[tree to ""]?.get(folder) ?: list(tree, "")[folder]
        return known?.takeIf { it.isFolder }?.id
    }

    private fun list(tree: Uri, folder: String): Map<String, Entry> {
        // Asked for anew, as the folder may have been replaced by another one.
        if (folder.isNotEmpty()) list(tree, "")
        val id = folderId(tree, folder)
        val entries = if (id == null) emptyMap() else children(tree, id)
        listed[tree to folder] = entries
        return entries
    }

    private fun children(tree: Uri, id: String): Map<String, Entry> {
        val uri = DocumentsContract.buildChildDocumentsUriUsingTree(tree, id)
        val columns = arrayOf(
            Document.COLUMN_DOCUMENT_ID,
            Document.COLUMN_DISPLAY_NAME,
            Document.COLUMN_SIZE,
            Document.COLUMN_LAST_MODIFIED,
            Document.COLUMN_MIME_TYPE,
        )
        repeat(LOADING_TRIES) {
            val cursor = try {
                resolver.query(uri, columns, null, null, null)
            } catch (e: IllegalArgumentException) {
                throw UnavailableException(e)
            } ?: throw UnavailableException()
            cursor.use {
                val extras = it.extras
                if (extras?.getString(DocumentsContract.EXTRA_ERROR) != null) {
                    throw UnavailableException()
                }
                if (extras?.getBoolean(DocumentsContract.EXTRA_LOADING) != true) {
                    val entries = LinkedHashMap<String, Entry>()
                    while (it.moveToNext()) {
                        val name = it.getString(1) ?: continue
                        entries[name] = Entry(
                            id = it.getString(0),
                            name = name,
                            size = if (it.isNull(2)) 0 else it.getLong(2),
                            modified = if (it.isNull(3)) 0 else it.getLong(3),
                            isFolder = it.getString(4) == Document.MIME_TYPE_DIR,
                        )
                    }
                    return entries
                }
            }
            Thread.sleep(LOADING_PAUSE_MS)
        }
        // Half a listing would make files look deleted.
        throw UnavailableException()
    }

    /**
     * Calls [action] with the file [name], and once more after looking again if
     * the one remembered is gone. Null when there is no such file.
     */
    private fun <T : Any> onFile(
        tree: Uri,
        folder: String,
        name: String,
        action: (Uri) -> T,
    ): T? {
        listed[tree to folder]?.get(name)?.let {
            try {
                return action(document(tree, it.id))
            } catch (e: FileNotFoundException) {
                // Replaced by a new file of that name, or deleted.
            } catch (e: IllegalArgumentException) {
                // The same, from a provider that says it another way.
            }
        }
        val entry = list(tree, folder)[name] ?: return null
        return action(document(tree, entry.id))
    }

    private fun read(tree: Uri, folder: String, name: String): ByteArray? =
        onFile(tree, folder, name) { file ->
            val stream = resolver.openInputStream(file) ?: throw FileNotFoundException(name)
            stream.use { it.readBytes() }
        }

    private fun overwrite(file: Uri, bytes: ByteArray) {
        // "w" alone leaves the end of a longer file in place on some versions.
        val stream = resolver.openOutputStream(file, "wt")
            ?: throw FileNotFoundException(file.toString())
        stream.use { it.write(bytes) }
    }

    /**
     * A new file is renamed into place, so that nobody takes half a photo for a
     * whole one. An existing one is overwritten, since a rename cannot replace a
     * file here: that is a trip's file, and half of one is not taken for a trip.
     */
    private fun write(tree: Uri, folder: String, name: String, bytes: ByteArray) {
        if (onFile(tree, folder, name) { overwrite(it, bytes) } != null) return

        val parent = folderId(tree, folder)
            ?: DocumentsContract.getTreeDocumentId(tree).let { root ->
                create(tree, root, Document.MIME_TYPE_DIR, folder)
                list(tree, "")
                folderId(tree, folder) ?: throw IOException("No folder $folder")
            }
        val draftName = "$name.tmp"
        // Listed just now, when there was no file of that name.
        listed[tree to folder]?.get(draftName)?.let {
            DocumentsContract.deleteDocument(resolver, document(tree, it.id))
        }
        val draft = create(tree, parent, ANY_TYPE, draftName)
        try {
            overwrite(draft, bytes)
            val file = DocumentsContract.renameDocument(resolver, draft, name) ?: draft
            checkName(file, name)
        } catch (e: Exception) {
            discard(draft)
            Log.i(TAG, "No renaming here, writing in place", e)
            val file = create(tree, parent, ANY_TYPE, name)
            try {
                overwrite(file, bytes)
            } catch (e: Exception) {
                discard(file)
                throw e
            }
        }
        listed.remove(tree to folder)
    }

    private fun create(tree: Uri, parent: String, type: String, name: String): Uri {
        val file = DocumentsContract.createDocument(resolver, document(tree, parent), type, name)
            ?: throw IOException("Could not create $name")
        checkName(file, name)
        return file
    }

    /**
     * A provider may change a name, to "x (1)" where there is an x already. Under
     * another name a file would never be found again, and written once more every
     * time.
     */
    private fun checkName(file: Uri, name: String) {
        val actual = nameOf(file)
        if (actual == name) return
        discard(file)
        throw IOException("Asked for $name, got $actual")
    }

    private fun discard(file: Uri) {
        try {
            DocumentsContract.deleteDocument(resolver, file)
        } catch (e: Exception) {
            // Gone already, or renamed.
        }
    }

    private fun delete(tree: Uri, folder: String, name: String) {
        onFile(tree, folder, name) { DocumentsContract.deleteDocument(resolver, it) }
        listed.remove(tree to folder)
    }
}
