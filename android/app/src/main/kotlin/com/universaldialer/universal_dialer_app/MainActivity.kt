package com.universaldialer.universal_dialer_app

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.CallLog
import android.provider.DocumentsContract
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
    private val folderRequestCode = 4092
    private val prefsName = "dialer_prefs"
    private val prefTreeUri = "recordings_tree_uri"
    private val prefTreeName = "recordings_tree_name"
    private val prefPendingUploads = "pending_recording_uploads"
    private val maxRecordingBytes = 30L * 1024L * 1024L
    private val supportedAudioExtensions = setOf(
        "mp3", "m4a", "wav", "aac", "ogg", "opus",
        "amr", "flac", "webm", "3gp", "3gpp", "mp4", "wma", "caf"
    )

    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingFolderResult: MethodChannel.Result? = null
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
                    "pickRecordingsFolder" -> pickRecordingsFolder(result)
                    "getSavedRecordingsFolder" -> result.success(getSavedRecordingsFolder())
                    "findLatestRecording" -> {
                        val sinceMs = (call.argument<Number>("sinceEpochMs"))?.toLong() ?: 0L
                        val maxMs = (call.argument<Number>("maxEpochMs"))?.toLong() ?: 0L
                        val targetPhone = call.argument<String>("targetPhone") ?: ""
                        val contactName = call.argument<String>("contactName") ?: ""
                        findLatestRecording(sinceMs, maxMs, targetPhone, contactName, result)
                    }
                    "deleteRecording" -> {
                        val docUri = call.argument<String>("docUri")
                        if (docUri.isNullOrBlank()) {
                            result.success(false)
                        } else {
                            deleteRecording(docUri, result)
                        }
                    }
                    "readRecordingBytes" -> {
                        val docUri = call.argument<String>("docUri")
                        if (docUri.isNullOrBlank()) {
                            result.success(null)
                        } else {
                            readRecordingBytes(docUri, result)
                        }
                    }
                    "savePendingUploads" -> {
                        val json = call.argument<String>("json") ?: "[]"
                        getSharedPreferences(prefsName, Context.MODE_PRIVATE).edit()
                            .putString(prefPendingUploads, json)
                            .apply()
                        result.success(true)
                    }
                    "getPendingUploads" -> {
                        val json = getSharedPreferences(prefsName, Context.MODE_PRIVATE)
                            .getString(prefPendingUploads, "[]") ?: "[]"
                        result.success(json)
                    }
                    "getLatestCallResult" -> {
                        val phone = call.argument<String>("phone") ?: ""
                        val sinceMs = (call.argument<Number>("sinceEpochMs"))?.toLong() ?: 0L
                        getLatestCallResult(phone, sinceMs, result)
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
            Manifest.permission.READ_PHONE_STATE,
            Manifest.permission.READ_CALL_LOG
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
        "readCallLog" to hasPerm(Manifest.permission.READ_CALL_LOG),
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

    private fun pickRecordingsFolder(result: MethodChannel.Result) {
        if (pendingFolderResult != null) {
            result.error("BUSY", "Folder picker already open", null)
            return
        }
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                        Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
                )
            }
            pendingFolderResult = result
            @Suppress("DEPRECATION")
            startActivityForResult(intent, folderRequestCode)
        } catch (e: Exception) {
            pendingFolderResult = null
            result.error("PICKER_ERROR", e.message ?: "Could not open folder picker", null)
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != folderRequestCode) return
        val callback = pendingFolderResult
        pendingFolderResult = null
        if (callback == null) return

        val treeUri = if (resultCode == Activity.RESULT_OK) data?.data else null
        if (treeUri == null) {
            callback.success(null)
            return
        }

        var canDelete = false
        try {
            contentResolver.takePersistableUriPermission(
                treeUri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
            )
            canDelete = true
        } catch (_: SecurityException) {
            try {
                contentResolver.takePersistableUriPermission(
                    treeUri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION
                )
            } catch (_: SecurityException) {
                // Some OEMs still grant temporary access even if persist throws.
            }
        }

        val displayName = friendlyFolderName(treeUri)
        getSharedPreferences(prefsName, Context.MODE_PRIVATE).edit()
            .putString(prefTreeUri, treeUri.toString())
            .putString(prefTreeName, displayName)
            .apply()

        callback.success(
            mapOf(
                "uri" to treeUri.toString(),
                "name" to displayName,
                "canDelete" to canDelete.toString()
            )
        )
    }

    private fun friendlyFolderName(treeUri: Uri): String {
        return try {
            val docId = DocumentsContract.getTreeDocumentId(treeUri)
            val cleaned = docId.substringAfter(':', docId).trim('/')
            if (cleaned.isNotBlank()) cleaned else docId
        } catch (_: Exception) {
            treeUri.lastPathSegment ?: "Recordings"
        }
    }

    private fun getSavedRecordingsFolder(): Map<String, String>? {
        val prefs = getSharedPreferences(prefsName, Context.MODE_PRIVATE)
        val uriStr = prefs.getString(prefTreeUri, null) ?: return null
        val uri = Uri.parse(uriStr)
        val perm = contentResolver.persistedUriPermissions.firstOrNull {
            it.uri == uri && it.isReadPermission
        } ?: return null
        val name = prefs.getString(prefTreeName, null) ?: friendlyFolderName(uri)
        return mapOf(
            "uri" to uriStr,
            "name" to name,
            "canDelete" to perm.isWritePermission.toString()
        )
    }

    private fun normalizeAlphaNum(raw: String?): String {
        if (raw.isNullOrBlank()) return ""
        return raw.lowercase().filter { it.isLetterOrDigit() }
    }

    /**
     * Checks if a recording filename belongs to the given app-placed call.
     * - Returns 2 for exact phone-number match (last 10 digits found in filename)
     * - Returns 1 for contact-name match (normalized name found in filename)
     * - Returns 0 if filename has no conflicting 10-digit number (timestamp-only fallback)
     * - Returns -1 if filename clearly belongs to a DIFFERENT phone number (hard reject!)
     */
    private fun recordingMatchScore(
        filename: String,
        targetPhone: String,
        contactName: String
    ): Int {
        val targetTail = last10Digits(targetPhone)
        val fileDigits = filename.filter { it.isDigit() }

        if (targetTail.length == 10 && fileDigits.contains(targetTail)) {
            return 2
        }

        // Reject if filename contains another standalone 10-digit phone number (ignores timestamps like 261230_174941)
        val embeddedNumber = Regex("(?<!\\d)(?:\\+?91)?([6-9]\\d{9})(?!\\d)")
            .find(filename.replace(Regex("[\\s-]"), ""))
        if (embeddedNumber != null) {
            val foundTail = embeddedNumber.groupValues[1]
            if (targetTail.length == 10 && foundTail != targetTail) {
                return -1
            }
        }

        val normName = normalizeAlphaNum(contactName)
        val normFile = normalizeAlphaNum(filename.substringBeforeLast('.'))
        if (normName.length >= 3 && normFile.contains(normName)) {
            return 1
        }

        return 0
    }

    private fun findLatestRecording(
        sinceEpochMs: Long,
        maxEpochMs: Long,
        targetPhone: String,
        contactName: String,
        result: MethodChannel.Result
    ) {
        val folder = getSavedRecordingsFolder()
        if (folder == null) {
            result.success(null)
            return
        }
        val treeUri = Uri.parse(folder["uri"])

        Thread {
            try {
                val treeDocId = DocumentsContract.getTreeDocumentId(treeUri)
                val projection = arrayOf(
                    DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                    DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                    DocumentsContract.Document.COLUMN_MIME_TYPE,
                    DocumentsContract.Document.COLUMN_LAST_MODIFIED,
                    DocumentsContract.Document.COLUMN_SIZE
                )

                var bestDocId: String? = null
                var bestName: String? = null
                var bestMime = "application/octet-stream"
                var bestModified = 0L
                var bestScore = -1

                fun scanFolder(parentDocId: String, depth: Int) {
                    if (depth > 2) return
                    val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, parentDocId)
                    contentResolver.query(childrenUri, projection, null, null, null)?.use { cursor ->
                        val idIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
                        val nameIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
                        val mimeIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_MIME_TYPE)
                        val modIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_LAST_MODIFIED)
                        val sizeIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_SIZE)

                        while (cursor.moveToNext()) {
                            val docId = if (idIdx >= 0) cursor.getString(idIdx) else null
                            val name = if (nameIdx >= 0) cursor.getString(nameIdx) else null
                            val mime = if (mimeIdx >= 0) cursor.getString(mimeIdx) else null
                            val modified = if (modIdx >= 0) cursor.getLong(modIdx) else 0L
                            val size = if (sizeIdx >= 0) cursor.getLong(sizeIdx) else 0L

                            if (docId.isNullOrBlank() || name.isNullOrBlank()) continue
                            if (mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                                scanFolder(docId, depth + 1)
                                continue
                            }
                            if (size <= 0L || size > maxRecordingBytes) continue
                            if (modified < sinceEpochMs) continue
                            if (maxEpochMs > 0L && modified > maxEpochMs) continue

                            val ext = name.substringAfterLast('.', "").lowercase()
                            val isAudioMime = mime != null && mime.startsWith("audio/", ignoreCase = true)
                            if (!isAudioMime && ext !in supportedAudioExtensions) continue

                            // Strictly reject recordings belonging to a different phone number.
                            val score = recordingMatchScore(name, targetPhone, contactName)
                            if (score < 0) continue

                            val isBetter = score > bestScore || (score == bestScore && modified >= bestModified)
                            if (isBetter) {
                                bestScore = score
                                bestDocId = docId
                                bestName = name
                                bestMime = when (ext) {
                                    "mp3" -> "audio/mpeg"
                                    "m4a" -> "audio/mp4"
                                    "wav" -> "audio/wav"
                                    "aac" -> "audio/aac"
                                    "ogg", "opus" -> "audio/ogg"
                                    "amr" -> "audio/amr"
                                    "flac" -> "audio/flac"
                                    "webm" -> "audio/webm"
                                    "3gp", "3gpp" -> "audio/3gpp"
                                    else -> if (!mime.isNullOrBlank() && mime != "application/octet-stream") {
                                        mime
                                    } else {
                                        "application/octet-stream"
                                    }
                                }
                                bestModified = modified
                            }
                        }
                    }
                }

                scanFolder(treeDocId, 0)

                val resolvedDocId = bestDocId
                val resolvedName = bestName
                if (resolvedDocId == null || resolvedName == null) {
                    runOnUiThread { result.success(null) }
                    return@Thread
                }

                val docUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, resolvedDocId)
                val bytes = contentResolver.openInputStream(docUri)?.use { it.readBytes() }
                if (bytes == null || bytes.isEmpty() || bytes.size.toLong() > maxRecordingBytes) {
                    runOnUiThread { result.success(null) }
                    return@Thread
                }

                val payload = mapOf<String, Any>(
                    "name" to resolvedName,
                    "mimeType" to bestMime,
                    "bytes" to bytes,
                    "lastModifiedMs" to bestModified,
                    "docUri" to docUri.toString()
                )
                runOnUiThread { result.success(payload) }
            } catch (_: Exception) {
                runOnUiThread { result.success(null) }
            }
        }.start()
    }

    private fun deleteRecording(docUriStr: String, result: MethodChannel.Result) {
        val folder = getSavedRecordingsFolder()
        if (folder == null || folder["canDelete"] != "true") {
            result.success(false)
            return
        }
        val treeUri = Uri.parse(folder["uri"])
        val docUri = Uri.parse(docUriStr)
        if (docUri.scheme != "content" || docUri.authority != treeUri.authority) {
            result.success(false)
            return
        }

        Thread {
            val deleted = try {
                DocumentsContract.deleteDocument(contentResolver, docUri)
            } catch (_: Exception) {
                false
            }
            runOnUiThread { result.success(deleted) }
        }.start()
    }

    private fun readRecordingBytes(docUriStr: String, result: MethodChannel.Result) {
        val folder = getSavedRecordingsFolder()
        if (folder == null) {
            result.success(null)
            return
        }
        val treeUri = Uri.parse(folder["uri"])
        val docUri = Uri.parse(docUriStr)
        if (docUri.scheme != "content" || docUri.authority != treeUri.authority) {
            result.success(null)
            return
        }

        Thread {
            val bytes = try {
                contentResolver.openInputStream(docUri)?.use { it.readBytes() }
            } catch (_: Exception) {
                null
            }
            val valid = if (bytes != null && bytes.isNotEmpty() && bytes.size.toLong() <= maxRecordingBytes) {
                bytes
            } else {
                null
            }
            runOnUiThread { result.success(valid) }
        }.start()
    }

    private fun last10Digits(raw: String?): String {
        if (raw.isNullOrBlank()) return ""
        val digits = raw.filter { it.isDigit() }
        return if (digits.length > 10) digits.takeLast(10) else digits
    }

    @SuppressLint("MissingPermission")
    private fun getLatestCallResult(
        targetPhone: String,
        sinceEpochMs: Long,
        result: MethodChannel.Result
    ) {
        if (!hasPerm(Manifest.permission.READ_CALL_LOG)) {
            result.success(mapOf("found" to false, "reason" to "permission_denied"))
            return
        }
        val targetTail = last10Digits(targetPhone)

        Thread {
            try {
                val projection = arrayOf(
                    CallLog.Calls.NUMBER,
                    CallLog.Calls.TYPE,
                    CallLog.Calls.DATE,
                    CallLog.Calls.DURATION
                )
                val selection = "${CallLog.Calls.DATE} >= ?"
                val selectionArgs = arrayOf((sinceEpochMs - 5000L).toString())
                val sortOrder = "${CallLog.Calls.DATE} DESC"

                var match: Map<String, Any>? = null
                contentResolver.query(
                    CallLog.Calls.CONTENT_URI,
                    projection,
                    selection,
                    selectionArgs,
                    sortOrder
                )?.use { cursor ->
                    val numIdx = cursor.getColumnIndex(CallLog.Calls.NUMBER)
                    val typeIdx = cursor.getColumnIndex(CallLog.Calls.TYPE)
                    val dateIdx = cursor.getColumnIndex(CallLog.Calls.DATE)
                    val durIdx = cursor.getColumnIndex(CallLog.Calls.DURATION)

                    while (cursor.moveToNext()) {
                        val type = if (typeIdx >= 0) cursor.getInt(typeIdx) else 0
                        if (type != CallLog.Calls.OUTGOING_TYPE) continue
                        val num = if (numIdx >= 0) cursor.getString(numIdx) else null
                        if (targetTail.isNotEmpty() && last10Digits(num) != targetTail) continue

                        val dateMs = if (dateIdx >= 0) cursor.getLong(dateIdx) else 0L
                        val durationSec = if (durIdx >= 0) cursor.getLong(durIdx) else 0L
                        match = mapOf(
                            "found" to true,
                            "durationSeconds" to durationSec,
                            "type" to type,
                            "dateMs" to dateMs
                        )
                        break
                    }
                }

                runOnUiThread {
                    result.success(match ?: mapOf("found" to false, "reason" to "not_found"))
                }
            } catch (e: Exception) {
                runOnUiThread {
                    result.success(mapOf("found" to false, "reason" to (e.message ?: "error")))
                }
            }
        }.start()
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
