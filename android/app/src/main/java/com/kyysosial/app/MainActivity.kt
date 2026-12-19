package com.kyysosial.app

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.runtime.*
import com.kyysosial.app.ui.DiscoveredPeer
import com.kyysosial.app.ui.ToolsEngineScreen

class MainActivity : ComponentActivity() {

    private var nsdManager: KyyNsdManager? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        setContent {
            var isScanning by remember { mutableStateOf(false) }
            var statusText by remember { mutableStateOf("Siap memindai layanan lokal (NSD)") }
            val peers = remember { mutableStateListOf<DiscoveredPeer>() }
            val logs = remember { mutableStateListOf("[init] TOOLS-ENGINE siap") }

            fun appendLog(msg: String) {
                logs.add(0, msg)
            }

            fun startDiscovery() {
                peers.clear()
                val manager = nsdManager ?: KyyNsdManager(this).also { nsdManager = it }
                manager.startDiscovery(
                    onServiceFound = { name, host, port ->
                        runOnUiThread {
                            if (peers.none { it.name == name && it.host == host && it.port == port }) {
                                peers.add(DiscoveredPeer(name = name, host = host, port = port))
                            }
                            statusText = "Terhubung ke ${peers.size} peer"
                            appendLog("[nsd] found $name ($host:$port)")
                        }
                    },
                    onError = { reason ->
                        runOnUiThread {
                            isScanning = false
                            statusText = "Error NSD: $reason"
                            appendLog("[nsd:err] $reason")
                        }
                    }
                )
                isScanning = true
                statusText = "Memindai jaringan lokal..."
                appendLog("[nsd] discovery started")
            }

            fun stopDiscovery() {
                nsdManager?.stopDiscovery()
                isScanning = false
                statusText = "Discovery dihentikan"
                appendLog("[nsd] discovery stopped")
            }

            DisposableEffect(Unit) {
                onDispose {
                    nsdManager?.stopDiscovery()
                }
            }

            ToolsEngineScreen(
                isScanning = isScanning,
                peers = peers,
                statusText = statusText,
                logs = logs,
                onToggleScan = {
                    if (isScanning) stopDiscovery() else startDiscovery()
                },
                onClearLogs = { logs.clear() }
            )
        }
    }
}
