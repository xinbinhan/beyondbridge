package com.beyondbridge.remote.ui.session

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.*
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.beyondbridge.remote.input.AccessoryKeyAction
import com.beyondbridge.remote.input.AccessoryKeyController
import com.beyondbridge.remote.input.ComputerKeyboardModifiers
import com.beyondbridge.remote.input.SoftKeyboardHeldModifiers
import com.beyondbridge.remote.input.WindowsScancodeMap

@Composable
internal fun ComputerKeyboardPanel(
  controller: AccessoryKeyController,
  heldModifiers: SoftKeyboardHeldModifiers,
  isMacOsHost: Boolean,
  onUseSystemKeyboard: () -> Unit,
  onDismiss: () -> Unit,
  canPanUp: Boolean = false,
  canPanDown: Boolean = false,
  onManualPanUp: () -> Unit = {},
  onManualPanDown: () -> Unit = {},
  modifier: Modifier = Modifier,
  contentInsets: WindowInsets = WindowInsets.safeDrawing,
) {
  val modifiers = remember(controller) { ComputerKeyboardModifiers(controller) }
  var modifierRevision by remember { mutableIntStateOf(0) }
  var tab by remember { mutableIntStateOf(0) }
  var expandedHeight by remember { mutableStateOf(false) }
  DisposableEffect(controller) {
    onDispose {
      modifiers.release()
      controller.releaseAll()
    }
  }
  val releaseModifiers = {
    modifiers.release()
    modifierRevision += 1
  }
  val configuration = LocalConfiguration.current
  val compact = configuration.screenWidthDp < 600
  LaunchedEffect(compact) { if (!compact && tab == 1) tab = 0 }
  val rows = remember(tab, isMacOsHost, compact) { computerKeyboardRows(tab == 2, isMacOsHost, compact, tab == 1) }
  // Six rows always remain visible, including in landscape; resizing never changes the desktop.
  val panelHeight = (configuration.screenHeightDp * if (expandedHeight) 0.72f else 0.55f)
    .coerceIn(196f, if (expandedHeight) 520f else 380f).dp
  val headerHeight = if (compact) 93.dp else 58.dp
  val keyHeight = ((panelHeight - headerHeight) / 6f)
    .coerceIn(20.dp, if (expandedHeight) 72.dp else 54.dp)
  val actions: @Composable () -> Unit = {
    ComputerKeyboardActions(
      expanded = expandedHeight,
      onResize = { releaseModifiers(); expandedHeight = !expandedHeight },
      onUseSystemKeyboard = { releaseModifiers(); onUseSystemKeyboard() },
      canPanUp = canPanUp,
      canPanDown = canPanDown,
      onManualPanUp = onManualPanUp,
      onManualPanDown = onManualPanDown,
      onDismiss = onDismiss,
    )
  }
  Surface(
    modifier = modifier.fillMaxWidth(),
    border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant),
    color = MaterialTheme.colorScheme.surface,
  ) {
    // The bottom-docked keyboard uses equal side margins. A horizontal cutout
    // inset applies to the whole window and can create a large empty side strip
    // even when the camera is above the keyboard. Keep only bottom navigation safety.
    Column(
      Modifier.windowInsetsPadding(contentInsets.only(WindowInsetsSides.Bottom))
        .padding(horizontal = 5.dp, vertical = 4.dp),
      verticalArrangement = Arrangement.spacedBy(3.dp),
    ) {
      Row(
        Modifier.fillMaxWidth().height(32.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp),
        verticalAlignment = Alignment.CenterVertically,
      ) {
        KeyboardTab("主键盘", tab == 0) { releaseModifiers(); tab = 0 }
        if (compact) KeyboardTab("功能符号", tab == 1) { releaseModifiers(); tab = 1 }
        KeyboardTab(if (compact) "导航数字" else "导航·小键盘", tab == 2) { releaseModifiers(); tab = 2 }
        Spacer(Modifier.weight(1f))
        if (!compact) actions()
      }
      if (compact) {
        Row(Modifier.fillMaxWidth().height(32.dp), verticalAlignment = Alignment.CenterVertically) {
          Spacer(Modifier.weight(1f))
          actions()
        }
      }
      rows.forEach { row ->
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(3.dp)) {
          row.forEach { item ->
            if (item.code == null) {
              Spacer(Modifier.weight(item.weight).height(keyHeight))
            } else {
              val scancode = requireNotNull(WindowsScancodeMap.fromAndroidKeyCode(item.code))
              val isModifier = WindowsScancodeMap.isModifier(scancode)
              val selected = remember(modifierRevision, item.code, heldModifiers) { modifiers.isSelected(item.code) }
              ImeKeyboardKeyCap(
                label = item.label,
                secondaryLabel = item.shiftLabel,
                action = AccessoryKeyAction.HardwareKey(scancode),
                controller = controller,
                isModifierKey = isModifier,
                modifierHeld = selected,
                modifier = Modifier.weight(item.weight),
                fullKeyboard = true,
                fullKeyboardHeight = keyHeight,
                onTap = if (isModifier) ({ modifiers.toggle(item.code); modifierRevision += 1 }) else null,
                onKeyCompleted = releaseModifiers,
              )
            }
          }
        }
      }
    }
  }
}

@Composable
private fun ComputerKeyboardActions(
  expanded: Boolean,
  onResize: () -> Unit,
  onUseSystemKeyboard: () -> Unit,
  canPanUp: Boolean,
  canPanDown: Boolean,
  onManualPanUp: () -> Unit,
  onManualPanDown: () -> Unit,
  onDismiss: () -> Unit,
) {
  Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
    TextButton(modifier = Modifier.width(36.dp), onClick = onResize, contentPadding = PaddingValues(0.dp)) {
      Text(if (expanded) "缩小" else "放大", fontSize = 11.sp)
    }
    TextButton(modifier = Modifier.width(44.dp), onClick = onUseSystemKeyboard, contentPadding = PaddingValues(0.dp)) { Text("输入法", fontSize = 11.sp) }
    TextButton(modifier = Modifier.width(48.dp), onClick = onManualPanUp, enabled = canPanUp, contentPadding = PaddingValues(0.dp)) { Text("画面▲", fontSize = 11.sp) }
    TextButton(modifier = Modifier.width(48.dp), onClick = onManualPanDown, enabled = canPanDown, contentPadding = PaddingValues(0.dp)) { Text("画面▼", fontSize = 11.sp) }
    TextButton(modifier = Modifier.width(36.dp), onClick = onDismiss, contentPadding = PaddingValues(0.dp)) { Text("收起", fontSize = 11.sp) }
  }
}

@Composable
private fun KeyboardTab(label: String, selected: Boolean, onClick: () -> Unit) {
  Surface(
    onClick = onClick,
    shape = MaterialTheme.shapes.small,
    color = if (selected) MaterialTheme.colorScheme.primaryContainer else MaterialTheme.colorScheme.surfaceVariant,
    border = BorderStroke(1.dp, if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outlineVariant),
  ) {
    Text(label, modifier = Modifier.padding(horizontal = 8.dp, vertical = 6.dp), fontSize = 11.sp, maxLines = 1)
  }
}
