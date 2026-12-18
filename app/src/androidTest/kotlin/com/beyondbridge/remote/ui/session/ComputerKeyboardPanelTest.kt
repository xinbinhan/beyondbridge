package com.beyondbridge.remote.ui.session

import android.content.res.Configuration
import android.graphics.Bitmap
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.unit.dp
import androidx.test.platform.app.InstrumentationRegistry
import com.beyondbridge.remote.input.AccessoryKeyController
import com.beyondbridge.remote.input.SoftKeyboardHeldModifiers
import com.beyondbridge.remote.ui.theme.AppThemeMode
import com.beyondbridge.remote.ui.theme.BeyondBridgeRemoteTheme
import java.io.File
import kotlin.math.roundToInt
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

class ComputerKeyboardPanelTest {
  @get:Rule val rule = createComposeRule()

  @Test fun phonePortrait() = render(360, 760, false, "phone-portrait")
  @Test fun phoneLandscape() = render(760, 360, false, "phone-landscape")
  @Test fun foldableMac() = render(820, 730, true, "foldable-mac")
  @Test fun controlButtonRequiresLongPressToMove() = verifyFloatingButton(FloatingSessionButton.CONTROL)
  @Test fun keyboardButtonRequiresLongPressToMove() = verifyFloatingButton(FloatingSessionButton.KEYBOARD)
  @Test fun browserBackButtonRequiresLongPressToMove() = verifyFloatingButton(FloatingSessionButton.BACK)
  @Test fun browserForwardButtonRequiresLongPressToMove() = verifyFloatingButton(FloatingSessionButton.FORWARD)

  @Test fun screenPickerShowsOnlyAdaptedDesktopsAndSelectsExactSpace() {
    var landscape by mutableStateOf(false)
    val selected = mutableListOf<Pair<Long, String>>()
    val state = com.beyondbridge.remote.rdp.ScreenPickerState(groups = listOf(
      com.beyondbridge.remote.rdp.ScreenPickerGroup(25, "内置显示器", listOf(
        com.beyondbridge.remote.rdp.ScreenPickerItem("10", "内置屏桌面", "desktop", false),
      )),
      com.beyondbridge.remote.rdp.ScreenPickerGroup(88, "外接显示器 1", listOf(
        com.beyondbridge.remote.rdp.ScreenPickerItem("20", "外接屏桌面", "desktop", false),
      )),
      com.beyondbridge.remote.rdp.ScreenPickerGroup(99, "手机适配桌面", listOf(
        com.beyondbridge.remote.rdp.ScreenPickerItem("1", "桌面 1", "desktop", true),
        com.beyondbridge.remote.rdp.ScreenPickerItem("2", "桌面 2", "desktop", false),
        com.beyondbridge.remote.rdp.ScreenPickerItem("40", "全屏应用 1", "fullscreen", false),
      ), isVirtual = true),
    ))
    rule.setContent {
      val config = Configuration(LocalConfiguration.current).apply {
        screenWidthDp = if (landscape) 760 else 360
        screenHeightDp = if (landscape) 360 else 760
      }
      CompositionLocalProvider(LocalConfiguration provides config) {
        BeyondBridgeRemoteTheme(themeMode = AppThemeMode.DARK) {
          MacScreenPickerDialog(state, onDismiss = {}, onRefresh = {}, onSelect = { display, space -> selected.add(display to space) }, onNext = {})
        }
      }
    }
    rule.onNodeWithText("桌面 1 · 当前").assertIsDisplayed()
    for (hidden in listOf("内置显示器", "外接显示器 1", "手机适配桌面", "内置屏桌面", "外接屏桌面")) {
      rule.onNodeWithText(hidden).assertDoesNotExist()
    }
    rule.onNodeWithText("桌面 2").performClick()
    rule.runOnIdle { assertEquals(listOf(99L to "2"), selected) }
    fun savePicker(name: String) {
      val dir = File(InstrumentationRegistry.getInstrumentation().targetContext.getExternalFilesDir(null), "keyboard-previews").apply { mkdirs() }
      val bmp = rule.onNodeWithTag("screen-picker-content").captureToImage().asAndroidBitmap()
      val density = InstrumentationRegistry.getInstrumentation().targetContext.resources.displayMetrics.density
      val maxWidth = (if (landscape) 760 else 360) * 0.94f * density
      val maxHeight = (if (landscape) 360 * 0.94f else 760 * 0.85f) * density
      assertTrue("picker exceeds window width", bmp.width <= maxWidth + 2)
      assertTrue("picker exceeds window height", bmp.height <= maxHeight + 2)
      File(dir, name).outputStream().use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }
    savePicker("screen-picker-portrait.png")
    rule.runOnIdle { landscape = true }
    rule.onNodeWithTag("screen-picker-grid").performScrollToIndex(2)
    rule.onNodeWithText("全屏应用 1").performClick()
    rule.runOnIdle { assertEquals(99L to "40", selected.last()) }
    rule.onNodeWithText("刷新").assertIsDisplayed()
    rule.onNodeWithText("关闭").assertIsDisplayed()
    savePicker("screen-picker-landscape.png")
  }

