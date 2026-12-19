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
    val isOnline: Boolean
)
