package com.marcocheung.wherecanigo

import android.content.ContextWrapper
import androidx.test.platform.app.InstrumentationRegistry
import com.marcocheung.wherecanigo.ui.*
import org.junit.Assert.*
import org.junit.Test
import java.io.File
import java.io.InputStream
import java.time.LocalDate

class FlightyImportTest {
    private val today = LocalDate.of(2024, 8, 1)
    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext
    private fun analyze(rows: String, airports: Map<String, FlightAirport> = FlightAirport.catalog(context)) =
        FlightyStays.analyze(FlightyCsv.parse("From,To,Gate Departure (Actual),Gate Arrival (Actual),Reason\n$rows", today).flights, airports)

    @Test fun csvHonorsQuotingActualTimesAirportLocalDaysAndDuplicateQuality() {
        val text = "\r\n\uFEFF DATE ,From,To,Airline,Flight,Cancelled,Gate Departure (Actual),Gate Arrival (Actual),Flight Reason\r\n" +
            "7/28/19,hkg,nrt,XX,1,,,,\r\n" +
            "7/28/19,HKG,NRT,\"Code, \"\"A\"\"\nPartner\",42,,2019-07-28T00:15:00+08:00,2019-07-28T05:30,work\r" +
            "7/28/19,HKG,NRT,XX,2,,2019-07-28T02:00,,\n" +
            "5.4.20,NRT,HKG,,,,,,family\n" +
            "2024/8/2,HKG,NRT,,,,,,\n" +
            "2024/8/2,HKG,SFO,,,,2024-08-02T00:15,2024-08-01T22:15,\n" +
            "2019/2/29,HKG,NRT,,,,,,\n" +
            ",HKG,NRT,,,yes,,,\n"
        val result = FlightyCsv.read(text.toByteArray(Charsets.UTF_16).inputStream(), today)
        assertEquals(4, result.flights.size)
        assertEquals(1, result.duplicates); assertEquals(1, result.future); assertEquals(1, result.canceled)
        assertEquals("Code, \"A\"\nPartner", result.flights.first().airline)
        assertEquals(VisitPurpose.business, result.flights.first().purpose)
        assertEquals(
            FlightTime(LocalDate.of(2019, 7, 28), 15, java.time.Instant.parse("2019-07-27T16:15:00Z")),
            result.flights.first().departure,
        )
        assertEquals(LocalDate.of(2020, 4, 5), result.flights[2].departure.day)
        assertEquals(today, result.flights.last().arrival.day)
    }

    @Test fun boundsStreamAndDistinguishesReadErrorsBeforeAnyReview() {
        fun error(input: InputStream): Int? = try { FlightyCsv.read(input, today); null } catch (e: FlightyError) { e.label }
        val oversized = object : InputStream() {
            override fun read(): Int = 0
            override fun read(b: ByteArray, off: Int, len: Int): Int = len
        }
        assertEquals(R.string.flighty_error_file_too_large, error(oversized))
        assertEquals(R.string.flighty_error_invalid_encoding, error(byteArrayOf(0xc0.toByte(), 0xaf.toByte()).inputStream()))
        assertEquals(R.string.flighty_error_not_a_flighty_csv, error("From,To\nHKG,NRT".byteInputStream()))
        assertEquals(R.string.flighty_error_no_completed_flights, error("From,To,Date\nHKG,NRT,2024-02-31".byteInputStream()))
    }

    @Test fun transitRequiresThirdCountryClockTimesAndUnder24Hours() {
        fun japan(next: String, depart: String) = analyze("HKG,NRT,2024-07-01T10:00,2024-07-01T15:00,\n" +
            "NRT,$next,$depart,2024-07-02T23:00,").stays.single { it.country == "JPN" }
        val transit = japan("ICN", "2024-07-02T14:59")
        assertEquals(1439L, transit.transitMinutes)
        assertEquals(VisitPurpose.transit, transit.visit(true).purpose)
        assertNull(japan("HKG", "2024-07-01T17:00").transitMinutes)
        assertNull(japan("ICN", "2024-07-02T15:00").transitMinutes)
        assertNull(japan("ICN", "2024-07-02").transitMinutes)
    }

