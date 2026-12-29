package me.linwan.my_synology_app

import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.os.Build
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.ByteArrayOutputStream
import kotlin.math.roundToInt

object CinemaFrames {
    private const val MAX_EDGE = 720
    private const val MAX_BYTES = 512000

    fun attach(flutterEngine: FlutterEngine) {
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(
            messenger, "me.linwan.synology/cinemaFrames", StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()
        ).setMethodCallHandler { call, result ->
            if (call.method != "extract") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val bytes = try {
                val port = requireNotNull(call.argument<Int>("port"))
                val key = requireNotNull(call.argument<String>("key"))
                require(port in 1..65535 && key.matches(Regex("[A-Za-z0-9_-]{32}")))
                extract(port, key)
            } catch (_: Exception) {
                null
            } catch (_: OutOfMemoryError) {
                null
            }
            if (bytes == null) result.error("unavailable", null, null) else result.success(bytes)
        }
    }

    private fun extract(port: Int, key: String): ByteArray? {
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(
                "http://127.0.0.1:$port/media", mapOf("X-Playback-Key" to key)
            )
            val durationMs = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                ?.toLongOrNull() ?: 0L
            // Prefer an early sync frame over a black opening or a long seek.
            val timeUs = if (durationMs > 0) durationMs.coerceAtMost(300_000L) * 100L else -1L
            val option = MediaMetadataRetriever.OPTION_CLOSEST_SYNC
            val bitmap = if (Build.VERSION.SDK_INT >= 27) {
                retriever.getScaledFrameAtTime(timeUs, option, MAX_EDGE, MAX_EDGE)
            } else {
                retriever.getFrameAtTime(timeUs, option)
            } ?: return null
            try {
                return encode(bitmap)
            } finally {
                bitmap.recycle()
            }
        } finally {
            retriever.release()
        }
    }

    private fun encode(frame: Bitmap): ByteArray? {
        val scale = MAX_EDGE.toDouble() / maxOf(frame.width, frame.height)
        val image = if (scale >= 1.0) frame else Bitmap.createScaledBitmap(
            frame, (frame.width * scale).roundToInt().coerceAtLeast(1),
            (frame.height * scale).roundToInt().coerceAtLeast(1), true
        )
        try {
            val output = ByteArrayOutputStream()
            for (quality in intArrayOf(85, 65)) {
                output.reset()
                if (image.compress(Bitmap.CompressFormat.JPEG, quality, output) &&
                    output.size() in 1..MAX_BYTES
                ) return output.toByteArray()
            }
            return null
        } finally {
            if (image !== frame) image.recycle()
        }
    }
}
