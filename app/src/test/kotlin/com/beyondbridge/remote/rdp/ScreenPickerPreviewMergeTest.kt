package com.beyondbridge.remote.rdp
import org.junit.Assert.*
import org.junit.Test
class ScreenPickerPreviewMergeTest {
  private fun group(id: Long, image: String?, itemId: String = "1") =
    ScreenPickerGroup(id, "desktop", listOf(ScreenPickerItem(itemId, "new title", "desktop", true, image)), true)
  @Test fun fillsOnlyMatchingExistingItemsAndPreservesFreshMetadata() {
    val old = listOf(group(42, "old"), group(43, "removed"))
    val result = ScreenPickerPreviewMerge.merge(listOf(group(42, null)), old)
    assertEquals(1, result.size)
    assertEquals("old", result.single().items.single().thumbnail)
    assertEquals("cached", result.single().items.single().previewState)
    assertTrue(result.single().items.single().isCurrent)
    assertEquals("fresh", ScreenPickerPreviewMerge.merge(listOf(group(42, "fresh")), old).single().items.single().thumbnail)
    assertNull(ScreenPickerPreviewMerge.merge(listOf(group(99, null)), old).single().items.single().thumbnail)
    assertNull(ScreenPickerPreviewMerge.merge(listOf(group(42, null, "9")), old).single().items.single().thumbnail)
    assertTrue(ScreenPickerPreviewMerge.merge(emptyList(), old).isEmpty())
  }
}
