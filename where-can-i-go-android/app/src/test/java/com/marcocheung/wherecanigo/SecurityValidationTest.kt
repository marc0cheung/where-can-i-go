package com.marcocheung.wherecanigo

import com.marcocheung.wherecanigo.ui.TravelCardCrypto
import com.marcocheung.wherecanigo.ui.TravelCardPayload
import com.marcocheung.wherecanigo.ui.TravelCardRecord
import com.marcocheung.wherecanigo.ui.VisaAttachmentStore
import com.marcocheung.wherecanigo.ui.requireString
import org.json.JSONException
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

class SecurityValidationTest {
    @Test
    fun requireStringRejectsJsonNullAndNonStrings() {
        val json = JSONObject().put("nullField", JSONObject.NULL).put("numField", 42).put("ok", "hello")
        assertEquals("hello", json.requireString("ok"))
        assertThrows(JSONException::class.java) { json.requireString("nullField") }
        assertThrows(JSONException::class.java) { json.requireString("numField") }
        assertThrows(JSONException::class.java) { json.requireString("missing") }
    }

    @Test
    fun visaAttachmentStoreRejectsPathTraversalAndBadExtensions() {
        assertThrows(IllegalArgumentException::class.java) { VisaAttachmentStore.validateSegment("../secret", "visaId") }
        assertThrows(IllegalArgumentException::class.java) { VisaAttachmentStore.validateSegment("a/b", "fileName") }
        assertThrows(IllegalArgumentException::class.java) { VisaAttachmentStore.validateSegment("a\\b", "fileName") }
        assertThrows(IllegalArgumentException::class.java) { VisaAttachmentStore.validateSegment(".hidden", "fileName") }
        assertThrows(IllegalArgumentException::class.java) { VisaAttachmentStore.validateExtension("jpg/../../x") }
        assertEquals("jpg", VisaAttachmentStore.validateExtension("JPG"))
    }

    @Test
    fun derToRawRejectsTruncatedSignature() {
        val valid = byteArrayOf(0x30, 0x06, 0x02, 0x01, 0x01, 0x02, 0x01, 0x02)
        assertEquals(64, TravelCardCrypto.derToRaw(valid).size)

        val truncatedSecondHeader = byteArrayOf(0x30, 0x06, 0x02, 0x03, 0x01, 0x02, 0x03, 0x02)
        assertThrows(IllegalArgumentException::class.java) { TravelCardCrypto.derToRaw(truncatedSecondHeader) }

        val truncatedBody = byteArrayOf(0x30, 0x06, 0x02, 0x01, 0x01, 0x02, 0x05, 0x02)
        assertThrows(IllegalArgumentException::class.java) { TravelCardCrypto.derToRaw(truncatedBody) }
    }

    @Test
    fun travelCardPayloadRejectsOversizedPurpose() {
        val payload = TravelCardPayload(
            sharerID = "a".repeat(64),
            cardRevision = 1,
            createdAt = "2026-01-01T00:00:00Z",
            displayName = "Alice",
            photo = null,
            been = listOf(TravelCardRecord("JPN", purpose = "x".repeat(65))),
            wishlist = null,
            sharedPhoto = false,
            sharedBeen = null,
            sharedWishlist = null,
        )
        assertThrows(IllegalArgumentException::class.java) { payload.validate() }
    }
}
