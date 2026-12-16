package com.beyondbridge.remote.input

/** Tap modifiers before a key; release them after that key, or tap again to cancel. */
internal class ComputerKeyboardModifiers(private val controller: AccessoryKeyController) {
  private val tokens = linkedMapOf<Int, Long>()

  fun isSelected(keyCode: Int): Boolean = tokens[keyCode]?.let(controller::isTokenCommitted) == true

  fun toggle(keyCode: Int) {
    tokens.remove(keyCode)?.let {
      if (controller.isTokenCommitted(it)) {
        controller.completeReleaseOrTap(it)
        return
      }
    }
    val scancode = WindowsScancodeMap.fromAndroidKeyCode(keyCode) ?: return
    if (!WindowsScancodeMap.isModifier(scancode)) return
    val token = controller.beginPending(AccessoryKeyAction.HardwareKey(scancode, repeatable = false))
    if (controller.commitHold(token)) tokens[keyCode] = token
  }

  fun release() {
    val held = tokens.values.toList().asReversed()
    tokens.clear()
    held.forEach(controller::completeReleaseOrTap)
  }
}
