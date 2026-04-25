package com.example.assetcouting

import androidx.annotation.NonNull
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.EventChannel
import android.os.Bundle
import android.view.KeyEvent
import android.util.Log

import android.media.ToneGenerator
import android.media.AudioManager

import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings

import com.rfid.transpacket.ReaderHelp
import com.rfid.transpacket.RFIDLogCallBack
import com.rfid.transpacket.TagCallback
import com.rfid.transpacket.ReadTag

class MainActivity: FlutterActivity() {
    private val CHANNEL = "com.example.assetcouting/uhf"
    private val EVENT_CHANNEL = "com.example.assetcouting/uhf_event"
    private val KEY_CAPTURE_CHANNEL = "com.example.assetcouting/key_capture"

    private var readerHelp: ReaderHelp? = null
    private var eventSink: EventChannel.EventSink? = null
    private var methodChannel: MethodChannel? = null
    private var keyCaptureChannel: MethodChannel? = null

    private var isScanning = false
    private var scanThread: Thread? = null

    // โหมดจับปุ่ม (สำหรับหน้าตั้งค่า hardware key ใน Profile)
    private var keySetupMode = false

    // ✅ 2. ประกาศตัวสร้างเสียง (ดัง 100%)
    private val toneGen = ToneGenerator(AudioManager.STREAM_MUSIC, 100)

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                eventSink = events
            }
            override fun onCancel(arguments: Any?) {
                eventSink = null
            }
        })

        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        keyCaptureChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, KEY_CAPTURE_CHANNEL)

        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "initUHF" -> {
                    try {
                        readerHelp = ReaderHelp()
                        
                        // เปิดไฟโมดูล
                        try { readerHelp?.PowerControll(this, true); Thread.sleep(500) } catch(e:Exception){}
                        try { readerHelp?.SetGPIO(1.toByte()); Thread.sleep(100) } catch(e:Exception){}

                        var connected = false
                        try {
                            readerHelp?.Connect("/dev/ttyHSL0", 115200, 1)
                            connected = true
                        } catch (e: Exception) {
                            try { readerHelp?.Connect("/dev/ttyS0", 115200, 1); connected = true } catch(e2:Exception){}
                        }

                        if (connected) {
                            try { 
                                readerHelp?.SetRfPower(30.toByte()) 
                                Log.d("UHF", "Set RF Power to 30 dBm")
                            } catch(e:Exception){}
                            
                            try { readerHelp?.SetRegion(0x02.toByte(), 0.toByte(), 0.toByte()) } catch(e:Exception){}

                            readerHelp?.SetMessageBack(object : RFIDLogCallBack {
                                override fun RecvMessageCallback(data: ByteArray?) {
                                    if (data != null && data.isNotEmpty()) {
                                        val rawHex = bytesToHex(data)
                                        // กรองเฉพาะข้อมูลที่ยาวพอ (ตัด Noise สั้นๆ)
                                        if (rawHex.length > 12) {
                                             runOnUiThread { eventSink?.success(rawHex) }
                                        }
                                    }
                                }
                                override fun SendMessageCallback(data: ByteArray?) {}
                            })
                            result.success(true)
                        } else {
                            result.error("INIT_FAIL", "Cannot Connect", null)
                        }
                    } catch (e: Exception) {
                        result.error("INIT_ERROR", e.message, null)
                    }
                }
                "startScan" -> {
                    if (readerHelp != null && !isScanning) {
                        isScanning = true
                        scanThread = Thread {
                            while (isScanning) {
                                try {
                                    // คำสั่งอ่าน Inventory G2
                                    readerHelp?.Inventory_G2(0.toByte(), 0.toByte(), 0.toByte(), 0.toByte(), 0.toByte(), 0.toByte())
                                    Thread.sleep(50)
                                } catch (e: Exception) {}
                            }
                        }
                        scanThread?.start()
                        result.success(true)
                    } else {
                        result.success(true)
                    }
                }
                "stopScan" -> {
                    isScanning = false
                    try { scanThread?.join(200) } catch (e: Exception) {}
                    try { readerHelp?.StopRead() } catch(e:Exception){}
                    result.success(true)
                }
                "close" -> {
                    isScanning = false
                    try { readerHelp?.DisConnect() } catch(e:Exception){}
                    try { readerHelp?.PowerControll(this, false) } catch(e:Exception){}
                    result.success(true)
                }
                // ✅ 3. เพิ่มฟังก์ชัน beep (เรียกจาก Flutter)
                "beep" -> {
                    try {
                        toneGen.startTone(ToneGenerator.TONE_PROP_BEEP, 150) // เสียง Beep นาน 150ms
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("BEEP_ERROR", e.message, null)
                    }
                }
                // ✅ 4. เพิ่มฟังก์ชัน setPower (เผื่อ Flutter เรียกใช้)
                "setPower" -> {
                    val power = call.argument<Int>("power")
                    if (power != null) {
                        try {
                            readerHelp?.SetRfPower(power.toByte())
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("POWER_ERROR", e.message, null)
                        }
                    } else {
                        result.success(false)
                    }
                }
                // ──────────────────────────────────────────────────────────────
                // AUTO-DISABLE — ปิดแอปที่ขัดแย้งอัตโนมัติตอนเปิดแอป
                // ลอง pm disable-user ก่อน ถ้าไม่ได้ fallback เป็น am force-stop
                // ──────────────────────────────────────────────────────────────
                "autoDisableConflictingApps" -> {
                    val knownPackages = listOf(
                        // Chainway
                        "com.chainway.rfid", "com.chainway.rfidreader",
                        "com.chainway.service", "com.chainway.scanservice",
                        "com.chainway.barcodescan", "com.chainway.keyboardservice",
                        "com.chainway.scanwedge", "com.chainway.uhf", "com.chainway.demo",
                        // Urovo
                        "com.urovo.scanservice", "com.urovo.scanwedge", "com.urovo.decode",
                        "com.urovo.scannerservice", "com.urovo.uhf", "com.urovo.i6310.scanner",
                        // Zebra / Symbol
                        "com.symbol.datawedge", "com.zebra.scannercontrol",
                        "com.symbol.mxmf", "com.zebra.mdna.lifecycle", "com.zebra.rfid",
                        // Honeywell
                        "com.honeywell.aidc.scannersdk", "com.honeywell.scannerservice",
                        "com.honeywell.decode", "com.honeywell.scan",
                        // Newland
                        "com.newland.scan", "com.newland.scanengine",
                        "com.newland.barcode", "com.nlscan.scan",
                        // SEUIC
                        "com.seuic.scan", "com.seuic.rfid", "com.seuic.scanservice",
                        // Unitech
                        "com.unitech.scan", "com.unitech.scanservice", "com.unitech.rfid",
                        // Bluebird
                        "kr.co.bluebird.scanner", "kr.co.bluebird.android.scanner",
                        "com.bluebird.android.scanner",
                        // CipherLab
                        "com.cipherlab.barcorescanner", "com.cipherlab.scan",
                        // Datalogic
                        "com.datalogic.scan", "com.datalogic.service",
                        // Point Mobile / iData / Supoin / Generic
                        "com.pointmobile.scan", "com.idata.scan", "com.supoin.scan",
                        "com.uhf.rfid", "com.ipc.uhf", "device.scanner.scan",
                        "com.android.scanner"
                    )

                    // ── รันบน background thread เพื่อไม่บล็อก UI ──
                    Thread {
                        val disabled = mutableListOf<String>()
                        val stopped  = mutableListOf<String>()
                        val skipped  = mutableListOf<String>()

                        for (pkg in knownPackages) {
                            try {
                                packageManager.getApplicationInfo(pkg, 0)
                                val setting = packageManager.getApplicationEnabledSetting(pkg)
                                val isActive = setting != PackageManager.COMPONENT_ENABLED_STATE_DISABLED &&
                                               setting != PackageManager.COMPONENT_ENABLED_STATE_DISABLED_USER

                                if (!isActive) continue // ปิดอยู่แล้ว ข้ามไป

                                // วิธีที่ 1: pm disable-user (ปิดถาวรสำหรับ user นี้)
                                if (runShell("pm disable-user --user 0 $pkg")) {
                                    disabled.add(pkg)
                                    Log.d("AutoDisable", "disabled: $pkg")
                                }
                                // วิธีที่ 2: am force-stop (หยุดชั่วคราว session นี้)
                                else if (runShell("am force-stop $pkg")) {
                                    stopped.add(pkg)
                                    Log.d("AutoDisable", "force-stopped: $pkg")
                                } else {
                                    skipped.add(pkg)
                                    Log.d("AutoDisable", "skipped (no permission): $pkg")
                                }
                            } catch (_: PackageManager.NameNotFoundException) {
                                // ไม่ได้ติดตั้งในเครื่อง
                            }
                        }

                        // ส่งผลกลับบน main thread
                        runOnUiThread {
                            result.success(mapOf(
                                "disabled" to disabled,
                                "stopped"  to stopped,
                                "skipped"  to skipped
                            ))
                        }
                    }.start()
                }

                // ── โหมดจับปุ่ม hardware สำหรับหน้าตั้งค่า Profile ──
                "startKeyCapture" -> {
                    keySetupMode = true
                    result.success(true)
                }
                "stopKeyCapture" -> {
                    keySetupMode = false
                    result.success(true)
                }

                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    // 🔫 ดักจับปุ่มกด (Trigger)
    // ── helper ตรวจปุ่ม trigger ที่รู้จัก ──
    private fun isTriggerKey(keyCode: Int) =
        keyCode == 131 || keyCode == 132 || keyCode == 133 || keyCode == 134 ||
        keyCode == 135 || keyCode == 293 || keyCode == 290 || keyCode == 520 ||
        keyCode == 521 || keyCode == 522 || keyCode == 523

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        if (event?.repeatCount != 0) return super.onKeyDown(keyCode, event)

        // โหมดตั้งค่าปุ่ม — จับทุกปุ่ม
        if (keySetupMode) {
            runOnUiThread { keyCaptureChannel?.invokeMethod("onKeyCaptured", keyCode) }
            return true
        }

        // โหมดปกติ — ส่ง trigger กลับ Flutter
        if (isTriggerKey(keyCode)) {
            runOnUiThread { methodChannel?.invokeMethod("onTriggerPressed", keyCode) }
            return true
        }

        return super.onKeyDown(keyCode, event)
    }

    override fun onKeyUp(keyCode: Int, event: KeyEvent?): Boolean {
        if (keySetupMode) return true  // กินใน setup mode

        if (isTriggerKey(keyCode)) {
            runOnUiThread { methodChannel?.invokeMethod("onTriggerReleased", keyCode) }
            return true
        }

        return super.onKeyUp(keyCode, event)
    }

    // รัน shell command แล้วคืน true ถ้าสำเร็จ (exit code 0)
    private fun runShell(cmd: String): Boolean {
        return try {
            val proc = Runtime.getRuntime().exec(arrayOf("sh", "-c", cmd))
            proc.waitFor(3, java.util.concurrent.TimeUnit.SECONDS)
            proc.exitValue() == 0
        } catch (_: Exception) {
            false
        }
    }

    fun bytesToHex(bytes: ByteArray): String {
        val sb = StringBuilder()
        for (b in bytes) {
            sb.append(String.format("%02X", b))
        }
        return sb.toString().trim()
    }
}