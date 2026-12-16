package com.beyondbridge.remote.model

import android.content.Context
import android.hardware.display.DisplayManager
import android.os.Build
import android.util.DisplayMetrics
import android.view.Display
import android.view.WindowManager
import kotlin.math.roundToInt

/**
 * Resolves the active Android device's true landscape native pixel resolution and builds
 * adaptive resolution presets (native, proportional scaled-down variants, and standard desktop sizes).
 */
object DeviceDisplayResolver {
  const val FALLBACK_WIDTH = 1920
  const val FALLBACK_HEIGHT = 1080
  const val MIN_STREAM_WIDTH = 640
  const val MAX_STREAM_WIDTH = 3840
  const val MIN_STREAM_HEIGHT = 480
  const val MAX_STREAM_HEIGHT = 2400

  private val PROPORTIONAL_SCALE_PERCENTAGES = listOf(75, 60, 50)

  private val STANDARD_PRESETS: List<ResolutionPreset> = listOf(
    ResolutionPreset("4K 3840×2160", "标准 4K (3840×2160)", 3840, 2160),
    ResolutionPreset("2K 2560×1440", "标准 2K (2560×1440)", 2560, 1440),
    ResolutionPreset("16:10 1920×1200", "标准 16:10 (1920×1200)", 1920, 1200),
    ResolutionPreset("1080p 1920×1080", "标准 1080p (1920×1080)", 1920, 1080),
    ResolutionPreset("720p 1280×720", "标准 720p (1280×720)", 1280, 720),
  )

  data class ResolutionPreset(
    val chipLabel: String,
    val editorLabel: String,
    val width: Int,
    val height: Int,
  )

  // Physical-screen mirroring cannot reflow the host desktop; only virtual desktops can.
  fun adaptsToViewer(profile: ConnectionProfile): Boolean =
    profile.sessionProtocol == SessionProtocol.RDP || profile.isMacOsHost || profile.useVirtualDisplay

  fun viewerDimensions(profile: ConnectionProfile, viewportWidth: Int, viewportHeight: Int,
    extendDisplay: Boolean = false): Pair<Int, Int> =
    if (!extendDisplay && adaptsToViewer(profile) && viewportWidth > 0 && viewportHeight > 0) {
      fitStreamToViewport(profile.width, profile.height, viewportWidth, viewportHeight)
    } else profile.width to profile.height

  fun detectLandscapeResolution(context: Context): Pair<Int, Int> {
    val raw = queryPhysicalOrWindowSize(context)
    return normalizeLandscapeNativeSize(raw.first, raw.second)
  }

  fun normalizeLandscapeNativeSize(rawWidth: Int, rawHeight: Int): Pair<Int, Int> {
    if (rawWidth <= 0 || rawHeight <= 0) {
      return FALLBACK_WIDTH to FALLBACK_HEIGHT
    }
    var w = maxOf(rawWidth, rawHeight).toDouble()
    var h = minOf(rawWidth, rawHeight).toDouble()
    if (w > MAX_STREAM_WIDTH || h > MAX_STREAM_HEIGHT) {
      val shrink = minOf(MAX_STREAM_WIDTH.toDouble() / w, MAX_STREAM_HEIGHT.toDouble() / h)
      w *= shrink
      h *= shrink
    }
    val alignedW = alignEven(w.roundToInt()).coerceIn(MIN_STREAM_WIDTH, MAX_STREAM_WIDTH)
    val alignedH = alignEven(h.roundToInt()).coerceIn(MIN_STREAM_HEIGHT, MAX_STREAM_HEIGHT)
    return alignedW to alignedH
  }

  fun orientedDimensions(width: Int, height: Int, portrait: Boolean): Pair<Int, Int> {
    if (width <= 0 || height <= 0) {
      return if (portrait) FALLBACK_HEIGHT to FALLBACK_WIDTH else FALLBACK_WIDTH to FALLBACK_HEIGHT
    }
    val shortSide = minOf(width, height)
    val longSide = maxOf(width, height)
    return if (portrait) shortSide to longSide else longSide to shortSide
  }

