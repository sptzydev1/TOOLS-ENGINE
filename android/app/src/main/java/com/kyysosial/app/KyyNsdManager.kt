package com.kyysosial.app

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo

class KyyNsdManager(context: Context) {
    private val nsdManager = context.getSystemService(Context.NSD_SERVICE) as NsdManager
    private val serviceType = "_kyysosial._tcp."
    private var registrationListener: NsdManager.RegistrationListener? = null
    private var discoveryListener: NsdManager.DiscoveryListener? = null

    fun start(deviceName: String, port: Int = 45454, onPeersUpdated: (List<LocalPeer>) -> Unit) {
        stop()
        val found = linkedMapOf<String, LocalPeer>()

        val serviceInfo = NsdServiceInfo().apply {
            this.serviceName = deviceName
            this.serviceType = this@KyyNsdManager.serviceType
            this.port = port
        }

        val regListener = object : NsdManager.RegistrationListener {
            override fun onServiceRegistered(info: NsdServiceInfo) {}
            override fun onRegistrationFailed(info: NsdServiceInfo, errorCode: Int) {}
            override fun onServiceUnregistered(info: NsdServiceInfo) {}
            override fun onUnregistrationFailed(info: NsdServiceInfo, errorCode: Int) {}
        }
        registrationListener = regListener
        nsdManager.registerService(serviceInfo, NsdManager.PROTOCOL_DNS_SD, regListener)

        val discListener = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(regType: String) {}
            override fun onDiscoveryStopped(serviceType: String) {}
            override fun onServiceFound(service: NsdServiceInfo) {
                val name = service.serviceName ?: return
                val brand = if (name.contains("iphone", true) || name.contains("ipad", true)) {
                    DeviceBrand.IOS
                } else {
                    DeviceBrand.ANDROID
                }
                found[name] = LocalPeer(
                    id = "nsd_$name",
                    name = name,
                    brand = brand,
                    ipAddress = "LAN NSD",
                    isOnline = true
                )
                onPeersUpdated(found.values.toList())
            }
            override fun onServiceLost(service: NsdServiceInfo) {
                val name = service.serviceName ?: return
                found.remove(name)
                onPeersUpdated(found.values.toList())
            }
            override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) {}
            override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) {}
        }
        discoveryListener = discListener
        nsdManager.discoverServices(serviceType, NsdManager.PROTOCOL_DNS_SD, discListener)
    }

    fun stop() {
        registrationListener?.let { runCatching { nsdManager.unregisterService(it) } }
        discoveryListener?.let { runCatching { nsdManager.stopServiceDiscovery(it) } }
        registrationListener = null
        discoveryListener = null
    }
}
