package com.example.smartpay

import android.Manifest
import android.content.pm.PackageManager
import android.provider.Telephony
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private val channelName = "mw.utilities/escom_sms"
    private val smsPermissionRequest = 4417
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasReadPermission" -> result.success(hasReadSms())
                    "requestReadPermission" -> requestReadSms(result)
                    "readEscomMessages" -> {
                        val optedIn = call.argument<Boolean>("optedIn") == true
                        if (!optedIn || !hasReadSms()) {
                            result.success(emptyList<String>())
                        } else {
                            result.success(queryEscomBodies())
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun hasReadSms(): Boolean {
        return ContextCompat.checkSelfPermission(this, Manifest.permission.READ_SMS) ==
            PackageManager.PERMISSION_GRANTED
    }

    private fun requestReadSms(result: MethodChannel.Result) {
        if (hasReadSms()) {
            result.success(true)
            return
        }
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.READ_SMS),
            smsPermissionRequest,
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != smsPermissionRequest) return
        val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        pendingPermissionResult?.success(granted)
        pendingPermissionResult = null
    }

    private fun queryEscomBodies(): List<String> {
        val bodies = mutableListOf<String>()
        val cutoff = System.currentTimeMillis() - 60L * 24 * 60 * 60 * 1000
        val cursor = contentResolver.query(
            Telephony.Sms.Inbox.CONTENT_URI,
            arrayOf(Telephony.Sms.BODY, Telephony.Sms.DATE),
            "${Telephony.Sms.ADDRESS} LIKE ? AND ${Telephony.Sms.DATE} >= ?",
            arrayOf("%ESCOM%", cutoff.toString()),
            "${Telephony.Sms.DATE} DESC",
        ) ?: return bodies
        cursor.use {
            val bodyIndex = it.getColumnIndex(Telephony.Sms.BODY)
            if (bodyIndex < 0) return bodies
            while (it.moveToNext() && bodies.size < 40) {
                val body = it.getString(bodyIndex)
                if (!body.isNullOrBlank()) bodies.add(body)
            }
        }
        return bodies
    }
}
