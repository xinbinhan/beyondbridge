package com.beyondbridge.remote.input

import android.view.KeyEvent
import org.junit.Assert.*
import org.junit.Test

class ComputerKeyboardModifiersTest {
  @Test fun commandThenCReleasesKeyBeforeCommand() {
    val sent = mutableListOf<Pair<Int, Boolean>>()
    val controller = AccessoryKeyController(sendKey = { key, down -> sent.add(key.code to down) }, sendText = {})
    val modifiers = ComputerKeyboardModifiers(controller)
    modifiers.toggle(KeyEvent.KEYCODE_META_LEFT)
    assertTrue(modifiers.isSelected(KeyEvent.KEYCODE_META_LEFT))
    val c = controller.beginPending(AccessoryKeyAction.HardwareKey(WindowsScancodeMap.fromAndroidKeyCode(KeyEvent.KEYCODE_C)!!))
    controller.completeReleaseOrTap(c)
    modifiers.release()
    assertEquals(listOf(0x5B to true, 0x2E to true, 0x2E to false, 0x5B to false), sent)
    assertFalse(controller.currentHeldModifiers().hasAny())
  }

  @Test fun multipleModifiersCanBeCancelledAndReleasedWithoutExtraTaps() {
    val sent = mutableListOf<Pair<Int, Boolean>>()
    val controller = AccessoryKeyController(sendKey = { key, down -> sent.add(key.code to down) }, sendText = {})
    val modifiers = ComputerKeyboardModifiers(controller)
    modifiers.toggle(KeyEvent.KEYCODE_CTRL_LEFT)
    modifiers.toggle(KeyEvent.KEYCODE_SHIFT_LEFT)
    modifiers.toggle(KeyEvent.KEYCODE_SHIFT_LEFT)
    assertTrue(controller.currentHeldModifiers().ctrl)
    assertFalse(controller.currentHeldModifiers().shift)
    modifiers.release()
    modifiers.release()
    assertEquals(listOf(0x1D to true, 0x2A to true, 0x2A to false, 0x1D to false), sent)
  }

  @Test fun focusLossDoesNotLeaveAStaleModifierLatch() {
    val controller = AccessoryKeyController(sendKey = { _, _ -> }, sendText = {})
    val modifiers = ComputerKeyboardModifiers(controller)
    modifiers.toggle(KeyEvent.KEYCODE_ALT_LEFT)
    controller.releaseAll()
    assertFalse(modifiers.isSelected(KeyEvent.KEYCODE_ALT_LEFT))
    modifiers.toggle(KeyEvent.KEYCODE_ALT_LEFT)
    assertTrue(controller.currentHeldModifiers().alt)
    modifiers.release()
    assertFalse(controller.currentHeldModifiers().hasAny())
  }
}
