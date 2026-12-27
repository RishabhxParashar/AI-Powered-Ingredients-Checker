package com.purecheck.purecheck

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Matrix
import android.media.ExifInterface
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Hosts PureCheck's 100% offline native Android computer-vision preprocessor.
 * Enhances low-quality, dim, glare-heavy, or slightly soft packaging photos
 * off the UI thread with zero extra dependencies:
 * - EXIF orientation normalization
 * - Smart upscaling for small/low-res images
 * - Luminance conversion + percentile contrast stretch (handles glare & dark wraps)
 * - Fast 3x3 unsharp-mask sharpening
 * - Optional ROI cropping around the detected ingredient column
 */
class MainActivity : FlutterActivity() {
    private val visionExecutor = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            VISION_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "enhanceForOcr" -> {
                    val path = call.argument<String>("imagePath")
                    if (path.isNullOrBlank()) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    visionExecutor.execute {
                        val outPath = enhanceImageForOcr(path)
                        runOnUiThread { result.success(outPath) }
                    }
                }

                "cropAndEnhanceRegion" -> {
                    val path = call.argument<String>("imagePath")
                    val left = call.argument<Int>("left") ?: 0
                    val top = call.argument<Int>("top") ?: 0
                    val right = call.argument<Int>("right") ?: 0
                    val bottom = call.argument<Int>("bottom") ?: 0
                    if (path.isNullOrBlank() || right <= left || bottom <= top) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    visionExecutor.execute {
                        val outPath = cropAndEnhanceRegion(path, left, top, right, bottom)
                        runOnUiThread { result.success(outPath) }
                    }
                }

                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        visionExecutor.shutdown()
        super.onDestroy()
    }

    private fun decodeUprightBitmap(path: String): Bitmap? {
        val file = File(path)
        if (!file.exists()) return null

        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null

        // Downsample huge photos (> 2200px) so RAM stays low on budget devices.
        var sampleSize = 1
        val maxOrig = max(bounds.outWidth, bounds.outHeight)
        while (maxOrig / sampleSize > 2200) {
            sampleSize *= 2
        }

        val decodeOpts = BitmapFactory.Options().apply {
            inSampleSize = sampleSize
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        val raw = BitmapFactory.decodeFile(path, decodeOpts) ?: return null

        val rotation = readExifRotationDegrees(path)
        if (rotation == 0f) return raw

        val matrix = Matrix().apply { postRotate(rotation) }
        val rotated = Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, matrix, true)
        if (rotated != raw) raw.recycle()
        return rotated
    }

    private fun readExifRotationDegrees(path: String): Float {
        return try {
            val exif = ExifInterface(path)
            when (exif.getAttributeInt(
                ExifInterface.TAG_ORIENTATION,
                ExifInterface.ORIENTATION_NORMAL,
            )) {
                ExifInterface.ORIENTATION_ROTATE_90 -> 90f
                ExifInterface.ORIENTATION_ROTATE_180 -> 180f
                ExifInterface.ORIENTATION_ROTATE_270 -> 270f
                else -> 0f
            }
        } catch (_: Exception) {
            0f
        }
    }

    private fun upscaleIfSmall(bitmap: Bitmap, minShortEdge: Int = 1150, maxLongEdge: Int = 2400): Bitmap {
        val shortEdge = min(bitmap.width, bitmap.height)
        val longEdge = max(bitmap.width, bitmap.height)
        if (shortEdge >= minShortEdge || longEdge >= maxLongEdge) return bitmap

        val scale = min(
            minShortEdge.toFloat() / shortEdge.toFloat(),
            maxLongEdge.toFloat() / longEdge.toFloat(),
        ).coerceIn(1.0f, 2.2f)

        if (scale <= 1.05f) return bitmap

        val newW = (bitmap.width * scale).roundToInt()
        val newH = (bitmap.height * scale).roundToInt()
        val scaled = Bitmap.createScaledBitmap(bitmap, newW, newH, true)
        if (scaled != bitmap) bitmap.recycle()
        return scaled
    }

    private fun enhanceImageForOcr(sourcePath: String): String? {
        var bitmap: Bitmap? = null
        var enhanced: Bitmap? = null
        return try {
            bitmap = decodeUprightBitmap(sourcePath) ?: return null
            bitmap = upscaleIfSmall(bitmap)
            enhanced = applyContrastAndSharpen(bitmap)
            saveTempJpeg(enhanced, "ocr_enhanced")
        } catch (_: Throwable) {
            null
        } finally {
            if (enhanced != null && enhanced != bitmap) enhanced.recycle()
            bitmap?.recycle()
        }
    }

    private fun cropAndEnhanceRegion(
        sourcePath: String,
        left: Int,
        top: Int,
        right: Int,
        bottom: Int,
    ): String? {
        var full: Bitmap? = null
        var cropped: Bitmap? = null
        var upscaled: Bitmap? = null
        var enhanced: Bitmap? = null
        return try {
            full = decodeUprightBitmap(sourcePath) ?: return null
            val safeLeft = left.coerceIn(0, full.width - 1)
            val safeTop = top.coerceIn(0, full.height - 1)
            val safeRight = right.coerceIn(safeLeft + 1, full.width)
            val safeBottom = bottom.coerceIn(safeTop + 1, full.height)
            val cropW = safeRight - safeLeft
            val cropH = safeBottom - safeTop
            if (cropW < 24 || cropH < 24) return null

            cropped = Bitmap.createBitmap(full, safeLeft, safeTop, cropW, cropH)
            upscaled = upscaleIfSmall(cropped, minShortEdge = 900, maxLongEdge = 2200)
            enhanced = applyContrastAndSharpen(upscaled)
            saveTempJpeg(enhanced, "ocr_roi")
        } catch (_: Throwable) {
            null
        } finally {
            if (enhanced != null && enhanced != upscaled && enhanced != cropped && enhanced != full) {
                enhanced.recycle()
            }
            if (upscaled != null && upscaled != cropped && upscaled != full) {
                upscaled.recycle()
            }
            if (cropped != null && cropped != full) cropped.recycle()
            full?.recycle()
        }
    }

    /**
     * Converts to luminance, applies percentile contrast stretching (p2..p98)
     * with mild gamma balance for glossy/dim wrappers, then applies a fast
     * unsharp mask to sharpen small printed letters.
     */
    private fun applyContrastAndSharpen(input: Bitmap): Bitmap {
        val w = input.width
        val h = input.height
        val total = w * h
        val pixels = IntArray(total)
        input.getPixels(pixels, 0, w, 0, 0, w, h)

        // Store 8-bit luma in a ByteArray (1 byte/px vs 4 bytes/px) and overwrite
        // `pixels` in-place to cut transient heap usage sharply on large photos.
        val luma = ByteArray(total)
        val hist = IntArray(256)

        for (i in 0 until total) {
            val c = pixels[i]
            val r = (c shr 16) and 0xFF
            val g = (c shr 8) and 0xFF
            val b = c and 0xFF
            val y = ((r * 77 + g * 150 + b * 29) shr 8).coerceIn(0, 255)
            luma[i] = y.toByte()
            hist[y]++
        }

        val lowTarget = (total * 0.02).toInt()
        val highTarget = (total * 0.98).toInt()
        var acc = 0
        var pLow = 0
        for (v in 0..255) {
            acc += hist[v]
            if (acc >= lowTarget) {
                pLow = v
                break
            }
        }
        acc = 0
        var pHigh = 255
        for (v in 255 downTo 0) {
            acc += hist[v]
            if (acc >= (total - highTarget)) {
                pHigh = v
                break
            }
        }
        val range = max(16, pHigh - pLow).toFloat()

        // Stretch contrast in-place inside `luma`.
        for (i in 0 until total) {
            val v = luma[i].toInt() and 0xFF
            val norm = ((v - pLow) / range).coerceIn(0f, 1f)
            luma[i] = (norm * 255f).roundToInt().coerceIn(0, 255).toByte()
        }

        for (y in 0 until h) {
            val rowOffset = y * w
            val prevRow = max(0, y - 1) * w
            val nextRow = min(h - 1, y + 1) * w
            for (x in 0 until w) {
                val idx = rowOffset + x
                val px = max(0, x - 1)
                val nx = min(w - 1, x + 1)

                val sum =
                    (luma[prevRow + px].toInt() and 0xFF) +
                    (luma[prevRow + x].toInt() and 0xFF) +
                    (luma[prevRow + nx].toInt() and 0xFF) +
                    (luma[rowOffset + px].toInt() and 0xFF) +
                    (luma[idx].toInt() and 0xFF) +
                    (luma[rowOffset + nx].toInt() and 0xFF) +
                    (luma[nextRow + px].toInt() and 0xFF) +
                    (luma[nextRow + x].toInt() and 0xFF) +
                    (luma[nextRow + nx].toInt() and 0xFF)
                val avg = sum / 9
                val center = luma[idx].toInt() and 0xFF
                val sharpened = (center + ((center - avg) * 0.7f)).roundToInt().coerceIn(0, 255)
                pixels[idx] = Color.rgb(sharpened, sharpened, sharpened)
            }
        }

        val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        out.setPixels(pixels, 0, w, 0, 0, w, h)
        return out
    }

    private fun saveTempJpeg(bitmap: Bitmap, prefix: String): String {
        pruneStaleTempOcrFiles()
        val outFile = File.createTempFile(prefix, ".jpg", cacheDir)
        FileOutputStream(outFile).use { stream ->
            bitmap.compress(Bitmap.CompressFormat.JPEG, 95, stream)
            stream.flush()
        }
        return outFile.absolutePath
    }

    private fun pruneStaleTempOcrFiles(maxAgeMs: Long = 10 * 60 * 1000L) {
        val cutoff = System.currentTimeMillis() - maxAgeMs
        cacheDir.listFiles { file ->
            file.isFile &&
                file.name.endsWith(".jpg") &&
                (file.name.startsWith("ocr_enhanced") || file.name.startsWith("ocr_roi")) &&
                file.lastModified() < cutoff
        }?.forEach { stale ->
            stale.delete()
        }
    }

    companion object {
        private const val VISION_CHANNEL = "purecheck/vision"
    }
}