  @Test fun translucentButtonsKeepCircularHaloOnWhiteBackground() {
    val context = InstrumentationRegistry.getInstrumentation().targetContext
    val prefs = context.getSharedPreferences("white-orbs-test", android.content.Context.MODE_PRIVATE)
    prefs.edit().clear().commit()
    var opacity by mutableFloatStateOf(1f)
    rule.setContent {
      BeyondBridgeRemoteTheme(themeMode = AppThemeMode.LIGHT) {
        Box(Modifier.requiredSize(360.dp, 760.dp).background(Color.White).testTag("preview")) {
          DraggableSessionFloatingButtons(
            isConnected = true, keyboardActive = false, viewOnly = false,
            buttonOpacity = opacity, overlayRegistry = remember { OverlayBoundsRegistry() },
            onOpenPanel = { _, _ -> }, onToggleKeyboard = {}, buttonPreferences = prefs,
          )
        }
      }
    }
    for (alpha in listOf(1f, 0.5f, 0.2f)) {
      rule.runOnIdle { opacity = alpha }
      rule.waitForIdle()
      val root = rule.onNodeWithTag("preview").fetchSemanticsNode().boundsInRoot
      val bitmap = rule.onNodeWithTag("preview").captureToImage().asAndroidBitmap()
      for (label in listOf("远程设置", "键盘", "浏览器后退", "浏览器前进")) {
        val bounds = rule.onNodeWithContentDescription(label).fetchSemanticsNode().boundsInRoot
        val left = (bounds.left - root.left).roundToInt()
        val top = (bounds.top - root.top).roundToInt()
        val middle = (bounds.center.y - root.top).roundToInt()
        // The circular halo extends beyond the 42dp hit area. An offscreen
        // alpha layer clips this pixel to white and produces flat edges.
        val halo = android.graphics.Color.red(bitmap.getPixel(left - 2, middle))
        assertTrue("$label halo clipped at opacity $alpha: $halo", halo < 254)
        val corner = android.graphics.Color.red(bitmap.getPixel(left + 1, top + 1))
        assertTrue("$label has a rectangular corner at opacity $alpha: $corner", corner >= 254)
      }
      save("floating-buttons-white-${(alpha * 100).roundToInt()}")
    }
    prefs.edit().clear().commit()
  }

