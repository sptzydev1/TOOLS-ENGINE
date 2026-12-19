package com.kyysosial.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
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
import com.kyysosial.app.KyyWireMessage
import com.kyysosial.app.LocalPeer

private val BgCanvas = Color(0xFFF4F6F8)
private val CardSurface = Color(0xFFFFFFFF)
private val InkPrimary = Color(0xFF0F172A)
private val InkMuted = Color(0xFF64748B)
private val AccentCyan = Color(0xFF0891B2)

@Composable
fun ToolsEngineScreen(
    deviceName: String,
    statusText: String,
    peers: List<LocalPeer>,
    messages: List<KyyWireMessage>,
    selectedPeerId: String?,
    onSelectPeer: (LocalPeer) -> Unit,
    onSendText: (String) -> Unit,
    onPickFile: () -> Unit
) {
    var selectedTab by remember { mutableIntStateOf(0) }
    var draft by remember { mutableStateOf("") }
    val selectedPeer = peers.firstOrNull { it.id == selectedPeerId }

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
                        Text("KYY SOSIAL", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold, color = InkPrimary)
                        Text(deviceName, style = MaterialTheme.typography.labelMedium, color = InkMuted)
                    }
                    Text(
                        text = if (peers.isEmpty()) "MENUNGGU" else "TERHUBUNG",
                        color = if (peers.isEmpty()) InkMuted else AccentCyan,
                        style = MaterialTheme.typography.labelSmall,
                        fontWeight = FontWeight.SemiBold
                    )
                }
                Text(statusText, color = InkMuted, style = MaterialTheme.typography.bodySmall)
            }
        },
        bottomBar = {
            NavigationBar(containerColor = CardSurface) {
                listOf("Obrolan", "Bagikan").forEachIndexed { index, title ->
                    NavigationBarItem(
                        selected = selectedTab == index,
                        onClick = { selectedTab = index },
                        label = { Text(title) },
                        icon = { Text(if (index == 0) "●" else "↥", color = AccentCyan) }
                    )
                }
            }
        }
    ) { innerPadding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .padding(12.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Text("Perangkat sekitar", fontWeight = FontWeight.SemiBold, color = InkPrimary)
            if (peers.isEmpty()) {
                Surface(color = CardSurface, shape = RoundedCornerShape(12.dp)) {
                    Text(
                        "Hubungkan kedua perangkat ke Wi-Fi/hotspot yang sama. Discovery berjalan otomatis.",
                        color = InkMuted,
                        modifier = Modifier.fillMaxWidth().padding(12.dp)
                    )
                }
            } else {
                LazyColumn(
                    modifier = Modifier.heightIn(max = 112.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    items(peers, key = { it.id }) { peer ->
                        Surface(
                            color = if (peer.id == selectedPeerId) AccentCyan.copy(alpha = 0.12f) else CardSurface,
                            shape = RoundedCornerShape(12.dp),
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { onSelectPeer(peer) }
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 12.dp, vertical = 9.dp),
                                horizontalArrangement = Arrangement.SpaceBetween
                            ) {
                                Text("${peer.brand.label} · ${peer.name}", color = InkPrimary, fontWeight = FontWeight.Medium)
                                Text(peer.ipAddress, color = InkMuted, style = MaterialTheme.typography.bodySmall)
                            }
                        }
                    }
                }
            }

            if (selectedTab == 0) {
                Text(
                    selectedPeer?.let { "Obrolan dengan ${it.name}" } ?: "Pilih perangkat untuk mulai mengobrol",
                    fontWeight = FontWeight.SemiBold,
                    color = InkPrimary
                )
                LazyColumn(
                    modifier = Modifier.weight(1f).fillMaxWidth(),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    items(messages, key = { it.id }) { message ->
                        val isMine = message.sender == deviceName
                        Surface(
                            color = if (isMine) AccentCyan.copy(alpha = 0.12f) else CardSurface,
                            shape = RoundedCornerShape(12.dp),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Column(modifier = Modifier.padding(12.dp)) {
                                Text(message.sender, style = MaterialTheme.typography.labelSmall, color = InkMuted)
                                Text(
                                    message.fileName?.let { "File: $it" } ?: message.text,
                                    color = InkPrimary
                                )
                                message.replyPreview?.let {
                                    Text("Balasan: $it", style = MaterialTheme.typography.bodySmall, color = InkMuted)
                                }
                            }
                        }
                    }
                }
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    OutlinedTextField(
                        value = draft,
                        onValueChange = { draft = it },
                        modifier = Modifier.weight(1f),
                        placeholder = { Text("Tulis pesan") },
                        singleLine = true,
                        enabled = selectedPeer != null
                    )
                    Button(
                        onClick = {
                            onSendText(draft.trim())
                            draft = ""
                        },
                        enabled = selectedPeer != null && draft.isNotBlank()
                    ) {
                        Text("Kirim")
                    }
                }
            } else {
                Surface(
                    color = CardSurface,
                    shape = RoundedCornerShape(14.dp),
                    modifier = Modifier.fillMaxWidth().weight(1f)
                ) {
                    Column(
                        modifier = Modifier.padding(16.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Text("Kirim file atau media", fontWeight = FontWeight.SemiBold, color = InkPrimary)
                        Text(
                            "File diterima disimpan di KYY-SOSIAL/RECEIVED_FILES. Ukuran maksimum 100 MB.",
                            color = InkMuted,
                            style = MaterialTheme.typography.bodySmall
                        )
                        Button(
                            onClick = onPickFile,
                            enabled = selectedPeer != null,
                            colors = ButtonDefaults.buttonColors(containerColor = AccentCyan)
                        ) {
                            Text("Pilih file")
                        }
                    }
                }
            }
        }
    }
}
