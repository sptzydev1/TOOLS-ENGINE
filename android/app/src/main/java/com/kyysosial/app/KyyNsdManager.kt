package com.kyysosial.app

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.net.wifi.WifiManager
import org.json.JSONObject
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.File
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.UUID
import java.util.concurrent.Executors

class KyyNsdManager(context: Context) {
    companion object {
        private const val SERVICE_TYPE = "_kyysosial._tcp."
        private const val PORT = 45454
        private const val MAX_HEADER_BYTES = 1_048_576
        private const val MAX_FILE_BYTES = 104_857_600L
    }

    private val appContext = context.applicationContext
    private val nsdManager = appContext.getSystemService(Context.NSD_SERVICE) as NsdManager
    private val executor = Executors.newFixedThreadPool(4)
    private val peers = linkedMapOf<String, LocalPeer>()
    private var registrationListener: NsdManager.RegistrationListener? = null
    private var discoveryListener: NsdManager.DiscoveryListener? = null
    private var serverSocket: ServerSocket? = null
    @Volatile private var registeredServiceName = ""
    private var multicastLock: WifiManager.MulticastLock? = null
    private var onPeersUpdated: ((List<LocalPeer>) -> Unit)? = null
    var onMessageReceived: ((KyyWireMessage, File?) -> Unit)? = null
    var onError: ((String) -> Unit)? = null