  @Test fun navigationButtonsToggleMovePersistAndFitPhoneLandscape() {
    val context = InstrumentationRegistry.getInstrumentation().targetContext
    val prefs = context.getSharedPreferences("navigation-orbs-test", android.content.Context.MODE_PRIVATE)
    prefs.edit().clear().commit()
    var show by mutableStateOf(true)
    var viewOnly by mutableStateOf(false)
    var connected by mutableStateOf(true)
    var mounted by mutableStateOf(true)
    var landscape by mutableStateOf(false)
    val clicks = mutableListOf<Boolean>()
    rule.setContent {
      BeyondBridgeRemoteTheme(themeMode = AppThemeMode.DARK) {
        Box(Modifier.requiredSize(if (landscape) 760.dp else 360.dp, if (landscape) 360.dp else 760.dp).background(Color.Black).testTag("preview")) {
          if (mounted) DraggableSessionFloatingButtons(
            isConnected = connected, keyboardActive = false, viewOnly = viewOnly,
            showBrowserNavigation = show, overlayRegistry = remember { OverlayBoundsRegistry() },
            onOpenPanel = { _, _ -> }, onToggleKeyboard = {}, onBrowserNavigate = { clicks.add(it) },
            buttonPreferences = prefs,
          )
        }
      }
    }
    val labels = listOf("远程设置", "键盘", "浏览器后退", "浏览器前进")
    fun verifyBounds() {
      val root = rule.onNodeWithTag("preview").fetchSemanticsNode().boundsInRoot
      val boxes = labels.map { rule.onNodeWithContentDescription(it).fetchSemanticsNode().boundsInRoot }
      boxes.forEach { assertTrue(it.left >= root.left && it.top >= root.top && it.right <= root.right && it.bottom <= root.bottom) }
      for (i in boxes.indices) for (j in 0 until i) assertTrue(!boxes[i].overlaps(boxes[j]))
    }
    verifyBounds()
    val boxes = labels.map { rule.onNodeWithContentDescription(it).fetchSemanticsNode().boundsInRoot }
    boxes.forEach { assertEquals(boxes.first().left, it.left, 1f) }
    for (i in 1 until boxes.size) assertTrue(boxes[i].top > boxes[i - 1].bottom)
    save("browser-navigation-portrait")
    rule.onNodeWithContentDescription("浏览器后退").performTouchInput { click() }
    rule.onNodeWithContentDescription("浏览器前进").performTouchInput { click() }
    rule.runOnIdle { assertEquals(listOf(false, true), clicks); connected = false }
    rule.onNodeWithContentDescription("浏览器后退").performTouchInput { click() }
    rule.runOnIdle { assertEquals(2, clicks.size); connected = true; show = false }
    rule.onNodeWithContentDescription("浏览器后退").assertDoesNotExist()
    rule.onNodeWithContentDescription("浏览器前进").assertDoesNotExist()
    rule.onNodeWithContentDescription("键盘").assertIsDisplayed()
    rule.runOnIdle { show = true; viewOnly = true }
    rule.onNodeWithContentDescription("浏览器后退").assertDoesNotExist()
    rule.runOnIdle { viewOnly = false }
    rule.onNodeWithContentDescription("浏览器后退").performTouchInput {
      down(center); advanceEventTime(700)
      moveBy(androidx.compose.ui.geometry.Offset(-120f, -80f)); up()
    }
    rule.runOnIdle {
      assertTrue(prefs.getFloat("floating_browser_back_btn_x_fraction", 1f) < 0.95f)
      assertEquals(2, clicks.size)
    }
    rule.waitForIdle()
    val moved = rule.onNodeWithContentDescription("浏览器后退").fetchSemanticsNode().boundsInRoot
    rule.runOnIdle { mounted = false }
    rule.waitForIdle()
    rule.runOnIdle { mounted = true }
    assertEquals(moved.left, rule.onNodeWithContentDescription("浏览器后退").fetchSemanticsNode().boundsInRoot.left, 1f)
    rule.runOnIdle { landscape = true }
    verifyBounds()
    save("browser-navigation-landscape")
    prefs.edit().clear().commit()
  }

