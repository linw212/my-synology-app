package me.linwan.my_synology_app

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.PictureInPictureParams
import android.content.Intent
import android.content.Context
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.net.wifi.WifiManager
import android.os.Build
import android.util.Rational
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.math.roundToInt

class MainActivity : FlutterFragmentActivity() {
    private var musicChannel: MethodChannel? = null
    private var pipChannel: MethodChannel? = null
    private var lanChannel: MethodChannel? = null
    private var multicastLock: WifiManager.MulticastLock? = null
    private val channelId = "nas_activity"
    private val permissionRequest = 3491
    private var pendingPermission: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        CinemaFrames.attach(flutterEngine)
        lanChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "me.linwan.synology/lan").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "acquireMulticastLock" -> {
                        try {
                            val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
                            if (wifi != null) {
                                val lock = multicastLock ?: wifi.createMulticastLock("my_synology_lan").apply {
                                    setReferenceCounted(false)
                                    multicastLock = this
                                }
                                if (!lock.isHeld) lock.acquire()
                            }
                            result.success(null)
                        } catch (_: Exception) {
                            result.success(null)
                        }
                    }
                    "releaseMulticastLock" -> {
                        try {
                            multicastLock?.let { if (it.isHeld) it.release() }
                        } catch (_: Exception) {
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        musicChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "me.linwan.synology/music")
        MusicService.attach(applicationContext, musicChannel!!)
        pipChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "me.linwan.synology/cinemaPip").apply {
            setMethodCallHandler { call, result ->
                val supported = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                    packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)
                when (call.method) {
                    "supported" -> result.success(supported)
                    "enter" -> {
                        if (!supported) {
                            result.success(false)
                        } else {
                            val entered = try {
                                val ratio = (call.arguments as? Number)?.toDouble()
                                    ?.takeIf { it.isFinite() && it > 0.0 }
                                    ?.coerceIn(1.0 / 2.39, 2.39) ?: (16.0 / 9.0)
                                val rational = Rational((ratio * 1000.0).roundToInt(), 1000)
                                val params = PictureInPictureParams.Builder()
                                    .setAspectRatio(rational)
                                    .build()
                                enterPictureInPictureMode(params)
                            } catch (_: Exception) {
                                false
                            }
                            result.success(entered)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "me.linwan.synology/alerts")
            .setMethodCallHandler { call, result ->
                val manager = getSystemService(NotificationManager::class.java)
                when (call.method) {
                    "request" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            manager.createNotificationChannel(NotificationChannel(
                                channelId, "NAS activity", NotificationManager.IMPORTANCE_DEFAULT))
                        }
                        if (Build.VERSION.SDK_INT >= 33 &&
                            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                            if (pendingPermission != null) result.success(false) else {
                                pendingPermission = result
                                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), permissionRequest)
                            }
                        } else result.success(manager.areNotificationsEnabled())
                    }
                    "show" -> {
                        val message = call.arguments as? String
                        if (!message.isNullOrBlank() && manager.areNotificationsEnabled()) {
                            val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, channelId)
                                else @Suppress("DEPRECATION") Notification.Builder(this)
                            val intent = Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
                            val action = PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
                            val item = builder.setSmallIcon(R.drawable.ic_nas_status)
                                .setContentTitle("My Synology NAS").setContentText(message.take(180))
                                .setVisibility(Notification.VISIBILITY_PRIVATE)
                                .setContentIntent(action).setAutoCancel(true).build()
                            manager.notify(message.hashCode(), item)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == permissionRequest) {
            pendingPermission?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED &&
                getSystemService(NotificationManager::class.java).areNotificationsEnabled())
            pendingPermission = null
        }
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        if (!isInPictureInPictureMode) {
            pipChannel?.invokeMethod("exit", null)
        }
    }

    override fun onDestroy() {
        try {
            multicastLock?.let { if (it.isHeld) it.release() }
        } catch (_: Exception) {
        }
        multicastLock = null
        lanChannel?.setMethodCallHandler(null)
        lanChannel = null
        pipChannel?.setMethodCallHandler(null)
        pipChannel = null
        musicChannel?.let { MusicService.detach(it) }
        pendingPermission?.success(false)
        pendingPermission = null
        super.onDestroy()
    }
}