    @Synchronized
    fun start(deviceName: String, onPeersUpdated: (List<LocalPeer>) -> Unit) {
        stop()
        this.onPeersUpdated = onPeersUpdated

        try {
            val wifiManager = appContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            multicastLock = wifiManager.createMulticastLock("kyy-sosial-nsd").apply {
                setReferenceCounted(false)
                acquire()
            }
            serverSocket = ServerSocket(PORT, 20, InetAddress.getByName("0.0.0.0"))
            executor.execute { acceptConnections() }
        } catch (error: Exception) {
            onError?.invoke("Tidak dapat membuka koneksi lokal: ${error.message}")
            stop()
            return
        }

        val serviceInfo = NsdServiceInfo().apply {
            serviceName = "Android-$deviceName"
            serviceType = SERVICE_TYPE
            port = PORT
        }
        val registration = object : NsdManager.RegistrationListener {
            override fun onServiceRegistered(info: NsdServiceInfo) {
                registeredServiceName = info.serviceName
            }
            override fun onRegistrationFailed(info: NsdServiceInfo, errorCode: Int) {
                onError?.invoke("Registrasi NSD gagal: $errorCode")
            }
            override fun onServiceUnregistered(info: NsdServiceInfo) {}
            override fun onUnregistrationFailed(info: NsdServiceInfo, errorCode: Int) {}
        }
        registrationListener = registration
        nsdManager.registerService(serviceInfo, NsdManager.PROTOCOL_DNS_SD, registration)

        val discovery = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(regType: String) {}
            override fun onServiceFound(service: NsdServiceInfo) {
                if (service.serviceName == serviceInfo.serviceName) return
                nsdManager.resolveService(service, object : NsdManager.ResolveListener {
                    override fun onResolveFailed(info: NsdServiceInfo, errorCode: Int) {
                        onError?.invoke("Resolusi perangkat gagal: $errorCode")
                    }

                    override fun onServiceResolved(info: NsdServiceInfo) {
                        val name = info.serviceName
                            .removePrefix("Android-")
                            .removePrefix("iOS-")
                        val address = info.host?.hostAddress ?: return
                        if (info.serviceName == registeredServiceName) return
                        val peer = LocalPeer(
                            id = "${info.serviceName}-$address",
                            name = name,
                            brand = if (info.serviceName.startsWith("iOS-")) DeviceBrand.IOS else DeviceBrand.ANDROID,
                            ipAddress = address,
                            port = info.port,
                            isOnline = true
                        )
                        synchronized(peers) {
                            peers[peer.id] = peer
                            publishPeers()
                        }
                    }
                })
            }

            override fun onServiceLost(service: NsdServiceInfo) {
                synchronized(peers) {
                    peers.entries.removeAll { it.key.startsWith("${service.serviceName}-") }
                    publishPeers()
                }
            }

            override fun onDiscoveryStopped(serviceType: String) {}
            override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) {
                onError?.invoke("Discovery NSD gagal: $errorCode")
                stop()
            }
            override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) {
                onError?.invoke("Menghentikan NSD gagal: $errorCode")
            }
        }
        discoveryListener = discovery
        nsdManager.discoverServices(SERVICE_TYPE, NsdManager.PROTOCOL_DNS_SD, discovery)
    }

    fun sendMessage(peer: LocalPeer, message: KyyWireMessage, file: File? = null, onResult: (Result<Unit>) -> Unit) {
        executor.execute {
            try {
                val fileSize = file?.length() ?: 0L
                require(fileSize <= MAX_FILE_BYTES) { "Ukuran file maksimum adalah 100 MB." }
                val wireMessage = message.copy(
                    fileName = file?.name,
                    fileSize = fileSize
                )
                val header = JSONObject().apply {
                    put("version", 1)
                    put("id", wireMessage.id)
                    put("sender", wireMessage.sender)
                    put("type", wireMessage.type)
                    put("text", wireMessage.text)
                    put("fileName", wireMessage.fileName)
                    put("fileSize", wireMessage.fileSize)
                    put("replyPreview", wireMessage.replyPreview)
                    put("timestampMillis", wireMessage.timestampMillis)
                }.toString().toByteArray(Charsets.UTF_8)

                Socket().use { socket ->
                    socket.connect(InetSocketAddress(peer.ipAddress, peer.port), 10_000)
                    socket.soTimeout = 180_000
                    val output = DataOutputStream(socket.getOutputStream())
                    output.writeInt(header.size)
                    output.write(header)
                    if (file != null) file.inputStream().use { it.copyTo(output) }
                    output.flush()
                    require(DataInputStream(socket.getInputStream()).readUnsignedByte() == 1) {
                        "Perangkat penerima tidak mengonfirmasi file."
                    }
                }
                onResult(Result.success(Unit))
            } catch (error: Exception) {
                onResult(Result.failure(error))
            }
        }
    }

    @Synchronized
    fun stop() {
        registrationListener?.let { runCatching { nsdManager.unregisterService(it) } }
        discoveryListener?.let { runCatching { nsdManager.stopServiceDiscovery(it) } }
        registrationListener = null
        discoveryListener = null
        registeredServiceName = ""
        runCatching { serverSocket?.close() }
        serverSocket = null
        multicastLock?.let { if (it.isHeld) it.release() }
        multicastLock = null
        synchronized(peers) {
            peers.clear()
            publishPeers()
        }
    }

    private fun acceptConnections() {
        while (true) {
            val socket = try {
                serverSocket?.accept() ?: return
            } catch (_: Exception) {
                return
            }
            executor.execute { receiveMessage(socket) }
        }
    }

    private fun receiveMessage(socket: Socket) {
        socket.use { connection ->
            try {
                connection.soTimeout = 180_000
                val input = DataInputStream(connection.getInputStream())
                val headerSize = input.readInt()
                require(headerSize in 1..MAX_HEADER_BYTES) { "Header pesan tidak valid." }
                val headerBytes = ByteArray(headerSize)
                input.readFully(headerBytes)
                val json = JSONObject(String(headerBytes, Charsets.UTF_8))
                require(json.optInt("version") == 1) { "Versi protokol tidak didukung." }

                val size = json.optLong("fileSize", 0)
                require(size in 0..MAX_FILE_BYTES) { "Ukuran file tidak valid." }
                val type = json.getString("type")
                val rawFileName = json.optString("fileName")
                    .takeIf { it.isNotBlank() && it != "null" }
                require(type == "text" || type == "file") { "Jenis pesan tidak didukung." }
                require((type == "file") == (rawFileName != null)) { "Metadata file tidak valid." }
                require(type != "text" || size == 0L) { "Pesan teks tidak boleh menyertakan data file." }
                val message = KyyWireMessage(
                    id = json.getString("id"),
                    sender = json.getString("sender"),
                    type = type,
                    text = json.optString("text"),
                    fileName = rawFileName,
                    fileSize = size,
                    replyPreview = json.optString("replyPreview").takeIf { it.isNotBlank() && it != "null" },
                    timestampMillis = json.optLong("timestampMillis", System.currentTimeMillis())
                )

                val receivedFile = if (type == "file") {
                    val fileName = File(message.fileName ?: "received-${UUID.randomUUID()}").name
                    val destination = File(
                        KyyStorage.subfolder(appContext, "RECEIVED_FILES"),
                        "${UUID.randomUUID().toString().take(8)}-$fileName"
                    )
                    val temporary = File(destination.parentFile, "${destination.name}.part")
                    try {
                        temporary.outputStream().use { output ->
                            val buffer = ByteArray(64 * 1024)
                            var remaining = size
                            while (remaining > 0) {
                                val count = input.read(buffer, 0, minOf(buffer.size.toLong(), remaining).toInt())
                                if (count < 0) throw IllegalStateException("File terputus sebelum selesai.")
                                output.write(buffer, 0, count)
                                remaining -= count
                            }
                        }
                        if (!temporary.renameTo(destination)) {
                            throw IllegalStateException("File tidak dapat disimpan.")
                        }
                    } catch (error: Exception) {
                        temporary.delete()
                        throw error
                    }
                    destination
                } else {
                    null
                }
                onMessageReceived?.invoke(message, receivedFile)
                DataOutputStream(connection.getOutputStream()).apply {
                    writeByte(1)
                    flush()
                }
            } catch (error: Exception) {
                onError?.invoke("Pesan lokal gagal diterima: ${error.message}")
            }
        }
    }

    private fun publishPeers() {
        onPeersUpdated?.invoke(synchronized(peers) { peers.values.toList() })
    }
}
