package com.kyysosial.app

import android.content.Context
import java.io.File
import org.json.JSONArray
import org.json.JSONObject

object KyyStorage {
    private const val ROOT_FOLDER = "KYY-SOSIAL"
    private val subfolders = listOf("RECEIVED_FILES", "VOICE_NOTES", "MEDIA", "PROFILE")

    fun rootDir(context: Context): File {
        val base = context.getExternalFilesDir(null) ?: context.filesDir
        return File(base, ROOT_FOLDER).apply { mkdirs() }
    }

    fun subfolder(context: Context, name: String): File {
        return File(rootDir(context), name).apply { mkdirs() }
    }

    fun prepareAll(context: Context) {
        subfolders.forEach { subfolder(context, it) }
    }

    fun loadMessages(context: Context): List<KyyWireMessage> {
        val file = File(rootDir(context), "messages.json")
        if (!file.isFile) return emptyList()
        return try {
            val array = JSONArray(file.readText())
            (0 until array.length()).mapNotNull { index ->
                val item = array.optJSONObject(index) ?: return@mapNotNull null
                KyyWireMessage(
                    id = item.getString("id"),
                    sender = item.getString("sender"),
                    type = item.getString("type"),
                    text = item.optString("text"),
                    fileName = item.optString("fileName").takeIf { it.isNotBlank() && it != "null" },
                    fileSize = item.optLong("fileSize"),
                    replyPreview = item.optString("replyPreview").takeIf { it.isNotBlank() && it != "null" },
                    timestampMillis = item.optLong("timestampMillis")
                )
            }
        } catch (error: Exception) {
            android.util.Log.e("KyyStorage", "Unable to load message history", error)
            emptyList()
        }
    }

    fun saveMessages(context: Context, messages: List<KyyWireMessage>) {
        val array = JSONArray()
        messages.forEach { message ->
            array.put(JSONObject().apply {
                put("id", message.id)
                put("sender", message.sender)
                put("type", message.type)
                put("text", message.text)
                put("fileName", message.fileName)
                put("fileSize", message.fileSize)
                put("replyPreview", message.replyPreview)
                put("timestampMillis", message.timestampMillis)
            })
        }
        try {
            File(rootDir(context), "messages.json").writeText(array.toString())
        } catch (error: Exception) {
            android.util.Log.e("KyyStorage", "Unable to save message history", error)
        }
    }
}
