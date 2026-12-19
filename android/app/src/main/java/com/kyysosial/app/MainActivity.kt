package com.kyysosial.app

import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.*
import com.kyysosial.app.ui.ToolsEngineScreen
import java.io.File
import java.util.UUID

class MainActivity : ComponentActivity() {
    private var nsdManager: KyyNsdManager? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        KyyStorage.prepareAll(this)
        val manager = KyyNsdManager(this)
        nsdManager = manager

        setContent {
            val deviceName = remember { android.os.Build.MODEL.ifBlank { "Android" } }
            var statusText by remember { mutableStateOf("Memindai perangkat di jaringan lokal...") }
            val peers = remember { mutableStateListOf<LocalPeer>() }
            val messages = remember {
                mutableStateListOf<KyyWireMessage>().apply {
                    addAll(KyyStorage.loadMessages(this@MainActivity))
                }
            }
            var selectedPeerId by remember { mutableStateOf<String?>(null) }
            val selectedPeer = peers.firstOrNull { it.id == selectedPeerId }

            val filePicker = rememberLauncherForActivityResult(
                contract = ActivityResultContracts.GetContent()
            ) { uri ->
                if (uri != null) {
                    sendSelectedFile(
                        uri,
                        selectedPeer,
                        deviceName,
                        manager,
                        onStatus = { statusText = it },
                        onSent = { message ->
                            messages.add(message)
                            KyyStorage.saveMessages(this@MainActivity, messages.toList())
                        }
                    )
                }
            }

            DisposableEffect(manager) {
                manager.onMessageReceived = { message, receivedFile ->
                    runOnUiThread {
                        messages.add(
                            message.copy(
                                text = if (message.text.isBlank()) message.fileName.orEmpty() else message.text,
                                fileName = message.fileName
                            )
                        )
                        KyyStorage.saveMessages(this@MainActivity, messages.toList())
                        statusText = receivedFile?.let { "File diterima: ${message.fileName}" } ?: "Pesan diterima."
                    }
                }
                manager.onError = { error ->
                    runOnUiThread { statusText = error }
                }
                manager.start(deviceName) { foundPeers ->
                    runOnUiThread {
                        peers.clear()
                        peers.addAll(foundPeers)
                        if (selectedPeerId !in foundPeers.map { it.id }) {
                            selectedPeerId = foundPeers.firstOrNull()?.id
                        }
                        statusText = if (foundPeers.isEmpty()) {
                            "Memindai perangkat di jaringan lokal..."
                        } else {
                            "${foundPeers.size} perangkat terhubung di jaringan lokal."
                        }
                    }
                }
                onDispose { manager.stop() }
            }

            ToolsEngineScreen(
                deviceName = deviceName,
                statusText = statusText,
                peers = peers,
                messages = messages,
                selectedPeerId = selectedPeerId,
                onSelectPeer = { selectedPeerId = it.id },
                onSendText = { text ->
                    val peer = selectedPeer
                    if (peer != null && text.isNotBlank()) {
                        val message = KyyWireMessage(
                            id = UUID.randomUUID().toString(),
                            sender = deviceName,
                            type = "text",
                            text = text
                        )
                        manager.sendMessage(peer, message) { result ->
                            runOnUiThread {
                                result.onSuccess {
                                    messages.add(message)
                                    KyyStorage.saveMessages(this@MainActivity, messages.toList())
                                    statusText = "Pesan terkirim ke ${peer.name}."
                                }.onFailure {
                                    statusText = "Pesan gagal dikirim: ${it.localizedMessage}"
                                }
                            }
                        }
                    }
                },
                onPickFile = { filePicker.launch("*/*") }
            )
        }
    }

    override fun onDestroy() {
        nsdManager?.stop()
        nsdManager = null
        super.onDestroy()
    }

    private fun sendSelectedFile(
        uri: Uri,
        peer: LocalPeer?,
        deviceName: String,
        manager: KyyNsdManager,
        onStatus: (String) -> Unit,
        onSent: (KyyWireMessage) -> Unit
    ) {
        if (peer == null) {
            onStatus("Pilih perangkat yang terhubung terlebih dahulu.")
            return
        }
        try {
            val metadata = contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                if (!cursor.moveToFirst()) return@use null
                val nameIndex = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                val sizeIndex = cursor.getColumnIndex(OpenableColumns.SIZE)
                val fileName = if (nameIndex >= 0) cursor.getString(nameIndex) else null
                val size = if (sizeIndex >= 0 && !cursor.isNull(sizeIndex)) cursor.getLong(sizeIndex) else -1L
                fileName to size
            }
            val name = metadata?.first ?: "shared-${UUID.randomUUID()}"
            if ((metadata?.second ?: -1L) > 104_857_600L) {
                throw IllegalArgumentException("Ukuran file maksimum adalah 100 MB.")
            }
            val safeName = File(name).name
            val cacheFile = File(cacheDir, "${UUID.randomUUID()}-$safeName")
            contentResolver.openInputStream(uri)?.use { input ->
                cacheFile.outputStream().use { output -> input.copyTo(output) }
            } ?: throw IllegalStateException("File tidak dapat dibuka.")
            if (cacheFile.length() > 104_857_600L) {
                cacheFile.delete()
                throw IllegalArgumentException("Ukuran file maksimum adalah 100 MB.")
            }

            val message = KyyWireMessage(
                id = UUID.randomUUID().toString(),
                sender = deviceName,
                type = "file",
                text = safeName,
                fileName = safeName,
                fileSize = cacheFile.length()
            )
            manager.sendMessage(peer, message, cacheFile) { result ->
                runOnUiThread {
                    result.onSuccess {
                        onStatus("File terkirim ke ${peer.name}.")
                        onSent(message)
                    }.onFailure {
                        onStatus("File gagal dikirim: ${it.localizedMessage}")
                    }
                    cacheFile.delete()
                }
            }
        } catch (error: Exception) {
            onStatus("File gagal disiapkan: ${error.localizedMessage}")
        }
    }
}
