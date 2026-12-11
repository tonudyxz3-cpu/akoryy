package com.example.akoryy

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.media.audiofx.BassBoost
import android.media.audiofx.Equalizer
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private var wakeLock: PowerManager.WakeLock? = null
    private var wifiLock: WifiManager.WifiLock? = null

    private var eqSessionId: Int = 0
    private var equalizer: Equalizer? = null
    private var bassBoost: BassBoost? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 33) {
            if (ContextCompat.checkSelfPermission(
                    this,
                    Manifest.permission.POST_NOTIFICATIONS
                ) != PackageManager.PERMISSION_GRANTED
            ) {
                ActivityCompat.requestPermissions(
                    this,
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                    1001
                )
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.example.akoryy/wakelock"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "acquire" -> {
                    acquireLocks()
                    result.success(null)
                }
                "release" -> {
                    releaseLocks()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.example.akoryy/equalizer"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "attach" -> {
                    val sessionId = call.argument<Int>("sessionId") ?: 0
                    result.success(attachEqualizer(sessionId))
                }
                "apply" -> {
                    val sessionId = call.argument<Int>("sessionId") ?: 0
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    val bands = call.argument<List<Int>>("bandsMb") ?: emptyList()
                    val bass = call.argument<Int>("bassStrength") ?: 0
                    result.success(applyEqualizer(sessionId, enabled, bands, bass))
                }
                "release" -> {
                    releaseEqualizer()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun attachEqualizer(sessionId: Int): Map<String, Any> {
        if (sessionId <= 0) {
            return mapOf("supported" to false)
        }
        return try {
            if (eqSessionId != sessionId || equalizer == null) {
                releaseEqualizer()
                eqSessionId = sessionId
                equalizer = Equalizer(0, sessionId)
                try {
                    bassBoost = BassBoost(0, sessionId)
                } catch (_: Throwable) {
                    bassBoost = null
                }
            }
            val eq = equalizer ?: return mapOf("supported" to false)
            val numBands = eq.numberOfBands.toInt()
            val range = eq.bandLevelRange
            val minMb = if (range.size >= 2) range[0].toInt() else -1500
            val maxMb = if (range.size >= 2) range[1].toInt() else 1500
            val freqsHz = mutableListOf<Int>()
            for (i in 0 until numBands) {
                freqsHz.add(eq.getCenterFreq(i.toShort()) / 1000)
            }
            mapOf(
                "supported" to true,
                "bandCount" to numBands,
                "minMb" to minMb,
                "maxMb" to maxMb,
                "freqsHz" to freqsHz
            )
        } catch (_: Throwable) {
            releaseEqualizer()
            mapOf("supported" to false)
        }
    }

    private fun applyEqualizer(
        sessionId: Int,
        enabled: Boolean,
        bandsMb: List<Int>,
        bassStrength: Int
    ): Boolean {
        if (sessionId <= 0) return false
        return try {
            if (eqSessionId != sessionId || equalizer == null) {
                val info = attachEqualizer(sessionId)
                if (info["supported"] != true) return false
            }
            val eq = equalizer ?: return false
            eq.enabled = enabled
            if (enabled && bandsMb.isNotEmpty()) {
                val numBands = eq.numberOfBands.toInt()
                val range = eq.bandLevelRange
                val minMb = if (range.size >= 2) range[0].toInt() else -1500
                val maxMb = if (range.size >= 2) range[1].toInt() else 1500
                val count = minOf(numBands, bandsMb.size)
                for (i in 0 until count) {
                    val clamped = bandsMb[i].coerceIn(minMb, maxMb).toShort()
                    eq.setBandLevel(i.toShort(), clamped)
                }
            }
            try {
                bassBoost?.let { bb ->
                    val clampedBass = bassStrength.coerceIn(0, 1000).toShort()
                    bb.enabled = enabled && clampedBass > 0
                    if (bb.enabled) {
                        bb.setStrength(clampedBass)
                    }
                }
            } catch (_: Throwable) {}
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun releaseEqualizer() {
        try {
            equalizer?.release()
        } catch (_: Throwable) {}
        equalizer = null
        try {
            bassBoost?.release()
        } catch (_: Throwable) {}
        bassBoost = null
        eqSessionId = 0
    }

    private fun acquireLocks() {
        try {
            if (wakeLock == null) {
                val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                wakeLock = pm.newWakeLock(
                    PowerManager.PARTIAL_WAKE_LOCK,
                    "akoryy:AudioWakeLock"
                ).apply { setReferenceCounted(false) }
            }
            if (wakeLock?.isHeld == false) {
                wakeLock?.acquire(6 * 60 * 60 * 1000L)
            }

            if (wifiLock == null) {
                val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                @Suppress("DEPRECATION")
                val mode = if (Build.VERSION.SDK_INT >= 29) {
                    WifiManager.WIFI_MODE_FULL_LOW_LATENCY
                } else {
                    WifiManager.WIFI_MODE_FULL_HIGH_PERF
                }
                wifiLock = wm.createWifiLock(mode, "akoryy:AudioWifiLock")
                    .apply { setReferenceCounted(false) }
            }
            if (wifiLock?.isHeld == false) {
                wifiLock?.acquire()
            }
        } catch (_: Exception) {}
    }

    private fun releaseLocks() {
        try {
            if (wakeLock?.isHeld == true) wakeLock?.release()
            if (wifiLock?.isHeld == true) wifiLock?.release()
        } catch (_: Exception) {}
    }

    override fun onDestroy() {
        releaseEqualizer()
        releaseLocks()
        super.onDestroy()
    }
}
