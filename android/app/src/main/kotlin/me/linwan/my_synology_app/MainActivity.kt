package me.linwan.my_synology_app

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private var musicChannel: MethodChannel? = null
    private val channelId = "nas_activity"
    private val permissionRequest = 3491
    private var pendingPermission: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        musicChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "me.linwan.synology/music")
        MusicService.attach(applicationContext, musicChannel!!)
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

    override fun onDestroy() {
        musicChannel?.let { MusicService.detach(it) }
        pendingPermission?.success(false)
        pendingPermission = null
        super.onDestroy()
    }
}
