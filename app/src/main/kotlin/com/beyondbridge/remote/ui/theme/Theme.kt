package com.beyondbridge.remote.ui.theme

import android.content.Context
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

enum class AppThemeMode(val wireName: String, val displayLabel: String) {
  LIGHT("light", "浅色"),
  DARK("dark", "深色"),
  SYSTEM("system", "跟随系统");

  companion object {
    fun fromWire(raw: String?): AppThemeMode = when (raw?.trim()?.lowercase()) {
      "light" -> LIGHT
      "system" -> SYSTEM
      else -> DARK
    }
  }
}

object AppThemePreferences {
  private const val PREFS_NAME = "beyondbridge_ui_prefs"
  private const val KEY_THEME_MODE = "ui_theme_mode"

  private val stateLock = Any()

  @Volatile
  private var stateFlow: MutableStateFlow<AppThemeMode>? = null

  fun loadThemeMode(context: Context): AppThemeMode {
    val prefs = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    return AppThemeMode.fromWire(prefs.getString(KEY_THEME_MODE, AppThemeMode.DARK.wireName))
  }

  fun themeFlow(context: Context): StateFlow<AppThemeMode> {
    stateFlow?.let { return it.asStateFlow() }
    return synchronized(stateLock) {
      val existing = stateFlow
      if (existing != null) {
        existing.asStateFlow()
      } else {
        val created = MutableStateFlow(loadThemeMode(context))
        stateFlow = created
        created.asStateFlow()
      }
    }
  }

  fun setThemeMode(context: Context, mode: AppThemeMode) {
    val appCtx = context.applicationContext
    appCtx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
      .edit()
      .putString(KEY_THEME_MODE, mode.wireName)
      .apply()
    synchronized(stateLock) {
      val flow = stateFlow
      if (flow != null) {
        flow.value = mode
      } else {
        stateFlow = MutableStateFlow(mode)
      }
    }
  }
}

private val DarkColorScheme = darkColorScheme(
  primary = DarkBeyondBridgePalette.accentWhite,
  onPrimary = DarkBeyondBridgePalette.accentOnWhite,
  primaryContainer = DarkBeyondBridgePalette.surfaceElevated,
  onPrimaryContainer = DarkBeyondBridgePalette.textPrimary,
  secondary = DarkBeyondBridgePalette.surfaceElevated,
  onSecondary = DarkBeyondBridgePalette.textPrimary,
  secondaryContainer = DarkBeyondBridgePalette.surfaceElevated,
  onSecondaryContainer = DarkBeyondBridgePalette.textPrimary,
  background = DarkBeyondBridgePalette.appBackground,
  onBackground = DarkBeyondBridgePalette.textPrimary,
  surface = DarkBeyondBridgePalette.surfaceBase,
  onSurface = DarkBeyondBridgePalette.textPrimary,
  surfaceVariant = DarkBeyondBridgePalette.surfaceSubtle,
  onSurfaceVariant = DarkBeyondBridgePalette.textSecondary,
  outline = DarkBeyondBridgePalette.hairlineBorder,
  outlineVariant = DarkBeyondBridgePalette.hairlineBorder,
  error = DarkBeyondBridgePalette.statusDanger,
  onError = DarkBeyondBridgePalette.textPrimary,
)

private val LightColorScheme = lightColorScheme(
  primary = LightBeyondBridgePalette.accentWhite,
  onPrimary = LightBeyondBridgePalette.accentOnWhite,
  primaryContainer = LightBeyondBridgePalette.surfaceElevated,
  onPrimaryContainer = LightBeyondBridgePalette.textPrimary,
  secondary = LightBeyondBridgePalette.surfaceElevated,
  onSecondary = LightBeyondBridgePalette.textPrimary,
  secondaryContainer = LightBeyondBridgePalette.surfaceElevated,
  onSecondaryContainer = LightBeyondBridgePalette.textPrimary,
  background = LightBeyondBridgePalette.appBackground,
  onBackground = LightBeyondBridgePalette.textPrimary,
  surface = LightBeyondBridgePalette.surfaceBase,
  onSurface = LightBeyondBridgePalette.textPrimary,
  surfaceVariant = LightBeyondBridgePalette.surfaceSubtle,
  onSurfaceVariant = LightBeyondBridgePalette.textSecondary,
  outline = LightBeyondBridgePalette.hairlineBorder,
  outlineVariant = LightBeyondBridgePalette.hairlineBorder,
  error = LightBeyondBridgePalette.statusDanger,
  onError = LightBeyondBridgePalette.accentOnWhite,
)

fun resolveEffectiveLightTheme(mode: AppThemeMode, systemInDarkTheme: Boolean): Boolean =
  when (mode) {
    AppThemeMode.LIGHT -> true
    AppThemeMode.DARK -> false
    AppThemeMode.SYSTEM -> !systemInDarkTheme
  }

@Composable
fun BeyondBridgeRemoteTheme(
  themeMode: AppThemeMode? = null,
  content: @Composable () -> Unit,
) {
  val context = LocalContext.current
  val persistedMode by AppThemePreferences.themeFlow(context).collectAsStateWithLifecycle()
  val resolvedMode = themeMode ?: persistedMode
  val systemDark = isSystemInDarkTheme()
  val isLight = resolveEffectiveLightTheme(resolvedMode, systemDark)
  val palette = if (isLight) LightBeyondBridgePalette else DarkBeyondBridgePalette
  val colorScheme = if (isLight) LightColorScheme else DarkColorScheme

  CompositionLocalProvider(LocalBeyondBridgePalette provides palette) {
    MaterialTheme(
      colorScheme = colorScheme,
      typography = Typography(),
      content = content,
    )
  }
}
