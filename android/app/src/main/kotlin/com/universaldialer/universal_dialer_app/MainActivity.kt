package com.universaldialer.universal_dialer_app

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.telecom.TelecomManager
import android.telephony.PhoneStateListener
import android.telephony.TelephonyCallback
import android.telephony.TelephonyManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val methodChannelName = "com.universaldialer/sim"
    private val eventChannelName = "com.universaldialer/sim_events"
    private val permRequestCode = 4091

    private var pendingPermissionResult: MethodChannel.Result? = null
    private var eventSink: EventChannel.EventSink? = null
    private var telephonyCallback: Any? = null
    @Suppress("DEPRECATION")
    private var legacyListener: PhoneStateListener? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, methodChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "checkPermissions" -> result.success(permissionStatus())
                    "requestPermissions" -> requestSimPermissions(result)
                    "placeCall" -> {
                        val phone = call.argument<String>("phone")
                        if (phone.isNullOrBlank()) {
                            result.error("INVALID_PHONE", "Phone number is required", null)
                        } else {
                            result.success(placeSimCall(phone))
                        }
                    }
                    "endCall" -> result.success(endSimCall())
                    "startKeepAlive" -> {
                        startKeepAlive()
                        result.success(true)
                    }
                    "stopKeepAlive" -> {
                        stopKeepAlive()
                        result.success(true)
                    }
                    "bringToFront" -> {
                        bringAppToFront()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, eventChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                    registerCallStateListener()
                }

                override fun onCancel(arguments: Any?) {
                    unregisterCallStateListener()
                    eventSink = null
                }
            })
    }

    private var lastCallState = TelephonyManager.CALL_STATE_IDLE

    private fun requiredPermissions(): Array<String> {
        val list = mutableListOf(
            Manifest.permission.CALL_PHONE,
            Manifest.permission.READ_PHONE_STATE
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            list.add(Manifest.permission.ANSWER_PHONE_CALLS)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            list.add(Manifest.permission.POST_NOTIFICATIONS)
        }
        return list.toTypedArray()
    }

    private fun hasPerm(perm: String): Boolean =
        ContextCompat.checkSelfPermission(this, perm) == PackageManager.PERMISSION_GRANTED

    private fun permissionStatus(): Map<String, Boolean> = mapOf(
        "callPhone" to hasPerm(Manifest.permission.CALL_PHONE),
        "readPhoneState" to hasPerm(Manifest.permission.READ_PHONE_STATE),
        "answerPhoneCalls" to (
            Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                hasPerm(Manifest.permission.ANSWER_PHONE_CALLS)
            )
    )

    private fun requestSimPermissions(result: MethodChannel.Result) {
        val missing = requiredPermissions().filter { !hasPerm(it) }
        if (missing.isEmpty()) {
            registerCallStateListener()
            result.success(permissionStatus())
            return
        }
        if (pendingPermissionResult != null) {
            result.error("BUSY", "Permission request already in progress", null)
            return
        }
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(this, missing.toTypedArray(), permRequestCode)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == permRequestCode) {
            if (hasPerm(Manifest.permission.READ_PHONE_STATE)) {
                registerCallStateListener()
            }
            pendingPermissionResult?.success(permissionStatus())
            pendingPermissionResult = null
        }
    }

    @SuppressLint("MissingPermission")
    private fun placeSimCall(phone: String): Map<String, Any> {
        val uri = Uri.parse("tel:${Uri.encode(phone)}")
        return if (hasPerm(Manifest.permission.CALL_PHONE)) {
            val intent = Intent(Intent.ACTION_CALL, uri).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
            startActivity(intent)
            mapOf("launched" to true, "mode" to "direct")
        } else {
            val intent = Intent(Intent.ACTION_DIAL, uri).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
            startActivity(intent)
            mapOf("launched" to true, "mode" to "dialer")
        }
    }

    @SuppressLint("MissingPermission")
    @Suppress("DEPRECATION")
    private fun endSimCall(): Map<String, Any> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
            return mapOf("ended" to false, "reason" to "android_below_9")
        }
        if (!hasPerm(Manifest.permission.ANSWER_PHONE_CALLS)) {
            return mapOf("ended" to false, "reason" to "permission_denied")
        }
        return try {
            val tm = getSystemService(Context.TELECOM_SERVICE) as TelecomManager
            val ok = tm.endCall()
            mapOf("ended" to ok, "reason" to if (ok) "ok" else "system_declined")
        } catch (e: Exception) {
            mapOf("ended" to false, "reason" to (e.message ?: "error"))
        }
    }

    private fun startKeepAlive() {
        try {
            val intent = Intent(this, KeepAliveService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(intent)
            } else {
                startService(intent)
            }
        } catch (_: Exception) {
            // Safe no-op if OEM blocks foreground start.
        }
    }

    private fun stopKeepAlive() {
        try {
            stopService(Intent(this, KeepAliveService::class.java))
        } catch (_: Exception) {}
    }

    private fun bringAppToFront() {
        try {
            val intent = Intent(this, MainActivity::class.java).apply {
                addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP
                )
            }
            startActivity(intent)
        } catch (_: Exception) {}
    }

    private fun emitState(state: Int) {
        val wasOffhook = lastCallState == TelephonyManager.CALL_STATE_OFFHOOK
        lastCallState = state
        val label = when (state) {
            TelephonyManager.CALL_STATE_RINGING -> "ringing"
            TelephonyManager.CALL_STATE_OFFHOOK -> "offhook"
            else -> "idle"
        }
        runOnUiThread {
            eventSink?.success(mapOf("state" to label))
        }
        // Automatically return to Universal Dialer once the SIM call ends.
        if (wasOffhook && state == TelephonyManager.CALL_STATE_IDLE) {
            bringAppToFront()
        }
    }

    private fun registerCallStateListener() {
        if (eventSink == null || !hasPerm(Manifest.permission.READ_PHONE_STATE)) return
        unregisterCallStateListener()

        val tm = getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val cb = object : TelephonyCallback(), TelephonyCallback.CallStateListener {
                override fun onCallStateChanged(state: Int) = emitState(state)
            }
            telephonyCallback = cb
            tm.registerTelephonyCallback(mainExecutor, cb)
        } else {
            @Suppress("DEPRECATION")
            val listener = object : PhoneStateListener() {
                @Deprecated("Deprecated in Java")
                override fun onCallStateChanged(state: Int, phoneNumber: String?) {
                    emitState(state)
                }
            }
            legacyListener = listener
            @Suppress("DEPRECATION")
            tm.listen(listener, PhoneStateListener.LISTEN_CALL_STATE)
        }
    }

    @Suppress("DEPRECATION")
    private fun unregisterCallStateListener() {
        val tm = getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val cb = telephonyCallback as? TelephonyCallback
            if (cb != null) {
                tm.unregisterTelephonyCallback(cb)
                telephonyCallback = null
            }
        } else {
            val listener = legacyListener
            if (listener != null) {
                tm.listen(listener, PhoneStateListener.LISTEN_NONE)
                legacyListener = null
            }
        }
    }

    override fun onDestroy() {
        unregisterCallStateListener()
        stopKeepAlive()
        super.onDestroy()
    }
}
