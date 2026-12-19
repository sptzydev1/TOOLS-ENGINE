package com.kyysosial.app

import android.content.Context
import java.io.File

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
}
