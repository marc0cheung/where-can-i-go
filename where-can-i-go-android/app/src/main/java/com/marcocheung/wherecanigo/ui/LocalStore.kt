package com.marcocheung.wherecanigo.ui

import android.util.Log
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.nio.file.StandardCopyOption

internal fun writeAtomic(file: File, text: String) {
    val parent = file.parentFile
    if (parent != null && !parent.isDirectory && !parent.mkdirs()) {
        throw IOException("Cannot create directory for ${file.name}")
    }
    val temp = File(parent, file.name + ".tmp")
    try {
        temp.outputStream().use { it.write(text.toByteArray(Charsets.UTF_8)); it.fd.sync() }
        Files.move(temp.toPath(), file.toPath(), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING)
    } finally {
        if (temp.exists() && !temp.delete()) Log.e("LocalStore", "Cannot remove incomplete temporary file")
    }
}

/** A durable rollback journal keeps app data and profile consistent after interrupted imports. */
internal object LocalStore {
    const val APP_DATA_FILE = "app_data.json"
    const val PROFILE_FILE = "user_profile.json"
    const val FRIENDS_FILE = "friends.json"
    const val IDENTITY_FILE = "sharing_identity.json"
    private const val JOURNAL_FILE = "data_transaction.json"
    private val allFiles = listOf(APP_DATA_FILE, PROFILE_FILE, FRIENDS_FILE, IDENTITY_FILE)

    fun recover(root: File) {
        val journal = File(root, JOURNAL_FILE)
        if (!journal.exists()) return
        val originals = try {
            JSONObject(journal.readText())
        } catch (failure: JSONException) {
            Log.e("LocalStore", "Corrupted transaction journal; removing it to restore startup", failure)
            if (!journal.delete()) Log.e("LocalStore", "Cannot remove corrupted transaction journal")
            return
        }
        allFiles.forEach { name ->
            if (!originals.has(name)) return@forEach
            val target = File(root, name)
            if (originals.isNull(name)) {
                if (target.exists() && !target.delete()) throw IOException("Cannot restore absent file")
            } else writeAtomic(target, originals.getString(name))
        }
        if (!journal.delete()) throw IOException("Cannot clear transaction journal")
    }

    fun begin(root: File, files: Collection<String> = allFiles) {
        recover(root)
        val original = JSONObject()
        files.filter { it in allFiles }.forEach { name ->
            original.put(name, File(root, name).takeIf(File::exists)?.readText() ?: JSONObject.NULL)
        }
        writeAtomic(File(root, JOURNAL_FILE), original.toString())
    }

    fun commit(root: File, app: JSONObject, profile: JSONObject) {
        val journal = File(root, JOURNAL_FILE)
        if (!journal.exists()) begin(root, listOf(APP_DATA_FILE, PROFILE_FILE))
        try {
            writeAtomic(File(root, APP_DATA_FILE), app.toString(2))
            writeAtomic(File(root, PROFILE_FILE), profile.toString())
            if (!journal.delete()) throw IOException("Cannot finalize data transaction")
        } catch (failure: Exception) {
            try { recover(root) } catch (rollback: Exception) { failure.addSuppressed(rollback) }
            throw failure
        }
    }
}