  @Test fun immersiveFileTransferFillsPortraitAndLandscapeWhileHomeKeepsInsets() {
    var portrait by mutableStateOf(false)
    var immersive by mutableStateOf(true)
    rule.setContent {
      val width = if (portrait) 360 else 820
      val height = if (portrait) 760 else 730
      val config = Configuration(LocalConfiguration.current).apply { screenWidthDp = width; screenHeightDp = height }
      CompositionLocalProvider(LocalConfiguration provides config) {
        BeyondBridgeRemoteTheme(themeMode = AppThemeMode.LIGHT) {
          Box(Modifier.requiredSize(width.dp, height.dp).testTag("preview")) {
            FileTransferScreen(
              hostName = "公司-Mac14", tunnelHandle = 0L, onClose = {}, immersive = immersive,
              safeInsets = WindowInsets(top = 72, right = 48, bottom = 24),
            )
          }
        }
      }
    }
    fun verifyFullscreen() {
      val root = rule.onNodeWithTag("preview").fetchSemanticsNode().boundsInRoot
      val page = rule.onNodeWithTag("file-transfer-content", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
      assertEquals(root.left, page.left, 1f)
      assertEquals(root.top, page.top, 1f)
      assertEquals(root.right, page.right, 1f)
      assertEquals(root.bottom, page.bottom, 1f)
      rule.onNodeWithText("返回桌面", useUnmergedTree = true).assertIsDisplayed()
    }
    verifyFullscreen()
    save("file-transfer-landscape-fullscreen")
    rule.runOnIdle { portrait = true }
    verifyFullscreen()
    save("file-transfer-portrait-fullscreen")
    rule.runOnIdle { immersive = false }
    val root = rule.onNodeWithTag("preview").fetchSemanticsNode().boundsInRoot
    val page = rule.onNodeWithTag("file-transfer-content", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
    assertEquals(root.top + 72f, page.top, 1f)
    assertEquals(root.right - 48f, page.right, 1f)
    assertEquals(root.bottom - 24f, page.bottom, 1f)
  }

  @Test fun landscapeKeyboardBackgroundReachesBothEdgesWithCutoutInsets() {
    var leftCutout by mutableStateOf(true)
    val controller = AccessoryKeyController(sendKey = { _, _ -> }, sendText = {}, onHeldModifiersChanged = {})
    rule.setContent {
      val config = Configuration(LocalConfiguration.current).apply { screenWidthDp = 760; screenHeightDp = 360 }
      CompositionLocalProvider(LocalConfiguration provides config) {
        BeyondBridgeRemoteTheme(themeMode = AppThemeMode.DARK) {
          Box(Modifier.requiredSize(760.dp, 360.dp).background(Color.Black).testTag("preview")) {
            ComputerKeyboardPanel(
              controller = controller, heldModifiers = SoftKeyboardHeldModifiers(), isMacOsHost = true,
              onUseSystemKeyboard = {}, onDismiss = {},
              contentInsets = WindowInsets(left = if (leftCutout) 72 else 24, right = if (leftCutout) 24 else 72, bottom = 24),
              modifier = Modifier.align(Alignment.BottomCenter).testTag("edge-keyboard"),
            )
          }
        }
      }
    }
    fun verifyEdges() {
      val screen = rule.onNodeWithTag("preview").fetchSemanticsNode().boundsInRoot
      val panel = rule.onNodeWithTag("edge-keyboard").fetchSemanticsNode().boundsInRoot
      assertEquals(screen.left, panel.left, 1f)
      assertEquals(screen.right, panel.right, 1f)
      assertEquals(screen.bottom, panel.bottom, 1f)
      val bitmap = rule.onNodeWithTag("preview").captureToImage().asAndroidBitmap()
      val middleY = ((panel.center.y - screen.top).toInt()).coerceIn(0, bitmap.height - 1)
      assertTrue("left background must reach screen edge", bitmap.getPixel(1, middleY) != android.graphics.Color.BLACK)
      assertTrue("right background must reach screen edge", bitmap.getPixel(bitmap.width - 2, middleY) != android.graphics.Color.BLACK)
      val first = rule.onNodeWithText("Esc").assertIsDisplayed().fetchSemanticsNode().boundsInRoot
      val last = rule.onNodeWithText("Del").assertIsDisplayed().fetchSemanticsNode().boundsInRoot
      assertTrue("left key must not inherit the window cutout strip", first.left - screen.left < 50f)
      assertEquals(first.left - screen.left, screen.right - last.right, 2f)
      rule.onNodeWithText("Space").assertIsDisplayed()
    }
    verifyEdges()
    save("landscape-cutout-left")
    rule.runOnIdle { leftCutout = false }
    verifyEdges()
    save("landscape-cutout-right")
  }

  private fun verifyFloatingButton(button: FloatingSessionButton) {
    var x by mutableFloatStateOf(10f)
    var y by mutableFloatStateOf(10f)
    var dragging by mutableStateOf(false)
    var clicks = 0
    var dragEnds = 0
    rule.setContent {
      BeyondBridgeRemoteTheme(themeMode = AppThemeMode.DARK) {
        Box(Modifier.requiredSize(360.dp, 760.dp)) {
          DraggableFloatingIconButton(
            buttonId = button, bounds = FloatingButtonBoundsPx(0f, 300f, 0f, 700f),
            targetLeftPx = x, targetTopPx = y, isAnyButtonDragging = dragging,
            glyph = com.beyondbridge.remote.ui.components.MinimalGlyph.CONTROL_PANEL,
            overlayKey = "floating-test", overlayRegistry = remember { OverlayBoundsRegistry() },
            containerColor = Color.DarkGray, iconTint = Color.White, borderColor = Color.Gray,
            onDragStart = { dragging = true },
            onDragTo = { xf, yf -> x = xf * 300f; y = yf * 700f },
            onDragEnd = { dragging = false; dragEnds++ }, onClick = { clicks++ },
            modifier = Modifier.testTag("floating-test"),
          )
        }
      }
    }
    rule.onNodeWithTag("floating-test").performTouchInput { click() }
    rule.runOnIdle { assertEquals(1, clicks) }
    val originalBounds = rule.onNodeWithTag("floating-test").fetchSemanticsNode().boundsInRoot
    rule.onNodeWithTag("floating-test").performTouchInput { swipe(center, center + androidx.compose.ui.geometry.Offset(80f, 60f), 100) }
    rule.runOnIdle { assertEquals(10f, x, 1f); assertEquals(10f, y, 1f); assertEquals(1, clicks) }
    rule.onNodeWithTag("floating-test").performTouchInput {
      down(center); advanceEventTime(700)
      moveBy(androidx.compose.ui.geometry.Offset(100f, 70f)); up()
    }
    rule.runOnIdle { assertTrue(x > 50 && y > 40); assertEquals(1, dragEnds); assertEquals(1, clicks) }
    assertTrue(rule.onNodeWithTag("floating-test").fetchSemanticsNode().boundsInRoot.left > originalBounds.left + 40)
    rule.onNodeWithTag("floating-test").performTouchInput { click() }
    rule.runOnIdle { assertEquals(2, clicks) }
  }

  @Test fun hudLongPressDragPersistsAndFitsRotatedViewport() {
    val context = InstrumentationRegistry.getInstrumentation().targetContext
    val prefs = context.getSharedPreferences("hud-instrumented-test", android.content.Context.MODE_PRIVATE)
    prefs.edit().clear().commit()
    var visible by mutableStateOf(true)
    var landscape by mutableStateOf(false)
    val registry = OverlayBoundsRegistry()
    rule.setContent {
      Box(Modifier.requiredSize(if (landscape) 760.dp else 360.dp, if (landscape) 360.dp else 760.dp).testTag("hud-root")) {
        if (visible) MovableStatsHud(prefs, registry) {
          androidx.compose.material3.Text("P2P 20 ms", modifier = Modifier.testTag("hud-content"))
        }
      }
    }
    val start = rule.onNodeWithTag("hud-content").fetchSemanticsNode().boundsInRoot
    rule.onNodeWithTag("hud-content").performTouchInput { swipe(center, center + androidx.compose.ui.geometry.Offset(35f, 35f), 100) }
    assertEquals(start.left, rule.onNodeWithTag("hud-content").fetchSemanticsNode().boundsInRoot.left, 1f)
    rule.onNodeWithTag("hud-content").performTouchInput {
      down(center)
      advanceEventTime(700)
      moveBy(androidx.compose.ui.geometry.Offset(140f, 220f))
      up()
    }
    val moved = rule.onNodeWithTag("hud-content").fetchSemanticsNode().boundsInRoot
    assertTrue("HUD did not move after long press", moved.left > start.left + 40 && moved.top > start.top + 40)
    rule.runOnIdle {
      assertTrue(prefs.getFloat("stats_hud_x", 0f) > 0)
      assertTrue(prefs.getFloat("stats_hud_y", 0f) > 0)
      prefs.edit().putInt("stats_hud_text_color", statsHudColors.getValue("青色")).commit()
      assertEquals(Color(statsHudColors.getValue("青色")), statsHudColor(prefs))
      visible = false
    }
    rule.waitForIdle()
    rule.runOnIdle { visible = true }
    assertEquals(moved.left, rule.onNodeWithTag("hud-content").fetchSemanticsNode().boundsInRoot.left, 1f)
    rule.runOnIdle { landscape = true }
    rule.waitForIdle()
    val root = rule.onNodeWithTag("hud-root").fetchSemanticsNode().boundsInRoot
    val hud = rule.onNodeWithTag("hud-content").fetchSemanticsNode().boundsInRoot
    assertTrue(hud.left >= root.left && hud.top >= root.top && hud.right <= root.right && hud.bottom <= root.bottom)
    prefs.edit().clear().commit()
  }

  @Test fun exportsRecentOwnProcessLogsWithShareableUri() {
    val context = InstrumentationRegistry.getInstrumentation().targetContext
    val marker = "bb-diagnostic-export-${System.nanoTime()}"
    android.util.Log.i("BBDiagnosticTest", marker)
    val archive = com.beyondbridge.remote.diagnostics.DiagnosticExporter.createArchive(context)
    try {
      java.util.zip.ZipFile(archive).use { zip ->
        val logs = zip.getInputStream(zip.getEntry("android.log")).bufferedReader().use { it.readText() }
        assertTrue("own-process log marker missing", logs.contains(marker))
        assertTrue(zip.getEntry("info.txt") != null)
      }
      val uri = androidx.core.content.FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", archive)
      assertEquals("content", uri.scheme)
      context.contentResolver.openInputStream(uri)!!.use { assertTrue(it.read() >= 0) }
      assertTrue(archive.parentFile!!.listFiles()!!.none { it.extension == "tmp" })
    } finally { archive.delete() }
  }

  @Test fun switchKeyboardModes() {
    var full by mutableStateOf(false)
    val controller = AccessoryKeyController(sendKey = { _, _ -> }, sendText = {}, onHeldModifiersChanged = {})
    rule.setContent {
      BeyondBridgeRemoteTheme(themeMode = AppThemeMode.DARK) {
        Box(Modifier.requiredSize(360.dp, 760.dp).testTag("preview")) {
          if (full) ComputerKeyboardPanel(
            controller = controller, heldModifiers = SoftKeyboardHeldModifiers(), isMacOsHost = false,
            onUseSystemKeyboard = { full = false }, onDismiss = {}, modifier = Modifier.align(Alignment.BottomCenter),
          ) else SoftKeyboardAccessoryBar(
            controller = controller, heldModifiers = SoftKeyboardHeldModifiers(), composingPreview = "",
            customShortcuts = emptyList(), canPanUp = false, canPanDown = false,
            onManualPanUp = {}, onManualPanDown = {}, onOpenShortcutEditor = {}, onSyncClipboard = {},
            onUseComputerKeyboard = { full = true }, onDismissKeyboard = {}, modifier = Modifier.align(Alignment.BottomCenter),
          )
        }
      }
    }
    rule.onNodeWithText("全键盘").assertIsDisplayed()
    save("keyboard-switch-ime")
    rule.onNodeWithText("全键盘").performClick()
    rule.onNodeWithText("输入法").assertIsDisplayed().performClick()
    rule.onNodeWithText("全键盘").assertIsDisplayed()
  }

  private fun render(width: Int, height: Int, mac: Boolean, name: String) {
    val sent = mutableListOf<Pair<Int, Boolean>>()
    var held by mutableStateOf(SoftKeyboardHeldModifiers())
    var panSteps by mutableIntStateOf(0)
    val controller = AccessoryKeyController(
      sendKey = { key, down -> sent.add(key.code to down) },
      sendText = {},
      onHeldModifiersChanged = { held = it },
    )
    rule.setContent {
      val config = Configuration(LocalConfiguration.current).apply {
        screenWidthDp = width
        screenHeightDp = height
      }
      CompositionLocalProvider(LocalConfiguration provides config) {
        BeyondBridgeRemoteTheme(themeMode = AppThemeMode.DARK) {
          Box(Modifier.requiredSize(width.dp, height.dp).background(Color(0xFF20242C)).testTag("preview")) {
            ComputerKeyboardPanel(
              controller = controller,
              heldModifiers = held,
              isMacOsHost = mac,
              canPanUp = panSteps < 2,
              canPanDown = panSteps > 0,
              onManualPanUp = { panSteps++ },
              onManualPanDown = { panSteps-- },
              onUseSystemKeyboard = {},
              onDismiss = {},
              modifier = Modifier.align(Alignment.BottomCenter).testTag("keyboard"),
            )
          }
        }
      }
    }
    if (width >= 600) rule.onNodeWithText("F12").assertIsDisplayed()
    else rule.onNodeWithText("Esc").assertIsDisplayed()
    rule.onNodeWithText("Space").assertIsDisplayed()
    rule.onNodeWithText("→").assertIsDisplayed()
    rule.onNodeWithText("画面位置").assertDoesNotExist()
    val inputBounds = rule.onNodeWithText("输入法").fetchSemanticsNode().boundsInRoot
    val upBounds = rule.onNodeWithText("画面▲").fetchSemanticsNode().boundsInRoot
    val downBounds = rule.onNodeWithText("画面▼").fetchSemanticsNode().boundsInRoot
    assertTrue(inputBounds.right <= upBounds.left && upBounds.right <= downBounds.left)
    assertEquals(inputBounds.center.y, upBounds.center.y, 1f)
    assertEquals(upBounds.center.y, downBounds.center.y, 1f)
    val normalHeight = rule.onNodeWithTag("keyboard").fetchSemanticsNode().boundsInRoot.height
    rule.onNodeWithText("放大").performClick()
    rule.onNodeWithText("缩小").assertIsDisplayed()
    val expandedHeight = rule.onNodeWithTag("keyboard").fetchSemanticsNode().boundsInRoot.height
    assertTrue("Expand must increase actual keyboard height ($normalHeight -> $expandedHeight)", expandedHeight > normalHeight + 20f)
    rule.onNodeWithText("Space").assertIsDisplayed()
    rule.onNodeWithText("→").assertIsDisplayed()
    save("$name-expanded")
    rule.onNodeWithText("缩小").performClick()
    assertEquals(normalHeight, rule.onNodeWithTag("keyboard").fetchSemanticsNode().boundsInRoot.height, 1f)
    rule.onNodeWithText("画面▼").assertIsNotEnabled()
    rule.onNodeWithText("画面▲").performClick()
    rule.runOnIdle { assertEquals(1, panSteps); assertEquals(emptyList<Pair<Int, Boolean>>(), sent) }
    rule.onNodeWithText("画面▼").assertIsEnabled().performClick()
    rule.runOnIdle { assertEquals(0, panSteps) }
    save("$name-main")
    if (width < 600) {
      rule.onNodeWithText("功能符号").performClick()
      rule.onNodeWithText("F12").assertIsDisplayed()
      save("$name-functions")
      rule.onNodeWithText("主键盘").performClick()
    }
    rule.onNodeWithText(if (mac) "Cmd" else "Ctrl").performClick()
    rule.onNodeWithText("c").performTouchInput { click() }
    rule.runOnIdle {
      assertEquals(listOf((if (mac) 0x5B else 0x1D) to true, 0x2E to true, 0x2E to false, (if (mac) 0x5B else 0x1D) to false), sent)
    }
    rule.onNodeWithText(if (width < 600) "导航数字" else "导航·小键盘").performClick()
    rule.onNodeWithText("Home").assertIsDisplayed()
    rule.onNodeWithText("Num").assertIsDisplayed()
    save("$name-navigation")
  }

  private fun save(name: String) {
    val dir = File(InstrumentationRegistry.getInstrumentation().targetContext.getExternalFilesDir(null), "keyboard-previews").apply { mkdirs() }
    val bitmap = rule.onNodeWithTag("preview").captureToImage().asAndroidBitmap()
    File(dir, "$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
  }
}
