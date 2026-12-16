package com.beyondbridge.remote.ui.session

import android.view.KeyEvent
import com.beyondbridge.remote.input.WindowsScancodeMap
import org.junit.Assert.*
import org.junit.Test

class ComputerKeyboardLayoutTest {
  @Test fun narrowMainKeyboardKeepsKeysReadableAndMovesFunctionsToTheirOwnTab() {
    val main = computerKeyboardRows(false, false, compact = true)
    val functions = computerKeyboardRows(false, false, compact = true, functions = true)
    assertEquals(6, main.size)
    assertEquals(6, functions.size)
    assertTrue(main.all { it.size <= 11 })
    val mainCodes = main.flatten().mapNotNull { it.code }
    assertFalse(KeyEvent.KEYCODE_F1 in mainCodes)
    (KeyEvent.KEYCODE_A..KeyEvent.KEYCODE_Z).forEach { assertTrue(it in mainCodes) }
    val functionCodes = functions.flatten().mapNotNull { it.code }
    (KeyEvent.KEYCODE_F1..KeyEvent.KEYCODE_F12).forEach { assertTrue(it in functionCodes) }
  }
  @Test fun bothTabsUseSixRowsAndOnlySupportedPhysicalKeys() {
    for (mac in listOf(false, true)) for (numberPad in listOf(false, true)) {
      val rows = computerKeyboardRows(numberPad, mac)
      assertEquals(6, rows.size)
      rows.flatten().forEach { key ->
        assertTrue(key.weight > 0f)
        key.code?.let { assertNotNull("Missing mapping for ${key.label}", WindowsScancodeMap.fromAndroidKeyCode(it)) }
      }
    }
  }

  @Test fun mainTabIncludesEveryLetterFunctionKeyAndArrowWithoutChangingTabs() {
    val codes = computerKeyboardRows(false, false).flatten().mapNotNull { it.code }.toSet()
    (KeyEvent.KEYCODE_A..KeyEvent.KEYCODE_Z).forEach { assertTrue(it in codes) }
    (KeyEvent.KEYCODE_F1..KeyEvent.KEYCODE_F12).forEach { assertTrue(it in codes) }
    listOf(KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_DPAD_DOWN, KeyEvent.KEYCODE_DPAD_RIGHT).forEach { assertTrue(it in codes) }
    val one = computerKeyboardRows(false, false).flatten().single { it.code == KeyEvent.KEYCODE_1 }
    assertEquals("!", one.shiftLabel)
  }

  @Test fun macLabelsRetainMetaAndAltScancodesAndBackspaceIsNotForwardDelete() {
    val keys = computerKeyboardRows(false, true).flatten()
    assertEquals("Cmd", keys.single { it.code == KeyEvent.KEYCODE_META_LEFT }.label)
    assertEquals("Opt", keys.single { it.code == KeyEvent.KEYCODE_ALT_LEFT }.label)
    assertEquals("⌫", keys.single { it.code == KeyEvent.KEYCODE_DEL }.label)
    assertEquals("Del", keys.single { it.code == KeyEvent.KEYCODE_FORWARD_DEL }.label)
  }
}
