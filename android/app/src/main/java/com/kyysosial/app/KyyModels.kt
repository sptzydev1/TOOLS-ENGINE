package com.kyysosial.app

enum class KyyTab(val label: String) {
    HOME("Home"),
    SHARE("Share"),
    PROFILE("Profile"),
    CHAT("Obrolan"),
    LOGOUT("Logout")
}

enum class DeviceBrand(val label: String) {
    IOS("iOS"),
    ANDROID("Android")
}

data class LocalPeer(
    val id: String,
    val name: String,
    val brand: DeviceBrand,
    val ipAddress: String,
    val port: Int,
    val isOnline: Boolean
)

data class KyyWireMessage(
    val id: String,
    val sender: String,
    val type: String,
    val text: String,
    val fileName: String? = null,
    val fileSize: Long = 0,
    val replyPreview: String? = null,
    val timestampMillis: Long = System.currentTimeMillis()
)
