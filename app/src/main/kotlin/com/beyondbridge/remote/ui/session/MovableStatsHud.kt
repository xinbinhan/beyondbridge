package com.beyondbridge.remote.ui.session

import android.content.SharedPreferences
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt

internal val statsHudColors = linkedMapOf(
  "白色" to 0xEFFAFAFA.toInt(), "黑色" to 0xFF151515.toInt(),
  "绿色" to 0xFF58F59A.toInt(), "青色" to 0xFF67E8F9.toInt(),
  "黄色" to 0xFFFFDF70.toInt(), "粉色" to 0xFFFF9ACB.toInt(),
)

internal fun statsHudColor(preferences: SharedPreferences): Color {
  val stored = preferences.getInt("stats_hud_text_color", statsHudColors.values.first())
  return Color(stored.takeIf { it in statsHudColors.values } ?: statsHudColors.values.first())
}

@Composable
internal fun MovableStatsHud(
  preferences: SharedPreferences,
  overlayRegistry: OverlayBoundsRegistry,
  modifier: Modifier = Modifier,
  content: @Composable () -> Unit,
) {
  var fractionX by remember { mutableFloatStateOf(preferences.getFloat("stats_hud_x", 0f).hudFraction()) }
  var fractionY by remember { mutableFloatStateOf(preferences.getFloat("stats_hud_y", 0f).hudFraction()) }
  var hudSize by remember { mutableStateOf(IntSize.Zero) }
  BoxWithConstraints(modifier.fillMaxSize().safeDrawingPadding().padding(8.dp)) {
    val maxX = (constraints.maxWidth - hudSize.width).coerceAtLeast(0).toFloat()
    val maxY = (constraints.maxHeight - hudSize.height).coerceAtLeast(0).toFloat()
    val liveMaxX by rememberUpdatedState(maxX)
    val liveMaxY by rememberUpdatedState(maxY)
    val savePosition = {
      preferences.edit().putFloat("stats_hud_x", fractionX).putFloat("stats_hud_y", fractionY).apply()
      Unit
    }
    Box(
      Modifier.offset { IntOffset((fractionX * maxX).roundToInt(), (fractionY * maxY).roundToInt()) }
        .onSizeChanged { hudSize = it }
        .registerBlockingOverlay(overlayRegistry, "network_hud")
        .pointerInput(Unit) {
          detectDragGesturesAfterLongPress(
            onDragEnd = savePosition,
            onDragCancel = savePosition,
          ) { change, drag ->
            change.consume()
            if (liveMaxX > 0) fractionX = ((fractionX * liveMaxX + drag.x) / liveMaxX).hudFraction()
            if (liveMaxY > 0) fractionY = ((fractionY * liveMaxY + drag.y) / liveMaxY).hudFraction()
          }
        },
    ) { content() }
  }
}

private fun Float.hudFraction(): Float = if (isFinite()) coerceIn(0f, 1f) else 0f
