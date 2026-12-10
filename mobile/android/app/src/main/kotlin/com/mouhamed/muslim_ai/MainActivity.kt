package com.mouhamed.muslim_ai

import android.app.ActivityManager
import android.os.Environment
import android.os.StatFs
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val DEVICE_CHANNEL = "com.mouhamed.muslim_ai/device"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            DEVICE_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "deviceStats" -> {
                    try {
                        val activityManager =
                            getSystemService(ACTIVITY_SERVICE) as ActivityManager
                        val memoryInfo = ActivityManager.MemoryInfo()
                        activityManager.getMemoryInfo(memoryInfo)

                        val storage = StatFs(Environment.getDataDirectory().absolutePath)
                        val runtime = Runtime.getRuntime()

                        result.success(
                            mapOf(
                                "totalRamBytes" to memoryInfo.totalMem,
                                "availableRamBytes" to memoryInfo.availMem,
                                "memoryThresholdBytes" to memoryInfo.threshold,
                                "lowMemory" to memoryInfo.lowMemory,
                                "lowRamDevice" to activityManager.isLowRamDevice,
                                "maxHeapBytes" to runtime.maxMemory(),
                                "totalStorageBytes" to storage.totalBytes,
                                "availableStorageBytes" to storage.availableBytes
                            )
                        )
                    } catch (error: Exception) {
                        result.error(
                            "DEVICE_STATS_UNAVAILABLE",
                            "Unable to read Android memory and storage information.",
                            error.message
                        )
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