    @Test fun domesticGapsOpenJawsAndUnknownOverridesReconstructExpectedStays() {
        val airports = FlightAirport.catalog(context) - "ZZZ"
        val rows = "HND,ITM,2024-01-01,2024-01-01,\nITM,HND,2024-01-15,2024-01-15,\n" +
            "HND,ITM,2024-01-16,2024-01-16,\nITM,HND,2024-02-01,2024-02-01,\n" +
            "HKG,NRT,2024-03-01,2024-03-01,\nICN,ZZZ,2024-03-07,2024-03-07,\nZZZ,HKG,2024-03-12,2024-03-12,"
        val initial = analyze(rows, airports)
        assertEquals(listOf(2, 1, 1, 1), initial.stays.filter { it.country == "JPN" }.map { it.flights.size })
        assertTrue(initial.stays.last { it.country == "JPN" }.openJaw)
        assertEquals(UnknownAirport("ZZZ", "ICN → ZZZ", 2), initial.unknown.single())
        val mapped = analyze(rows, airports + ("ZZZ" to FlightAirport("SGP")))
        assertTrue(mapped.unknown.isEmpty())
        assertEquals(6L, mapped.stays.single { it.country == "SGP" }.days)
    }

    @Test fun selectionRespectsRulesManualOverridesAndSplitMerge() {
        val airports = FlightAirport.catalog(context)
        val log = FlightyCsv.parse("From,To,Date\nHKG,NRT,7/1/24\nNRT,HKG,7/5/24\nHKG,NRT,7/20/24", today)
        val analysis = FlightyStays.analyze(log.flights, airports)
        val review = FlightyReview(log, airports, analysis, "HKG")
        review.bases = setOf("HKG")
        val (earlier, latest) = review.stays.filter { it.country == "JPN" }
        fun select(existing: List<Visit> = emptyList()) = selectFlightStays(review.stays, review.bases, false,
            true, existing, existing.map { it.countryCode }.toSet(), review.manual)
        assertEquals(listOf(latest.id), select().selected.map { it.id })
        val logged = listOf(Visit(countryCode = "JPN", startDate = earlier.end))
        assertEquals(FlightSkip.Overlap, select(logged).reasons[earlier.id])
        assertEquals(FlightSkip.Visited, select(logged).reasons[latest.id])
        review.manual = mapOf(earlier.id to true)
        assertEquals(listOf(earlier), select(logged).active)
        review.split(earlier.copy(notes = "seaside"), true)
        val parts = select(logged).selected
        assertEquals(listOf(earlier.start, earlier.end), parts.map { it.start })
        review.merge(parts.first(), parts.last())
        val merged = select(logged).selected.single()
        assertEquals(5L, merged.days)
        assertEquals(2, merged.flights.size)
        assertEquals("seaside\nseaside", merged.notes)
    }

    @Test fun selectedTripsPersistTogetherWithoutChangingPreviousVisitsOrPlans() {
        val folder = File(context.cacheDir, "flighty-test-${PersonalVisa.newId()}").apply { check(mkdirs()) }
        val isolated = object : ContextWrapper(context) { override fun getFilesDir() = folder }
        try {
            val state = AppState(isolated)
            val previous = Visit(countryCode = "GBR")
            val plan = PlannedTrip(countryCode = "KOR")
            assertTrue(state.saveVisit(previous)); assertTrue(state.savePlannedTrip(plan))
            val stays = analyze("HKG,NRT,2024-07-01,2024-07-01,work\nNRT,ICN,2024-07-03,2024-07-03,")
            val chosen = selectFlightStays(stays.stays, setOf("HKG"), false, false,
                state.data.visitRecords, state.data.visitedCountryCodes, emptyMap())
            val added = chosen.selected.map { it.visit(false) }
            assertTrue(state.addFlightyVisits(added))
            val reloaded = AppState(isolated).data
            assertEquals(listOf(previous) + added, reloaded.visitRecords)
            assertEquals(listOf(plan), reloaded.plannedTripRecords)
            assertEquals(setOf("JPN", "KOR", "GBR"), reloaded.visitedCountryCodes)
        } finally { check(folder.deleteRecursively()) }
    }
}
