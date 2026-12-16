package `in`.astratechno.ai_billing

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothClass
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.UUID
import java.util.concurrent.Executors

/**
 * Prints bills on paired 58 mm Bluetooth printers (PSF588, SC588 and the
 * like) over classic Bluetooth serial (SPP). The Dart side builds the
 * ESC/POS bytes; this only finds paired printers and sends the bytes.
 *
 * Channel "ai_billing/bluetooth_printer":
 *  - paired       -> [{name, address}] for bonded devices, printers first
 *  - print        {address, bytes} -> null once every byte is written
 *  - openSettings -> opens Android's Bluetooth settings to pair a printer
 *
 * Error codes: off, permission, unsupported, connect, write.
 *
 * Channel "ai_billing/device":
 *  - name -> the phone's maker and model, e.g. "Samsung SM-A155F", which the
 *            server saves with the sign-in so it can be signed out later.
 */
// Bluetooth calls only run after hasConnectPermission(), checked by hand.
@SuppressLint("MissingPermission")
class MainActivity : FlutterActivity() {
    private val channelName = "ai_billing/bluetooth_printer"
    private val serialUuid: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    // A call waiting for the Nearby devices permission answer.
    private var waiting: Pair<MethodCall, MethodChannel.Result>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result -> handle(call, result) }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ai_billing/device")
            .setMethodCallHandler { call, result ->
                if (call.method == "name") result.success(phoneName()) else result.notImplemented()
            }
    }

    private fun phoneName(): String {
        val maker = Build.MANUFACTURER.orEmpty().trim()
        val model = Build.MODEL.orEmpty().trim()
        val brand = maker.replaceFirstChar { it.titlecase() }
        return when {
            model.isEmpty() -> brand.ifEmpty { "Android phone" }
            maker.isEmpty() || model.lowercase().startsWith(maker.lowercase()) -> model
            else -> "$brand $model"
        }
    }

    override fun onDestroy() {
        worker.shutdown()
        super.onDestroy()
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "openSettings" -> {
                try {
                    startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))
                } catch (e: Exception) {
                    startActivity(Intent(Settings.ACTION_SETTINGS))
                }
                result.success(null)
            }
            "paired", "print" -> {
                if (hasConnectPermission()) {
                    run(call, result)
                } else {
                    askConnectPermission(call, result)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun run(call: MethodCall, result: MethodChannel.Result) {
        val adapter = adapter()
        if (adapter == null) {
            result.error("unsupported", "This phone has no Bluetooth.", null)
            return
        }
        if (!adapter.isEnabled) {
            result.error("off", "Bluetooth is off.", null)
            return
        }
        when (call.method) {
            "paired" -> paired(adapter, result)
            "print" -> {
                val address = call.argument<String>("address")
                val bytes = call.argument<ByteArray>("bytes")
                if (address == null || bytes == null || !BluetoothAdapter.checkBluetoothAddress(address)) {
                    result.error("connect", "No printer address.", null)
                    return
                }
                print(adapter, address, bytes, result)
            }
        }
    }

    private fun paired(adapter: BluetoothAdapter, result: MethodChannel.Result) {
        try {
            val devices = adapter.bondedDevices.orEmpty()
                .sortedWith(compareBy<BluetoothDevice>({ !isPrinter(it) }, { it.name ?: "" }))
                .map { mapOf("name" to (it.name ?: it.address), "address" to it.address) }
            result.success(devices)
        } catch (e: SecurityException) {
            result.error("permission", e.message, null)
        }
    }

    private fun isPrinter(device: BluetoothDevice): Boolean {
        val major = device.bluetoothClass?.majorDeviceClass
        return major == BluetoothClass.Device.Major.IMAGING ||
            major == BluetoothClass.Device.Major.UNCATEGORIZED
    }

    private fun connect(device: BluetoothDevice): BluetoothSocket {
        val secure = device.createRfcommSocketToServiceRecord(serialUuid)
        try {
            secure.connect()
            return secure
        } catch (e: IOException) {
            closeQuietly(secure)
        }
        // Some cheap printers only answer on an insecure socket.
        val insecure = device.createInsecureRfcommSocketToServiceRecord(serialUuid)
        try {
            insecure.connect()
            return insecure
        } catch (e: IOException) {
            closeQuietly(insecure)
            throw e
        }
    }

    private fun print(
        adapter: BluetoothAdapter,
        address: String,
        bytes: ByteArray,
        result: MethodChannel.Result,
    ) {
        worker.execute {
            var socket: BluetoothSocket? = null
            try {
                // Scanning slows a classic connection down a lot. Android 12+
                // needs the scan permission for this, which we don't ask for.
                try {
                    adapter.cancelDiscovery()
                } catch (_: SecurityException) {
                }
                socket = connect(adapter.getRemoteDevice(address))
                try {
                    val out = socket.outputStream
                    // Small chunks so the printer's buffer keeps up.
                    var i = 0
                    while (i < bytes.size) {
                        val end = minOf(i + 256, bytes.size)
                        out.write(bytes, i, end - i)
                        out.flush()
                        i = end
                        Thread.sleep(20)
                    }
                    // Give the printer a moment before the link drops.
                    Thread.sleep(400)
                } catch (e: IOException) {
                    reply { result.error("write", e.message, null) }
                    return@execute
                }
                reply { result.success(null) }
            } catch (e: SecurityException) {
                reply { result.error("permission", e.message, null) }
            } catch (e: IOException) {
                reply { result.error("connect", e.message, null) }
            } catch (e: IllegalArgumentException) {
                reply { result.error("connect", e.message, null) }
            } catch (e: InterruptedException) {
                reply { result.error("write", e.message, null) }
            } finally {
                socket?.let { closeQuietly(it) }
            }
        }
    }

    private fun closeQuietly(socket: BluetoothSocket) {
        try {
            socket.close()
        } catch (_: IOException) {
        }
    }

    private fun reply(block: () -> Unit) {
        main.post(block)
    }

    private fun adapter(): BluetoothAdapter? {
        val manager = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        return manager?.adapter
    }

    // Android 12+ asks for "Nearby devices"; older phones grant Bluetooth
    // at install time.
    private fun hasConnectPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        return checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) ==
            PackageManager.PERMISSION_GRANTED
    }

    private fun askConnectPermission(call: MethodCall, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            run(call, result)
            return
        }
        if (waiting != null) {
            result.error("permission", "Already asking for Nearby devices.", null)
            return
        }
        waiting = call to result
        requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT), PERMISSION_REQUEST)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != PERMISSION_REQUEST) return
        val pending = waiting ?: return
        waiting = null
        if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
            run(pending.first, pending.second)
        } else {
            pending.second.error("permission", "Nearby devices permission was not given.", null)
        }
    }

    private companion object {
        const val PERMISSION_REQUEST = 4807
    }
}
