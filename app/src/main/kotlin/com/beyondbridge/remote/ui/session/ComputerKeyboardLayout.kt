package com.beyondbridge.remote.ui.session

import android.view.KeyEvent

internal data class ComputerKey(val label: String, val code: Int?, val weight: Float = 1f, val shiftLabel: String = "")

internal fun computerKeyboardRows(numberPad: Boolean, mac: Boolean, compact: Boolean = false, functions: Boolean = false): List<List<ComputerKey>> {
  fun k(label: String, code: Int, weight: Float = 1f, shift: String = "") = ComputerKey(label, code, weight, shift)
  fun letters(text: String) = text.map { k(it.lowercase(), KeyEvent.KEYCODE_A + (it - 'A')) }
  fun gap(weight: Float = 0.3f) = ComputerKey("", null, weight)
  val digitShift = "!@#$%^&*()"
  if (compact && functions) return listOf(
    (0..3).map { k("F${it + 1}", KeyEvent.KEYCODE_F1 + it) },
    (4..7).map { k("F${it + 1}", KeyEvent.KEYCODE_F1 + it) },
    (8..11).map { k("F${it + 1}", KeyEvent.KEYCODE_F1 + it) },
    listOf(k("`", KeyEvent.KEYCODE_GRAVE, shift = "~"), k("−", KeyEvent.KEYCODE_MINUS, shift = "_"), k("=", KeyEvent.KEYCODE_EQUALS, shift = "+"), k("[", KeyEvent.KEYCODE_LEFT_BRACKET, shift = "{"), k("]", KeyEvent.KEYCODE_RIGHT_BRACKET, shift = "}"), k("\\", KeyEvent.KEYCODE_BACKSLASH, shift = "|")),
    listOf(k(";", KeyEvent.KEYCODE_SEMICOLON, shift = ":"), k("'", KeyEvent.KEYCODE_APOSTROPHE, shift = "\""), k(",", KeyEvent.KEYCODE_COMMA, shift = "<"), k(".", KeyEvent.KEYCODE_PERIOD, shift = ">"), k("/", KeyEvent.KEYCODE_SLASH, shift = "?")),
    listOf(k("Ctrl", KeyEvent.KEYCODE_CTRL_LEFT), k(if (mac) "Cmd" else "Win", KeyEvent.KEYCODE_META_LEFT), k(if (mac) "Opt" else "Alt", KeyEvent.KEYCODE_ALT_LEFT), k("Shift", KeyEvent.KEYCODE_SHIFT_LEFT), k("Space", KeyEvent.KEYCODE_SPACE, 2f)),
  )
  if (numberPad) return listOf(
    listOf(k("Esc", KeyEvent.KEYCODE_ESCAPE), k("PrtSc", KeyEvent.KEYCODE_SYSRQ), k("Scroll", KeyEvent.KEYCODE_SCROLL_LOCK), gap(), k("Num", KeyEvent.KEYCODE_NUM_LOCK), k("/", KeyEvent.KEYCODE_NUMPAD_DIVIDE), k("*", KeyEvent.KEYCODE_NUMPAD_MULTIPLY), k("−", KeyEvent.KEYCODE_NUMPAD_SUBTRACT)),
    listOf(k("Ins", KeyEvent.KEYCODE_INSERT), k("Home", KeyEvent.KEYCODE_MOVE_HOME), k("PgUp", KeyEvent.KEYCODE_PAGE_UP), gap(), k("7", KeyEvent.KEYCODE_NUMPAD_7), k("8", KeyEvent.KEYCODE_NUMPAD_8), k("9", KeyEvent.KEYCODE_NUMPAD_9), k("+", KeyEvent.KEYCODE_NUMPAD_ADD)),
    listOf(k("Del", KeyEvent.KEYCODE_FORWARD_DEL), k("End", KeyEvent.KEYCODE_MOVE_END), k("PgDn", KeyEvent.KEYCODE_PAGE_DOWN), gap(), k("4", KeyEvent.KEYCODE_NUMPAD_4), k("5", KeyEvent.KEYCODE_NUMPAD_5), k("6", KeyEvent.KEYCODE_NUMPAD_6), k("⌫", KeyEvent.KEYCODE_DEL)),
    listOf(gap(1f), k("↑", KeyEvent.KEYCODE_DPAD_UP), gap(1f), gap(), k("1", KeyEvent.KEYCODE_NUMPAD_1), k("2", KeyEvent.KEYCODE_NUMPAD_2), k("3", KeyEvent.KEYCODE_NUMPAD_3), k("Enter", KeyEvent.KEYCODE_NUMPAD_ENTER)),
    listOf(k("←", KeyEvent.KEYCODE_DPAD_LEFT), k("↓", KeyEvent.KEYCODE_DPAD_DOWN), k("→", KeyEvent.KEYCODE_DPAD_RIGHT), gap(), k("0", KeyEvent.KEYCODE_NUMPAD_0, 2f), k(".", KeyEvent.KEYCODE_NUMPAD_DOT), k("=", KeyEvent.KEYCODE_NUMPAD_EQUALS)),
    listOf(k("Ctrl", KeyEvent.KEYCODE_CTRL_LEFT), k(if (mac) "Cmd" else "Win", KeyEvent.KEYCODE_META_LEFT), k(if (mac) "Opt" else "Alt", KeyEvent.KEYCODE_ALT_LEFT), k("Space", KeyEvent.KEYCODE_SPACE, 3f), k("Shift", KeyEvent.KEYCODE_SHIFT_LEFT), k("Enter", KeyEvent.KEYCODE_ENTER)),
  )
  if (compact) return listOf(
    listOf(k("Esc", KeyEvent.KEYCODE_ESCAPE), k("Tab", KeyEvent.KEYCODE_TAB), k("Caps", KeyEvent.KEYCODE_CAPS_LOCK), k("←", KeyEvent.KEYCODE_DPAD_LEFT), k("↑", KeyEvent.KEYCODE_DPAD_UP), k("↓", KeyEvent.KEYCODE_DPAD_DOWN), k("→", KeyEvent.KEYCODE_DPAD_RIGHT), k("Del", KeyEvent.KEYCODE_FORWARD_DEL)),
    "1234567890".mapIndexed { i, c -> k(c.toString(), KeyEvent.KEYCODE_0 + (c - '0'), shift = digitShift[i].toString()) } + k("⌫", KeyEvent.KEYCODE_DEL, 1.4f),
    letters("QWERTYUIOP"),
    letters("ASDFGHJKL") + k("↵", KeyEvent.KEYCODE_ENTER, 1.5f),
    listOf(k("⇧", KeyEvent.KEYCODE_SHIFT_LEFT, 1.4f)) + letters("ZXCVBNM") + listOf(k(",", KeyEvent.KEYCODE_COMMA, shift = "<"), k(".", KeyEvent.KEYCODE_PERIOD, shift = ">")),
    listOf(k("Ctrl", KeyEvent.KEYCODE_CTRL_LEFT), k(if (mac) "Cmd" else "Win", KeyEvent.KEYCODE_META_LEFT), k(if (mac) "Opt" else "Alt", KeyEvent.KEYCODE_ALT_LEFT), k("Space", KeyEvent.KEYCODE_SPACE, 3f), k("'", KeyEvent.KEYCODE_APOSTROPHE, shift = "\""), k("/", KeyEvent.KEYCODE_SLASH, shift = "?")),
  )
  return listOf(
    listOf(k("Esc", KeyEvent.KEYCODE_ESCAPE)) + (0..11).map { k("F${it + 1}", KeyEvent.KEYCODE_F1 + it) } + listOf(k("Ins", KeyEvent.KEYCODE_INSERT), k("Del", KeyEvent.KEYCODE_FORWARD_DEL)),
    listOf(k("`", KeyEvent.KEYCODE_GRAVE, shift = "~")) + "1234567890".mapIndexed { i, c -> k(c.toString(), KeyEvent.KEYCODE_0 + (c - '0'), shift = digitShift[i].toString()) } + listOf(k("−", KeyEvent.KEYCODE_MINUS, shift = "_"), k("=", KeyEvent.KEYCODE_EQUALS, shift = "+"), k("⌫", KeyEvent.KEYCODE_DEL, 2f)),
    listOf(k("Tab", KeyEvent.KEYCODE_TAB, 1.5f)) + letters("QWERTYUIOP") + listOf(k("[", KeyEvent.KEYCODE_LEFT_BRACKET, shift = "{"), k("]", KeyEvent.KEYCODE_RIGHT_BRACKET, shift = "}"), k("\\", KeyEvent.KEYCODE_BACKSLASH, 1.5f, "|")),
    listOf(k("Caps", KeyEvent.KEYCODE_CAPS_LOCK, 1.8f)) + letters("ASDFGHJKL") + listOf(k(";", KeyEvent.KEYCODE_SEMICOLON, shift = ":"), k("'", KeyEvent.KEYCODE_APOSTROPHE, shift = "\""), k("↵", KeyEvent.KEYCODE_ENTER, 2.2f)),
    listOf(k("⇧", KeyEvent.KEYCODE_SHIFT_LEFT, 2.2f)) + letters("ZXCVBNM") + listOf(k(",", KeyEvent.KEYCODE_COMMA, shift = "<"), k(".", KeyEvent.KEYCODE_PERIOD, shift = ">"), k("/", KeyEvent.KEYCODE_SLASH, shift = "?"), k("R⇧", KeyEvent.KEYCODE_SHIFT_RIGHT, 1.8f), k("↑", KeyEvent.KEYCODE_DPAD_UP)),
    listOf(k("Ctrl", KeyEvent.KEYCODE_CTRL_LEFT, 1.2f), k(if (mac) "Cmd" else "Win", KeyEvent.KEYCODE_META_LEFT), k(if (mac) "Opt" else "Alt", KeyEvent.KEYCODE_ALT_LEFT), k("Space", KeyEvent.KEYCODE_SPACE, 5f), k(if (mac) "ROpt" else "RAlt", KeyEvent.KEYCODE_ALT_RIGHT), k(if (mac) "RCmd" else "Menu", if (mac) KeyEvent.KEYCODE_META_RIGHT else KeyEvent.KEYCODE_MENU), k("RCtrl", KeyEvent.KEYCODE_CTRL_RIGHT), k("←", KeyEvent.KEYCODE_DPAD_LEFT), k("↓", KeyEvent.KEYCODE_DPAD_DOWN), k("→", KeyEvent.KEYCODE_DPAD_RIGHT)),
  )
}
