package com.kyysosial.app

import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        KyyStorage.prepareAll(this)
        val nsd = KyyNsdManager(this)

        setContent {
            var tab by remember { mutableStateOf(KyyTab.HOME) }
            var deviceName by remember { mutableStateOf(Build.MODEL ?: "Android KYY") }
            var peers by remember { mutableStateOf<List<LocalPeer>>(emptyList()) }
            var statusNote by remember { mutableStateOf("Siap di jaringan lokal") }

            DisposableEffect(deviceName) {
                nsd.start(deviceName) { discovered ->
                    peers = discovered
                }
                onDispose { nsd.stop() }
            }

            Scaffold(
                topBar = {
                    Column(modifier = Modifier.padding(16.dp)) {
                        Text("KYY SOSIAL", style = MaterialTheme.typography.titleLarge)
                        Text("${tab.label} • $deviceName", style = MaterialTheme.typography.bodySmall)
                    }
                },
                bottomBar = {
                    NavigationBar {
                        listOf(KyyTab.HOME, KyyTab.SHARE, KyyTab.PROFILE, KyyTab.CHAT, KyyTab.LOGOUT).forEach { item ->
                            NavigationBarItem(
                                selected = tab == item,
                                onClick = { tab = item },
                                label = { Text(item.label) },
                                icon = {}
                            )
                        }
                    }
                }
            ) { innerPadding ->
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(innerPadding)
                        .padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    HorizontalDivider()
                    when (tab) {
                        KyyTab.HOME -> {
                            Text("Hubungkan iPhone dan Android ke Wi-Fi/Hotspot yang sama.")
                            Text("Folder: KYY-SOSIAL/RECEIVED_FILES")
                        }
                        KyyTab.SHARE -> {
                            Text("Perangkat Sekitar (${peers.size})")
                            LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                items(peers, key = { it.id }) { peer ->
                                    Card(modifier = Modifier.fillMaxWidth()) {
                                        Row(modifier = Modifier.padding(12.dp)) {
                                            Text("${peer.name} (${peer.brand.label})")
                                        }
                                    }
                                }
                            }
                        }
                        KyyTab.PROFILE -> {
                            OutlinedTextField(
                                value = deviceName,
                                onValueChange = { deviceName = it },
                                label = { Text("Nama Perangkat") },
                                modifier = Modifier.fillMaxWidth()
                            )
                            Button(onClick = { statusNote = "Nama perangkat diperbarui: $deviceName" }) {
                                Text("Simpan")
                            }
                            Text(statusNote)
                        }
                        KyyTab.CHAT -> {
                            Text("Modul obrolan & panggilan LAN siap disambungkan ke socket TCP.")
                        }
                        KyyTab.LOGOUT -> {
                            Text("Data lokal tetap aman di KYY-SOSIAL.")
                            Button(onClick = { tab = KyyTab.HOME }) {
                                Text("Kembali ke Home")
                            }
                        }
                    }
                }
            }
        }
    }
}
