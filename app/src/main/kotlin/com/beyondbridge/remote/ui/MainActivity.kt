package com.beyondbridge.remote.ui

import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color as AndroidColor
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.beyondbridge.remote.tunnel.AndroidWifiNetworkHelper
import com.beyondbridge.remote.ui.home.HomeScreen
import com.beyondbridge.remote.ui.theme.AppThemePreferences
import com.beyondbridge.remote.ui.theme.BeyondBridgeRemoteTheme
import com.beyondbridge.remote.ui.theme.LocalBeyondBridgePalette
import com.beyondbridge.remote.ui.theme.resolveEffectiveLightTheme

class MainActivity : ComponentActivity() {
  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    AndroidWifiNetworkHelper.register(this)
    restoreSystemBars()
    setContent {
      val themeMode by AppThemePreferences.themeFlow(applicationContext).collectAsStateWithLifecycle()
      BeyondBridgeRemoteTheme(themeMode = themeMode) {
        val isLight = LocalBeyondBridgePalette.current.isLight
        LaunchedEffect(isLight) {
          restoreSystemBars(isLight)
        }
        Surface(
          modifier = Modifier.fillMaxSize(),
          color = MaterialTheme.colorScheme.background,
        ) {
          HomeScreen()
        }
      }
    }
  }

  override fun onNewIntent(intent: Intent) {
    super.onNewIntent(intent)
    setIntent(intent)
    restoreSystemBars()
  }

  override fun onResume() {
    super.onResume()
    restoreSystemBars()
  }

  override fun onConfigurationChanged(newConfig: Configuration) {
    super.onConfigurationChanged(newConfig)
    restoreSystemBars()
  }

  override fun onWindowFocusChanged(hasFocus: Boolean) {
    super.onWindowFocusChanged(hasFocus)
    if (hasFocus) {
      restoreSystemBars()
    }
  }

  private fun restoreSystemBars(isLightOverride: Boolean? = null) {
    val isLight = isLightOverride ?: resolveEffectiveLightTheme(
      AppThemePreferences.loadThemeMode(this),
      resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES,
    )
    applyHomeSystemBars(this, isLight)
  }

  companion object {
    fun createHomeIntent(context: Context): Intent =
      Intent(context, MainActivity::class.java).apply {
        addFlags(
          Intent.FLAG_ACTIVITY_NEW_TASK or
            Intent.FLAG_ACTIVITY_CLEAR_TOP or
            Intent.FLAG_ACTIVITY_SINGLE_TOP or
            Intent.FLAG_ACTIVITY_NO_ANIMATION
        )
      }
  }
}

/** Home uses the app's selected palette, which can differ from Android's system theme. */
internal fun applyHomeSystemBars(activity: ComponentActivity, isLight: Boolean) {
  val barStyle = if (isLight) {
    SystemBarStyle.light(AndroidColor.TRANSPARENT, AndroidColor.TRANSPARENT)
  } else {
    SystemBarStyle.dark(AndroidColor.TRANSPARENT)
  }
  activity.enableEdgeToEdge(statusBarStyle = barStyle, navigationBarStyle = barStyle)
  WindowInsetsControllerCompat(activity.window, activity.window.decorView).apply {
    systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_DEFAULT
    show(WindowInsetsCompat.Type.systemBars())
    // Explicitly restore icon contrast as well as visibility after immersive mode,
    // focus changes and OEM window/theme restoration.
    isAppearanceLightStatusBars = isLight
    isAppearanceLightNavigationBars = isLight
  }
}
