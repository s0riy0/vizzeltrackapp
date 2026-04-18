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

import com.rfid.transpacket.ReaderHelp
import com.rfid.transpacket.RFIDLogCallBack
import com.rfid.transpacket.TagCallback
import com.rfid.transpacket.ReadTag

class MainActivity: FlutterActivity() {
    private val CHANNEL = "com.example.assetcouting/uhf"
    private val EVENT_CHANNEL = "com.example.assetcouting/uhf_event"
    
    private var readerHelp: ReaderHelp? = null
    private var eventSink: EventChannel.EventSink? = null
    private var methodChannel: MethodChannel? = null 

    private var isScanning = false
    private var scanThread: Thread? = null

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
                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    // 🔫 ดักจับปุ่มกด (Trigger)
    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        // เพิ่มรหัสปุ่มที่เป็นไปได้ทั้งหมดของ DT50
        if (keyCode == 131 || keyCode == 132 || keyCode == 133 || keyCode == 134 || 
            keyCode == 135 || keyCode == 293 || keyCode == 290 || keyCode == 520 || 
            keyCode == 521 || keyCode == 522 || keyCode == 523) {
            
            if (event?.repeatCount == 0) {
                runOnUiThread {
                    methodChannel?.invokeMethod("onTriggerPressed", null)
                }
            }
            return true 
        }
        return super.onKeyDown(keyCode, event)
    }

    fun bytesToHex(bytes: ByteArray): String {
        val sb = StringBuilder()
        for (b in bytes) {
            sb.append(String.format("%02X", b))
        }
        return sb.toString().trim()
    }
}