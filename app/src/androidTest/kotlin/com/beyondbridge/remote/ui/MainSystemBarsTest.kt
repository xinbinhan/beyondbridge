package com.beyondbridge.remote.ui

import android.graphics.Bitmap
import android.os.SystemClock
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import com.beyondbridge.remote.rdp.copySessionPreview
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test

class MainSystemBarsTest {
  @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

  @Test fun desktopPreviewsKeepDetailAspectRatioAndIndependentOwnership() {
    val desktop = Bitmap.createBitmap(1920, 1080, Bitmap.Config.ARGB_8888)
    val preview = requireNotNull(copySessionPreview(desktop))
    assertEquals(1280, preview.width)
    assertEquals(720, preview.height)
    desktop.recycle()
    assertFalse(preview.isRecycled)
    preview.recycle()

    val portrait = Bitmap.createBitmap(1080, 2400, Bitmap.Config.ARGB_8888)
    val tallPreview = requireNotNull(copySessionPreview(portrait))
    assertEquals(576, tallPreview.width)
    assertEquals(1280, tallPreview.height)
    portrait.recycle()
    tallPreview.recycle()

    val small = Bitmap.createBitmap(320, 180, Bitmap.Config.ARGB_8888)
    val owned = requireNotNull(copySessionPreview(small))
    assertNotSame(small, owned)
    small.recycle()
    assertEquals(320, owned.width)
    assertFalse(owned.isRecycled)
    owned.recycle()
  }

  @Test fun restoresClockContrastForDarkLightAndReturnFromFullscreen() {
    var light by mutableStateOf(false)
    rule.setContent {
      Box(Modifier.fillMaxSize().background(if (light) Color.White else Color(0xFF111116)).safeDrawingPadding()) {
        Text("BB远控 · ${if (light) "浅色主题" else "深色主题"}", color = if (light) Color.Black else Color.White)
      }
    }
    rule.runOnUiThread { applyHomeSystemBars(rule.activity, false) }
    assertAppearance(false)
    save("dark-status-bar")

    rule.runOnUiThread { light = true; applyHomeSystemBars(rule.activity, true) }
    assertAppearance(true)
    save("light-status-bar")

    // Simulate a stale light-theme window restored from an immersive screen.
    rule.runOnUiThread {
      WindowInsetsControllerCompat(rule.activity.window, rule.activity.window.decorView).apply {
        hide(WindowInsetsCompat.Type.systemBars())
        systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
      }
      light = false
      applyHomeSystemBars(rule.activity, false)
    }
    assertAppearance(false)
    save("dark-restored-status-bar")
  }

  private fun assertAppearance(light: Boolean) {
    rule.waitForIdle()
    rule.runOnUiThread {
      val controller = WindowInsetsControllerCompat(rule.activity.window, rule.activity.window.decorView)
      assertEquals(light, controller.isAppearanceLightStatusBars)
      assertEquals(light, controller.isAppearanceLightNavigationBars)
      assertEquals(WindowInsetsControllerCompat.BEHAVIOR_DEFAULT, controller.systemBarsBehavior)
    }
  }

  private fun save(name: String) {
    val instrumentation = InstrumentationRegistry.getInstrumentation()
    instrumentation.waitForIdleSync()
    SystemClock.sleep(300)
    val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "theme-previews").apply { mkdirs() }
    val screenshot = requireNotNull(instrumentation.uiAutomation.takeScreenshot())
    File(dir, "$name.png").outputStream().use { screenshot.compress(Bitmap.CompressFormat.PNG, 100, it) }
  }
}
