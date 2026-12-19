package com.marcocheung.wherecanigo

import com.marcocheung.wherecanigo.ui.FlightAirport
import com.marcocheung.wherecanigo.ui.FlightLeg
import com.marcocheung.wherecanigo.ui.FlightTime
import com.marcocheung.wherecanigo.ui.FlightyCsv
import com.marcocheung.wherecanigo.ui.FlightyReview
import com.marcocheung.wherecanigo.ui.FlightyStays
import com.marcocheung.wherecanigo.ui.VisitPurpose
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.util.Locale

class FlightyCsvAndStaysTest {
    private val today = LocalDate.of(2026, 6, 1)

    @Test
    fun parseSucceedsInTurkishLocale() {
        val previous = Locale.getDefault()
        try {
            Locale.setDefault(Locale.forLanguageTag("tr-TR"))
            val csv = """
                Date,Airline,Flight,From,To,Gate Departure (Actual),Gate Arrival (Actual),Canceled,Flight Reason
                2025-05-01,TK,1,ist,jfk,2025-05-01 13:30+03:00,2025-05-01 17:00-04:00,false,BUSINESS
            """.trimIndent()
            val log = FlightyCsv.parse(csv, today)
            assertEquals(1, log.flights.size)
            val leg = log.flights.single()
            assertEquals("IST", leg.from)
            assertEquals("JFK", leg.to)
            assertEquals(VisitPurpose.business, leg.purpose)
        } finally {
            Locale.setDefault(previous)
        }
    }

    @Test
    fun crossTimezoneSameDayFlightsSortChronologically() {
        val csv = """
            From,To,Gate Departure (Actual),Gate Arrival (Actual)
            NRT,SFO,2025-07-01T10:00+09:00,2025-07-01T03:00-07:00
            SFO,LAX,2025-07-01T07:00-07:00,2025-07-01T08:30-07:00
        """.trimIndent()
        val log = FlightyCsv.parse(csv, today)
        assertEquals(listOf("NRT", "SFO"), log.flights.map { it.from })
        val minutes = log.flights[0].arrival.minutesUntil(log.flights[1].departure)
        assertEquals(240L, minutes)
    }

    @Test
    fun deduplicatesMidnightSpanningDuplicateFlights() {
        val csv = """
            From,To,Gate Departure (Scheduled),Gate Departure (Actual),Gate Arrival (Actual)
            HKG,NRT,2025-07-01 23:55+08:00,,2025-07-02 05:00+09:00
            HKG,NRT,2025-07-01 23:55+08:00,2025-07-02 00:10+08:00,2025-07-02 05:15+09:00
        """.trimIndent()
        val log = FlightyCsv.parse(csv, today)
        assertEquals(1, log.flights.size)
        assertEquals(1, log.duplicates)
        assertEquals(LocalDate.of(2025, 7, 2), log.flights.single().departure.day)
    }

    @Test
    fun parsesSingleDigitTimestampsAndLeadingSpaceQuotes() {
        val csv = """
            From,To,Gate Departure (Actual),Gate Arrival (Actual),Airline
            HKG,TYO,2025-7-1 9:05,2025-7-1 14:30, "Cathay, Pacific"
        """.trimIndent()
        val log = FlightyCsv.parse(csv, today)
        val leg = log.flights.single()
        assertEquals(LocalDate.of(2025, 7, 1), leg.departure.day)
        assertEquals(9 * 60 + 5, leg.departure.minute)
        assertEquals("Cathay, Pacific", leg.airline)
    }

    @Test
    fun openJawFlagPreservedWhenDepartingIntoUnknownAirport() {
        val airports = mapOf(
            "HKG" to FlightAirport("HKG", "Hong Kong"),
            "NRT" to FlightAirport("JPN", "Tokyo"),
            "ICN" to FlightAirport("KOR", "Seoul"),
        )
        val flights = listOf(
            FlightLeg("HKG", "NRT", FlightTime(LocalDate.of(2025, 5, 1), 600), FlightTime(LocalDate.of(2025, 5, 1), 900), null, null, null),
            FlightLeg("ICN", "ZZZ", FlightTime(LocalDate.of(2025, 5, 5), 600), FlightTime(LocalDate.of(2025, 5, 5), 900), null, null, null),
        )
        val analysis = FlightyStays.analyze(flights, airports)
        val korStay = analysis.stays.first { it.country == "KOR" }
        assertTrue("Expected openJaw=true when leaving via unknown airport after gap", korStay.openJaw)
    }

    @Test
    fun flightTimeCompareToIsTransitiveForMixedOffsetAndNaiveTimestamps() {
        val a = FlightTime(LocalDate.of(2025, 1, 1), 23 * 60, java.time.Instant.parse("2025-01-02T04:00:00Z"))
        val b = FlightTime(LocalDate.of(2025, 1, 1), 23 * 60 + 30, null)
        val c = FlightTime(LocalDate.of(2025, 1, 2), 1 * 60, java.time.Instant.parse("2025-01-01T16:00:00Z"))
        val sorted = listOf(a, b, c).sorted()
        // All pairwise comparisons on sorted must agree with total order
        assertTrue(sorted[0] <= sorted[1])
        assertTrue(sorted[1] <= sorted[2])
        assertTrue(sorted[0] <= sorted[2])
    }

    @Test
    fun reviewMergeIgnoresStaleStaysWithoutCrashing() {
        val stayA = FlightyStays.analyze(
            listOf(FlightLeg("HKG", "NRT", FlightTime(LocalDate.of(2025, 5, 1)), FlightTime(LocalDate.of(2025, 5, 2)), null, null, null)),
            mapOf("HKG" to FlightAirport("HKG"), "NRT" to FlightAirport("JPN")),
        ).stays.first()
        val stayB = stayA.copy(id = "MISSING-ID")
        val log = com.marcocheung.wherecanigo.ui.FlightLog(emptyList(), 0, 0, 0)
        val review = FlightyReview(log, emptyMap(), com.marcocheung.wherecanigo.ui.FlightAnalysis(listOf(stayA), emptyList(), emptyList()), "HKG")
        review.merge(stayA, stayB)
        assertEquals(listOf(stayA), review.stays)
    }
}
