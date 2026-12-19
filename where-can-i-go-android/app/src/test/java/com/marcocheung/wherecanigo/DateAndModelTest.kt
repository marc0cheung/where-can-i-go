package com.marcocheung.wherecanigo

import com.marcocheung.wherecanigo.ui.Continent
import com.marcocheung.wherecanigo.ui.ProfilePhotoCrop
import com.marcocheung.wherecanigo.ui.TravelCardFields
import com.marcocheung.wherecanigo.ui.TravelCardPayload
import com.marcocheung.wherecanigo.ui.TravelCardRecord
import com.marcocheung.wherecanigo.ui.TravelDraft
import com.marcocheung.wherecanigo.ui.TravelStats
import com.marcocheung.wherecanigo.ui.UserProfile
import com.marcocheung.wherecanigo.ui.Visit
import com.marcocheung.wherecanigo.ui.parseIsoDate
import com.marcocheung.wherecanigo.ui.toIsoDate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.util.Locale
import java.util.TimeZone

class DateAndModelTest {
    @Test
    fun localDateSerializationIsTimezoneIndependent() {
        val prevTz = TimeZone.getDefault()
        try {
            val date = LocalDate.of(2026, 6, 15)
            TimeZone.setDefault(TimeZone.getTimeZone("Asia/Hong_Kong"))
            val serialized = date.toIsoDate()
            assertEquals("2026-06-15", serialized)

            TimeZone.setDefault(TimeZone.getTimeZone("America/New_York"))
            assertEquals(date, parseIsoDate(serialized))
        } finally {
            TimeZone.setDefault(prevTz)
        }
    }

    @Test
    fun parseIsoDateSupportsLegacyInstantFallback() {
        val prevTz = TimeZone.getDefault()
        try {
            TimeZone.setDefault(TimeZone.getTimeZone("UTC"))
            assertEquals(LocalDate.of(2026, 6, 15), parseIsoDate("2026-06-15T00:00:00Z"))
        } finally {
            TimeZone.setDefault(prevTz)
        }
    }

    @Test
    fun continentLookupHandlesLowercaseHkgAndTurkishLocale() {
        val prevLocale = Locale.getDefault()
        try {
            Locale.setDefault(Locale.forLanguageTag("tr-TR"))
            assertEquals(Continent.Asia, Continent.of("hkg"))
            assertEquals(Continent.Asia, Continent.of("mac"))
            assertEquals(Continent.Asia, Continent.of("ind"))
        } finally {
            Locale.setDefault(prevLocale)
        }
    }

    @Test
    fun byteArrayDataClassesUseStructuralEquality() {
        val p1 = UserProfile("Alice", byteArrayOf(1, 2, 3), byteArrayOf(4, 5), ProfilePhotoCrop(1.5f, 0.1f, -0.2f))
        val p2 = UserProfile("Alice", byteArrayOf(1, 2, 3), byteArrayOf(4, 5), ProfilePhotoCrop(1.5f, 0.1f, -0.2f))
        assertEquals(p1, p2)
        assertEquals(p1.hashCode(), p2.hashCode())

        val id = "a".repeat(64)
        val c1 = TravelCardPayload(id, 1, "2026-01-01T00:00:00Z", "Alice", byteArrayOf(7, 8, 9), emptyList(), null, true, TravelCardFields(), null)
        val c2 = TravelCardPayload(id, 1, "2026-01-01T00:00:00Z", "Alice", byteArrayOf(7, 8, 9), emptyList(), null, true, TravelCardFields(), null)
        assertEquals(c1, c2)
        assertEquals(c1.hashCode(), c2.hashCode())
    }

    @Test
    fun visitDayCountReturnsNullForInvertedDatesAndStatsIgnoreNegativeDays() {
        val inverted = Visit(countryCode = "JPN", startDate = LocalDate.of(2026, 5, 10), endDate = LocalDate.of(2026, 5, 5))
        assertNull(inverted.dayCount)

        val stats = TravelStats.shared(listOf(TravelCardRecord("JPN", days = -5), TravelCardRecord("KOR", days = 3)))
        assertEquals(3L, stats.totalDays)
        assertEquals(1, stats.datedTrips)
    }

    @Test
    fun travelDraftEstimatedDaysCapsAtMaxAllowed() {
        val overCap = TravelDraft(countryCode = "JPN", durationMode = com.marcocheung.wherecanigo.ui.PlannedDurationMode.estimatedDays, estimatedDays = "36501")
        assertFalse(overCap.canSavePlan)
        val atCap = overCap.copy(estimatedDays = "36500")
        assertTrue(atCap.canSavePlan)
    }
}
