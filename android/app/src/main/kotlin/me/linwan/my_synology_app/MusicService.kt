package me.linwan.my_synology_app

import android.app.*
import android.content.*
import android.media.AudioManager
import android.media.MediaMetadata
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import io.flutter.plugin.common.MethodChannel

// All calls run on the main thread. Only Flutter owns the decoder. ExoPlayer
// handles audio focus because video_player's mixWithOthers is false.
class MusicService : Service() {
    companion object {
        private const val CHANNEL = "nas_music"
        private const val ID = 9021
        private var bridge: MethodChannel? = null
        private var running: MusicService? = null
        private var pending: Pair<Map<*, *>, MethodChannel.Result>? = null

        fun attach(context: Context, channel: MethodChannel) {
            bridge?.let { detach(it) }
            bridge = channel
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "stop" -> {
                        clear()
                        result.success(false)
                    }
                    "update" -> {
                        val data = call.arguments as Map<*, *>
                        val service = running
                        if (service != null) {
                            service.update(data, result)
                        } else {
                            val starting = pending != null
                            pending?.second?.success(false)
                            pending = data to result
                            if (!starting) try {
                                val intent = Intent(context, MusicService::class.java)
                                if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent)
                                else context.startService(intent)
                            } catch (_: RuntimeException) {
                                clear()
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }

        private fun clear() {
            pending?.second?.success(false)
            pending = null
            running?.shutdown()
        }

        fun detach(channel: MethodChannel) {
            if (bridge !== channel) return
            channel.setMethodCallHandler(null)
            bridge = null
            clear()
        }
    }

    private lateinit var session: MediaSession
    private lateinit var open: PendingIntent
    private lateinit var wakeLock: PowerManager.WakeLock
    private val handler = Handler(Looper.getMainLooper())
    private val expire = Runnable {
        command("unavailable")
        shutdown()
    }
    private val noisy = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = command("pause")
    }

    private fun command(name: String, argument: Any? = null) {
        if (running === this) bridge?.invokeMethod(name, argument)
    }

    override fun onCreate() {
        super.onCreate()
        open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_IMMUTABLE)
        session = MediaSession(this, CHANNEL)
        session.setSessionActivity(open)
        session.setCallback(object : MediaSession.Callback() {
            override fun onPlay() = command("play")
            override fun onPause() = command("pause")
            override fun onStop() = command("stop")
            override fun onSkipToNext() = command("next")
            override fun onSkipToPrevious() = command("previous")
            override fun onSeekTo(pos: Long) = command("seek", pos)
        })
        wakeLock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "MySynology:music")
        val filter = IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY)
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(noisy, filter, RECEIVER_NOT_EXPORTED)
        else registerReceiver(noisy, filter)
        if (Build.VERSION.SDK_INT >= 26) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(CHANNEL, "Audio Station", NotificationManager.IMPORTANCE_LOW))
        }
    }

    override fun onBind(intent: Intent?) = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val request = pending
        if (request != null) {
            pending = null
            running = this
            update(request.first, request.second)
        } else if (running === this) {
            intent?.action?.let { command(it) }
        } else {
            // Flutter can cancel the update after startForegroundService was issued.
            if (Build.VERSION.SDK_INT >= 26 && intent?.action == null) {
                try {
                    val notification = Notification.Builder(this, CHANNEL)
                        .setSmallIcon(R.drawable.ic_nas_status)
                        .setContentTitle("Audio Station")
                        .setOnlyAlertOnce(true)
                        .build()
                    startForeground(ID, notification)
                    stopForeground(STOP_FOREGROUND_REMOVE)
                } catch (_: RuntimeException) {
                    // The OS may have revoked permission to enter the foreground.
                }
            }
            stopSelf(startId)
        }
        return START_NOT_STICKY
    }

    @Suppress("DEPRECATION")
    private fun update(data: Map<*, *>, result: MethodChannel.Result) {
        try {
            val title = data["title"] as String
            val artist = data["artist"] as String
            val playing = data["playing"] == true
            val buffering = data["buffering"] == true
            val duration = (data["duration"] as Number).toLong()
            session.setMetadata(MediaMetadata.Builder()
                .putString(MediaMetadata.METADATA_KEY_TITLE, title)
                .putString(MediaMetadata.METADATA_KEY_ARTIST, artist)
                .putString(MediaMetadata.METADATA_KEY_ALBUM, data["album"] as String)
                .putLong(MediaMetadata.METADATA_KEY_DURATION, duration).build())
            val state = when {
                buffering -> PlaybackState.STATE_BUFFERING
                playing -> PlaybackState.STATE_PLAYING
                else -> PlaybackState.STATE_PAUSED
            }
            val actions = PlaybackState.ACTION_PLAY_PAUSE or PlaybackState.ACTION_PLAY or
                PlaybackState.ACTION_PAUSE or PlaybackState.ACTION_STOP or
                PlaybackState.ACTION_SKIP_TO_PREVIOUS or PlaybackState.ACTION_SKIP_TO_NEXT
            session.setPlaybackState(PlaybackState.Builder()
                .setActions(if (duration > 0) actions or PlaybackState.ACTION_SEEK_TO else actions)
                .setState(state, (data["position"] as Number).toLong(),
                    if (playing && !buffering) 1f else 0f).build())
            session.isActive = true
            fun button(name: String) = PendingIntent.getService(this, 0,
                Intent(this, MusicService::class.java).setAction(name), PendingIntent.FLAG_IMMUTABLE)
            val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL)
                else Notification.Builder(this)
            val pause = playing || buffering
            val notification = builder.setSmallIcon(R.drawable.ic_nas_status)
                .setContentTitle(title).setContentText(artist).setContentIntent(open)
                .setOngoing(true).setOnlyAlertOnce(true).setCategory(Notification.CATEGORY_TRANSPORT)
                .addAction(android.R.drawable.ic_media_previous, getString(R.string.music_previous), button("previous"))
                .addAction(if (pause) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play,
                    getString(if (pause) R.string.music_pause else R.string.music_play),
                    button(if (pause) "pause" else "play"))
                .addAction(android.R.drawable.ic_media_next, getString(R.string.music_next), button("next"))
                .setStyle(Notification.MediaStyle().setMediaSession(session.sessionToken)
                    .setShowActionsInCompactView(0, 1, 2)).build()
            startForeground(ID, notification)
            handler.removeCallbacks(expire)
            if (playing || buffering) {
                if (!wakeLock.isHeld) wakeLock.acquire()
            } else {
                if (wakeLock.isHeld) wakeLock.release()
                handler.postDelayed(expire, 10 * 60_000L)
            }
            result.success(true)
        } catch (_: RuntimeException) {
            shutdown()
            result.success(false)
        }
    }

    private fun shutdown() {
        handler.removeCallbacks(expire)
        if (wakeLock.isHeld) wakeLock.release()
        running = null
        session.isActive = false
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        handler.removeCallbacks(expire)
        if (running === this) {
            command("unavailable")
            running = null
        }
        if (wakeLock.isHeld) wakeLock.release()
        unregisterReceiver(noisy)
        session.release()
        super.onDestroy()
    }
}
