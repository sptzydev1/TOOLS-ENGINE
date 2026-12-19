package com.kyysosial.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp

data class DiscoveredPeer(
    val name: String,
    val host: String,
    val port: Int
)

private val BgCanvas = Color(0xFFF4F6F8)
private val CardSurface = Color(0xFFFFFFFF)
private val InkPrimary = Color(0xFF0F172A)
private val InkMuted = Color(0xFF64748B)
private val AccentCyan = Color(0xFF0891B2)
private val BorderSubtle = Color(0xFFE2E8F0)

@Composable
fun ToolsEngineScreen(
    isScanning: Boolean,
    peers: List<DiscoveredPeer>,
    statusText: String,
    logs: List<String>,
    onToggleScan: () -> Unit,
    onClearLogs: () -> Unit
) {
    var selectedTab by remember { mutableIntStateOf(0) }
    val tabs = listOf("Workspace", "NSD / LAN", "Console")

    Scaffold(
        containerColor = BgCanvas,
        topBar = {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(CardSurface)
                    .padding(horizontal = 16.dp, vertical = 14.dp)
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween,
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Column {
                        Text(
                            text = "TOOLS-ENGINE",
                            style = MaterialTheme.typography.titleLarge,
                            fontWeight = FontWeight.Bold,
                            color = InkPrimary
                        )
                        Text(
                            text = "IKYY • Android Parity",
                            style = MaterialTheme.typography.labelMedium,
                            color = InkMuted
                        )
                    }
                    Surface(
                        color = if (isScanning) AccentCyan.copy(alpha = 0.14f) else Color(0xFFE2E8F0),
                        shape = RoundedCornerShape(999.dp)
                    ) {
                        Text(
                            text = if (isScanning) "SCANNING" else "IDLE",
                            color = if (isScanning) AccentCyan else InkPrimary,
                            style = MaterialTheme.typography.labelSmall,
                            fontWeight = FontWeight.SemiBold,
                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp)
                        )
                    }
                }
            }
        },
        bottomBar = {
            NavigationBar(containerColor = CardSurface) {
                tabs.forEachIndexed { index, title ->
                    NavigationBarItem(
                        selected = selectedTab == index,
                        onClick = { selectedTab = index },
                        label = { Text(title) },
                        icon = {
                            Box(
                                modifier = Modifier
                                    .size(8.dp)
                                    .background(
                                        if (selectedTab == index) AccentCyan else Color.Transparent,
                                        RoundedCornerShape(50)
                                    )
                            )
                        }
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
            when (selectedTab) {
                0 -> WorkspaceTab(
                    statusText = statusText,
                    peerCount = peers.size,
                    isScanning = isScanning,
                    onToggleScan = onToggleScan
                )
                1 -> NsdTab(
                    isScanning = isScanning,
                    peers = peers,
                    onToggleScan = onToggleScan
                )
                2 -> ConsoleTab(
                    logs = logs,
                    onClearLogs = onClearLogs
                )
            }
        }
    }
}

@Composable
private fun WorkspaceTab(
    statusText: String,
    peerCount: Int,
    isScanning: Boolean,
    onToggleScan: () -> Unit
) {
    Surface(
        color = CardSurface,
        shape = RoundedCornerShape(16.dp),
        modifier = Modifier
            .fillMaxWidth()
            .border(1.dp, BorderSubtle, RoundedCornerShape(16.dp))
    ) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Text("Status Engine", fontWeight = FontWeight.SemiBold, color = InkPrimary)
            Text(statusText, color = InkMuted, style = MaterialTheme.typography.bodyMedium)
            Text("Peer LAN terdeteksi: $peerCount", color = InkPrimary, style = MaterialTheme.typography.bodyMedium)
            Button(
                onClick = onToggleScan,
                colors = ButtonDefaults.buttonColors(containerColor = AccentCyan),
                modifier = Modifier.fillMaxWidth()
            ) {
                Text(if (isScanning) "Stop NSD Discovery" else "Start NSD Discovery")
            }
        }
    }
}

@Composable
private fun NsdTab(
    isScanning: Boolean,
    peers: List<DiscoveredPeer>,
    onToggleScan: () -> Unit
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text("Perangkat Lokal", fontWeight = FontWeight.SemiBold, color = InkPrimary)
        OutlinedButton(onClick = onToggleScan) {
            Text(if (isScanning) "Stop" else "Scan")
        }
    }

    if (peers.isEmpty()) {
        Surface(
            color = CardSurface,
            shape = RoundedCornerShape(14.dp),
            modifier = Modifier.fillMaxWidth()
        ) {
            Text(
                text = "Belum ada layanan NSD yang ter-resolve di jaringan lokal.",
                color = InkMuted,
                modifier = Modifier.padding(16.dp)
            )
        }
    } else {
        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(peers) { peer ->
                Surface(
                    color = CardSurface,
                    shape = RoundedCornerShape(14.dp),
                    modifier = Modifier
                        .fillMaxWidth()
                        .border(1.dp, BorderSubtle, RoundedCornerShape(14.dp))
                ) {
                    Column(modifier = Modifier.padding(14.dp)) {
                        Text(peer.name, fontWeight = FontWeight.SemiBold, color = InkPrimary)
                        Text("${peer.host}:${peer.port}", color = InkMuted, style = MaterialTheme.typography.bodySmall)
                    }
                }
            }
        }
    }
}

@Composable
private fun ConsoleTab(
    logs: List<String>,
    onClearLogs: () -> Unit
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text("Log Runtime", fontWeight = FontWeight.SemiBold, color = InkPrimary)
        TextButton(onClick = onClearLogs) {
            Text("Bersihkan", color = AccentCyan)
        }
    }

    Surface(
        color = InkPrimary,
        shape = RoundedCornerShape(14.dp),
        modifier = Modifier.fillMaxSize()
    ) {
        LazyColumn(
            modifier = Modifier.padding(12.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            items(logs) { line ->
                Text(
                    text = line,
                    color = Color(0xFFE2E8F0),
                    style = MaterialTheme.typography.bodySmall
                )
            }
        }
    }
}