  fun normalizeStreamDimensions(
    width: Int,
    height: Int,
    extendDisplay: Boolean = false,
  ): Pair<Int, Int> {
    if (extendDisplay) {
      val ew = alignEven(width.coerceIn(480, MAX_EXTEND_SIDE)).coerceAtLeast(480)
      var eh = alignEven(height.coerceIn(480, MAX_EXTEND_SIDE)).coerceAtLeast(480)
      if (ew.toLong() * eh > MAX_EXTEND_PIXELS) {
        eh = alignEven((MAX_EXTEND_PIXELS / ew).toInt()).coerceIn(480, MAX_EXTEND_SIDE)
      }
      return ew to eh
    }
    val isPortrait = height > width && width <= MAX_STREAM_HEIGHT
    val minW = if (isPortrait) MIN_STREAM_HEIGHT else MIN_STREAM_WIDTH
    val maxW = if (isPortrait) MAX_STREAM_HEIGHT else MAX_STREAM_WIDTH
    val minH = if (isPortrait) MIN_STREAM_WIDTH else MIN_STREAM_HEIGHT
    val maxH = if (isPortrait) MAX_STREAM_WIDTH else MAX_STREAM_HEIGHT
    val safeW = alignEven(width.coerceIn(minW, maxW)).coerceAtLeast(minW)
    var safeH = alignEven(height.coerceIn(minH, maxH)).coerceAtLeast(minH)
    if (isPortrait && safeW.toLong() * safeH > MAX_EXTEND_PIXELS) {
      safeH = alignEven((MAX_EXTEND_PIXELS / safeW).toInt()).coerceIn(minH, maxH)
    }
    return safeW to safeH
  }

  /** Keep the live viewer's aspect ratio, with the chosen preset acting as a pixel budget. */
  fun fitStreamToViewport(requestedWidth: Int, requestedHeight: Int, viewportWidth: Int, viewportHeight: Int): Pair<Int, Int> {
    val vw = viewportWidth.coerceAtLeast(1).toDouble()
    val vh = viewportHeight.coerceAtLeast(1).toDouble()
    val portrait = vh > vw
    val maxW = if (portrait) MAX_STREAM_HEIGHT else MAX_STREAM_WIDTH
    val maxH = if (portrait) MAX_STREAM_WIDTH else MAX_STREAM_HEIGHT
    val minW = if (portrait) MIN_STREAM_HEIGHT else MIN_STREAM_WIDTH
    val minH = if (portrait) MIN_STREAM_WIDTH else MIN_STREAM_HEIGHT
    val budget = if (requestedWidth > 0 && requestedHeight > 0) requestedWidth.toDouble() * requestedHeight else vw * vh
    val cap = minOf(1.0, kotlin.math.sqrt(budget / (vw * vh)), maxW / vw, maxH / vh)
    val scale = maxOf(cap, minW / vw, minH / vh)
    return normalizeStreamDimensions((vw * scale).toInt(), (vh * scale).toInt())
  }

  fun buildResolutionPresets(
    context: Context,
    portrait: Boolean = false,
  ): List<ResolutionPreset> {
    val (nativeW, nativeH) = detectLandscapeResolution(context)
    return buildResolutionPresets(nativeW, nativeH, portrait = portrait)
  }

  fun buildResolutionPresets(
    nativeWidth: Int,
    nativeHeight: Int,
    portrait: Boolean = false,
  ): List<ResolutionPreset> {
    val (nw, nh) = normalizeLandscapeNativeSize(nativeWidth, nativeHeight)
    val out = mutableListOf<ResolutionPreset>()
    val seen = LinkedHashSet<Pair<Int, Int>>()

    fun appendUnique(chipPrefix: String, editorPrefix: String, rawW: Int, rawH: Int) {
      val (w, h) = orientedDimensions(rawW, rawH, portrait)
      if (seen.add(w to h)) {
        out.add(
          ResolutionPreset(
            chipLabel = "$chipPrefix ${w}×${h}",
            editorLabel = "$editorPrefix (${w}×${h})",
            width = w,
            height = h,
          )
        )
      }
    }

    appendUnique("原生", "本机原生", nw, nh)

    for (pct in PROPORTIONAL_SCALE_PERCENTAGES) {
      val sw = alignEven((nw * (pct / 100.0)).roundToInt())
      val sh = alignEven((nh * (pct / 100.0)).roundToInt())
      if (sw in MIN_STREAM_WIDTH..MAX_STREAM_WIDTH && sh in MIN_STREAM_HEIGHT..MAX_STREAM_HEIGHT) {
        appendUnique("$pct%", "原生等比 $pct%", sw, sh)
      }
    }

    for (std in STANDARD_PRESETS) {
      appendUnique(
        chipPrefix = std.chipLabel.substringBefore(' '),
        editorPrefix = std.editorLabel.substringBefore(" ("),
        rawW = std.width,
        rawH = std.height,
      )
    }

    return out
  }

  private fun alignEven(value: Int): Int = value and 1.inv()

  const val MAX_EXTEND_SIDE = 3840
  const val MAX_EXTEND_PIXELS = 3840L * 2400L

