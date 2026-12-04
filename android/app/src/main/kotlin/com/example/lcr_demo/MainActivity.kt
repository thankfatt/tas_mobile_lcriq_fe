package com.example.lcr_demo

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.UUID
import java.util.concurrent.Executors

/**
 * Cầu nối Bluetooth Classic (RFCOMM / SPP) cho Flutter.
 * LCR.iQ dùng SPP nên không dùng được các gói BLE như flutter_blue_plus.
 *
 * Android 12+ (API 31) yêu cầu BLUETOOTH_SCAN / BLUETOOTH_CONNECT cấp lúc chạy,
 * nên mọi lệnh gọi vào BluetoothAdapter đều được bảo vệ bằng canScan()/canConnect().
 */
@SuppressLint("MissingPermission")
class MainActivity : FlutterActivity() {
    private val sppUuid: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
    private val main = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor()

    private var adapter: BluetoothAdapter? = null
    private var channel: MethodChannel? = null
    private var socket: BluetoothSocket? = null
    private var dataSink: EventChannel.EventSink? = null
    private var discoverySink: EventChannel.EventSink? = null
    private var receiver: BroadcastReceiver? = null

    // ───────────── kiểm tra quyền ─────────────

    private fun granted(perm: String): Boolean =
        ContextCompat.checkSelfPermission(this, perm) == PackageManager.PERMISSION_GRANTED

    /** Android 12+ cần BLUETOOTH_SCAN lúc chạy; bản cũ dùng quyền khai báo trong manifest. */
    private fun canScan(): Boolean =
        Build.VERSION.SDK_INT < 31 || granted(Manifest.permission.BLUETOOTH_SCAN)

    /** Android 12+ cần BLUETOOTH_CONNECT lúc chạy (đọc tên thiết bị, kết nối socket). */
    private fun canConnect(): Boolean =
        Build.VERSION.SDK_INT < 31 || granted(Manifest.permission.BLUETOOTH_CONNECT)

    private fun safeCancelDiscovery() {
        if (!canScan()) return
        try {
            adapter?.cancelDiscovery()
        } catch (_: SecurityException) {
        }
    }

    private fun safeName(d: BluetoothDevice): String =
        try {
            if (canConnect()) (d.name ?: "") else ""
        } catch (_: SecurityException) {
            ""
        }

    // ───────────── Flutter engine ─────────────

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        adapter = (getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter

        channel = MethodChannel(messenger, "lcr/bt").also { ch ->
            ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "isEnabled" -> result.success(adapter?.isEnabled == true)

                    "requestEnable" -> {
                        if (!canConnect()) {
                            result.error("PERMISSION", "Missing BLUETOOTH_CONNECT permission", null)
                        } else {
                            startActivity(Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE))
                            result.success(null)
                        }
                    }

                    "bondedDevices" -> {
                        if (!canConnect()) {
                            result.error("PERMISSION", "Missing BLUETOOTH_CONNECT permission", null)
                        } else {
                            try {
                                val list = adapter?.bondedDevices?.map {
                                    mapOf("name" to safeName(it), "address" to it.address)
                                } ?: emptyList()
                                result.success(list)
                            } catch (e: SecurityException) {
                                result.error("PERMISSION", e.message, null)
                            }
                        }
                    }

                    "startDiscovery" -> {
                        if (!canScan()) {
                            result.error("PERMISSION", "Missing BLUETOOTH_SCAN permission", null)
                        } else {
                            try {
                                registerDiscovery()
                                adapter?.startDiscovery()
                                result.success(null)
                            } catch (e: SecurityException) {
                                result.error("PERMISSION", e.message, null)
                            }
                        }
                    }

                    "stopDiscovery" -> {
                        safeCancelDiscovery()
                        unregisterDiscovery()
                        result.success(null)
                    }

                    "connect" -> {
                        val address = call.argument<String>("address")
                        if (address == null) {
                            result.error("ARG", "address is missing", null)
                        } else if (!canConnect()) {
                            result.error("PERMISSION", "Missing BLUETOOTH_CONNECT permission", null)
                        } else {
                            connect(address, result)
                        }
                    }

                    "write" -> {
                        val data = call.argument<ByteArray>("data")
                        val s = socket
                        if (data == null || s == null) {
                            result.error("STATE", "Bluetooth socket is not connected", null)
                        } else {
                            io.execute {
                                try {
                                    s.outputStream.write(data)
                                    s.outputStream.flush()
                                    main.post { result.success(null) }
                                } catch (e: IOException) {
                                    main.post { result.error("WRITE", e.message, null) }
                                }
                            }
                        }
                    }

                    "disconnect" -> {
                        closeSocket()
                        result.success(null)
                    }

                    else -> result.notImplemented()
                }
            }
        }

        EventChannel(messenger, "lcr/bt/data").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { dataSink = events }
            override fun onCancel(arguments: Any?) { dataSink = null }
        })

        EventChannel(messenger, "lcr/bt/discovery").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { discoverySink = events }
            override fun onCancel(arguments: Any?) { discoverySink = null }
        })
    }

    // ───────────── kết nối SPP ─────────────

    private fun connect(address: String, result: MethodChannel.Result) {
        io.execute {
            try {
                closeSocket()
                safeCancelDiscovery()
                val device = adapter!!.getRemoteDevice(address)
                val s = device.createRfcommSocketToServiceRecord(sppUuid)
                s.connect()
                socket = s
                startReader(s)
                main.post { result.success(null) }
            } catch (e: Exception) {
                closeSocket()
                main.post { result.error("CONNECT", e.message ?: e.toString(), null) }
            }
        }
    }

    private fun startReader(s: BluetoothSocket) {
        Thread {
            val buf = ByteArray(1024)
            try {
                val input = s.inputStream
                while (true) {
                    val n = input.read(buf)
                    if (n < 0) break
                    val chunk = buf.copyOf(n)
                    main.post { dataSink?.success(chunk) }
                }
            } catch (_: IOException) {
            }
            main.post {
                if (socket === s) {
                    closeSocket()
                    channel?.invokeMethod("onClosed", null)
                }
            }
        }.start()
    }

    @Synchronized
    private fun closeSocket() {
        try {
            socket?.close()
        } catch (_: IOException) {
        }
        socket = null
    }

    // ───────────── discovery ─────────────

    private fun registerDiscovery() {
        if (receiver != null) return
        receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                if (intent.action != BluetoothDevice.ACTION_FOUND) return
                val device: BluetoothDevice? = if (Build.VERSION.SDK_INT >= 33) {
                    intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
                }
                device?.let {
                    discoverySink?.success(mapOf("name" to safeName(it), "address" to it.address))
                }
            }
        }
        registerReceiver(receiver, IntentFilter(BluetoothDevice.ACTION_FOUND))
    }

    private fun unregisterDiscovery() {
        receiver?.let {
            try {
                unregisterReceiver(it)
            } catch (_: IllegalArgumentException) {
            }
        }
        receiver = null
    }

    override fun onDestroy() {
        safeCancelDiscovery()
        unregisterDiscovery()
        closeSocket()
        super.onDestroy()
    }
}