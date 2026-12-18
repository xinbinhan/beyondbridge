package com.beyondbridge.remote.ui.session

import android.graphics.BitmapFactory
import android.util.Base64
import androidx.compose.foundation.Image
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.beyondbridge.remote.rdp.ScreenPickerState

@Composable
internal fun MacScreenPickerDialog(
  state: ScreenPickerState,
  onDismiss: () -> Unit,
  onRefresh: () -> Unit,
  onSelect: (Long, String) -> Unit,
  onNext: () -> Unit,
) {
  val configuration = LocalConfiguration.current
  val compact = configuration.screenHeightDp < 480
  Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
    Surface(
      modifier = Modifier.testTag("screen-picker-content")
        .widthIn(max = minOf(760f, configuration.screenWidthDp * 0.94f).dp).fillMaxWidth()
        .heightIn(max = (configuration.screenHeightDp * if (compact) 0.94f else 0.85f).dp),
      shape = RoundedCornerShape(20.dp), color = MaterialTheme.colorScheme.surface,
    ) {
      Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
          Text("选择屏幕 / 桌面", modifier = Modifier.weight(1f), style = MaterialTheme.typography.titleMedium)
          TextButton(onClick = onRefresh, enabled = !state.loading && !state.selecting) { Text("刷新") }
          TextButton(onClick = onDismiss) { Text("关闭") }
        }
        if (state.loading || state.selecting) {
          Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp)
            Text(if (state.selecting) "正在切换…" else "正在读取预览…", style = MaterialTheme.typography.bodySmall)
          }
        }
        state.error?.let { Text(it, color = MaterialTheme.colorScheme.error, style = MaterialTheme.typography.bodySmall, maxLines = 2) }
        if (!state.loading && state.groups.isEmpty() && state.error == null) {
          Text("没有可选择的屏幕，请刷新或确认 Mac 已登录桌面。", style = MaterialTheme.typography.bodySmall)
        }
        LazyVerticalGrid(
          columns = GridCells.Adaptive(132.dp), modifier = Modifier.testTag("screen-picker-grid").weight(1f, fill = false).fillMaxWidth(),
          horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
          state.groups.forEach { group ->
            item(key = "display-${group.id}", span = { GridItemSpan(maxLineSpan) }) {
              Column(Modifier.padding(top = 6.dp)) {
                Text(group.title, style = MaterialTheme.typography.titleSmall)
                if (!group.isVirtual) Text("保持屏幕原有比例", style = MaterialTheme.typography.labelSmall,
                  color = MaterialTheme.colorScheme.onSurfaceVariant)
              }
            }
            items(group.items, key = { "${group.id}:${it.id}" }) { item ->
              val bitmap = remember(item.thumbnail) {
                item.thumbnail?.let { encoded -> runCatching {
                  val bytes = Base64.decode(encoded, Base64.DEFAULT)
                  val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                  BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
                  if (bounds.outWidth !in 1..512 || bounds.outHeight !in 1..512) null
                  else BitmapFactory.decodeByteArray(bytes, 0, bytes.size)?.asImageBitmap()
                }.getOrNull() }
              }
              Surface(
                onClick = { onSelect(group.id, item.id) }, enabled = !state.selecting && !item.isCurrent,
                shape = RoundedCornerShape(12.dp),
                color = MaterialTheme.colorScheme.surfaceVariant,
                border = BorderStroke(if (item.isCurrent) 2.dp else 1.dp,
                  if (item.isCurrent) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outlineVariant),
              ) {
                Column(Modifier.padding(8.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                  Box(Modifier.fillMaxWidth().height(if (compact) 56.dp else 94.dp), contentAlignment = Alignment.Center) {
                    if (bitmap != null) Image(bitmap, contentDescription = "${group.title} ${item.title}预览",
                      contentScale = ContentScale.Fit, modifier = Modifier.fillMaxSize())
                    else Text("暂无预览", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                  }
                  Text(item.title + if (item.isCurrent) " · 当前" else "", style = MaterialTheme.typography.bodyMedium)
                  Text(if (item.isCurrent) "正在显示" else if (bitmap == null) "点击即可切换" else if (item.previewState == "live") "当前预览" else "最近预览",
                    style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
              }
            }
          }
        }
        Text(if (compact) "未预览的桌面也可按名称选择" else "非当前桌面显示最近预览；未获取过的桌面可直接按名称选择。", style = MaterialTheme.typography.labelSmall,
          color = MaterialTheme.colorScheme.onSurfaceVariant)
        TextButton(onClick = onNext, enabled = !state.selecting, modifier = Modifier.align(Alignment.End)) {
          Text("下一桌面（兼容旧版）")
        }
      }
    }
  }
}