  fun normalizeExtendSize(rawWidth: Int, rawHeight: Int, orientation: String): Pair<Int, Int> {
    val validW = if (rawWidth > 0) rawWidth else FALLBACK_WIDTH
    val validH = if (rawHeight > 0) rawHeight else FALLBACK_HEIGHT
    val longEdge = maxOf(validW, validH).toDouble()
    val shortEdge = minOf(validW, validH).toDouble()
    var w = if (orientation.equals("portrait", ignoreCase = true)) shortEdge else longEdge
    var h = if (orientation.equals("portrait", ignoreCase = true)) longEdge else shortEdge
    if (w > MAX_EXTEND_SIDE || h > MAX_EXTEND_SIDE) {
      val shrink = minOf(MAX_EXTEND_SIDE.toDouble() / w, MAX_EXTEND_SIDE.toDouble() / h)
      w *= shrink
      h *= shrink
    }
    if (w * h > MAX_EXTEND_PIXELS.toDouble()) {
      val shrink = kotlin.math.sqrt(MAX_EXTEND_PIXELS.toDouble() / (w * h))
      w *= shrink
      h *= shrink
    }
    var alignedW = alignEven(w.toInt()).coerceIn(480, MAX_EXTEND_SIDE)
    var alignedH = alignEven(h.toInt()).coerceIn(480, MAX_EXTEND_SIDE)
    if (alignedW.toLong() * alignedH > MAX_EXTEND_PIXELS) {
      alignedH = alignEven((MAX_EXTEND_PIXELS / alignedW.coerceAtLeast(480)).toInt()).coerceIn(480, MAX_EXTEND_SIDE)
    }
    return alignedW to alignedH
  }

  fun resolveExtendNativeSize(
    context: Context,
    orientation: String,
    adaptiveCutout: Boolean,
  ): Pair<Int, Int> {
    val raw = queryPhysicalOrWindowSize(context)
    var w = raw.first
    var h = raw.second
    if (adaptiveCutout && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
      val wm = context.getSystemService(WindowManager::class.java)
      val metrics = wm?.maximumWindowMetrics
      val cutout = metrics?.windowInsets?.displayCutout
      val bounds = metrics?.bounds
      if (cutout != null && bounds != null && bounds.width() > 0 && bounds.height() > 0) {
        val safeW = bounds.width() - (cutout.safeInsetLeft + cutout.safeInsetRight)
        val safeH = bounds.height() - (cutout.safeInsetTop + cutout.safeInsetBottom)
        if (safeW >= 480 && safeH >= 480) {
          w = safeW
          h = safeH
        }
      }
    }
    return normalizeExtendSize(w, h, orientation)
  }

  fun parseExtendPlacementCode(raw: String?): Int = when (raw?.trim()?.lowercase()) {
    "left" -> 1
    "top" -> 2
    "bottom" -> 3
    else -> 0
  }

  fun formatExtendPlacementName(code: Int): String = when (code) {
    1 -> "left"
    2 -> "top"
    3 -> "bottom"
    else -> "right"
  }

  private fun queryPhysicalOrWindowSize(context: Context): Pair<Int, Int> {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
      // A foldable's current app window can differ from DEFAULT_DISPLAY's physical mode.
      val wm = context.getSystemService(WindowManager::class.java)
      val currentBounds = runCatching { wm?.currentWindowMetrics?.bounds }.getOrNull()
      if (currentBounds != null && currentBounds.width() > 0 && currentBounds.height() > 0) {
        return currentBounds.width() to currentBounds.height()
      }
      val dm = context.getSystemService(DisplayManager::class.java)
      val mode = dm?.getDisplay(Display.DEFAULT_DISPLAY)?.mode
      if (mode != null && mode.physicalWidth > 0 && mode.physicalHeight > 0) {
        return mode.physicalWidth to mode.physicalHeight
      }
      val bounds = wm?.maximumWindowMetrics?.bounds
      if (bounds != null && bounds.width() > 0 && bounds.height() > 0) {
        return bounds.width() to bounds.height()
      }
    }
    @Suppress("DEPRECATION")
    val wm = context.getSystemService(Context.WINDOW_SERVICE) as? WindowManager
    @Suppress("DEPRECATION")
    val display = wm?.defaultDisplay
    if (display != null) {
      val metrics = DisplayMetrics()
      @Suppress("DEPRECATION")
      display.getRealMetrics(metrics)
      if (metrics.widthPixels > 0 && metrics.heightPixels > 0) {
        return metrics.widthPixels to metrics.heightPixels
      }
    }
    val resMetrics = context.resources.displayMetrics
    if (resMetrics.widthPixels > 0 && resMetrics.heightPixels > 0) {
      return resMetrics.widthPixels to resMetrics.heightPixels
    }
    return FALLBACK_WIDTH to FALLBACK_HEIGHT
  }
}
