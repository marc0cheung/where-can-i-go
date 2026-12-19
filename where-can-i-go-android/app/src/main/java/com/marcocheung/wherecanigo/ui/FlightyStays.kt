package com.marcocheung.wherecanigo.ui

import android.content.Context
import com.marcocheung.wherecanigo.R
import org.json.JSONObject
import java.time.LocalDate
import java.time.temporal.ChronoUnit
import java.util.Locale

internal data class FlightAirport(val country: String, val city: String = "") {
    companion object {
        fun catalog(context: Context): Map<String, FlightAirport> = try {
            val data = context.assets.open("airports_iata.json").bufferedReader().use { JSONObject(it.readText()) }
            buildMap {
                for (key in data.keys()) {
                    val row = data.getJSONArray(key)
                    val code = key.uppercase(Locale.ROOT)
                    val country = row.getString(0)
                    if (FlightyCsv.validCode(code) && FlightyCsv.validCode(country))
                        put(code, FlightAirport(country, row.getString(1)))
                }
            }
        } catch (_: Exception) { throw FlightyError(R.string.flighty_error_airport_catalog_unavailable) }
    }
}

internal data class FlightStay(
    val country: String, val start: LocalDate, val end: LocalDate,
    val cities: List<String>, val flights: List<FlightLeg>, val purpose: VisitPurpose,
    val transitMinutes: Long? = null, val openJaw: Boolean = false, val notes: String = "",
    val customLocation: String? = null, val id: String = newRecordId(),
) {
    val location get() = customLocation ?: cities.joinToString(", ")
    val days get() = ChronoUnit.DAYS.between(start, end) + 1
    fun purpose(includeTransit: Boolean) = if (includeTransit && transitMinutes != null && purpose == VisitPurpose.leisure)
        VisitPurpose.transit else purpose
    fun visit(includeTransit: Boolean) = Visit(countryCode = country, startDate = start, endDate = end,
        location = location.trim().ifEmpty { null }, notes = notes.trim().ifEmpty { null }, purpose = purpose(includeTransit))

    fun split(airports: Map<String, FlightAirport>): List<FlightStay> = flights.map { leg ->
        val from = airports[leg.from]?.takeIf { it.country == country }
        val to = airports[leg.to]?.takeIf { it.country == country }
        val start = if (to != null && from == null) leg.arrival.day else leg.departure.day
        val end = if (from != null && to == null) leg.departure.day else maxOf(start, leg.arrival.day)
        FlightStay(country, start, end, listOfNotNull(from?.city, to?.city).filter(String::isNotEmpty).distinct(),
            listOf(leg), leg.purpose ?: purpose, notes = notes)
    }

    fun merge(other: FlightStay): FlightStay {
        require(other.country == country)
        val ordered = listOf(this, other).sortedBy { it.start }
        val custom = if (ordered.any { it.customLocation != null })
            ordered.flatMap { it.location.split(',') }.map { it.trim() }.filter(String::isNotEmpty).distinct().joinToString(", ")
        else null
        return FlightStay(country, ordered.first().start, maxOf(end, other.end), ordered.flatMap { it.cities }.distinct(),
            ordered.flatMap { it.flights }.distinct(), ordered.first().purpose, customLocation = custom,
            notes = ordered.map { it.notes.trim() }.filter(String::isNotEmpty).joinToString("\n"))
    }
}

internal data class UnknownAirport(val iata: String, val route: String, val count: Int)
internal data class FlightAnalysis(val stays: List<FlightStay>, val unknown: List<UnknownAirport>, val frequent: List<String>)

internal object FlightyStays {
    private class Current(val country: String, val entry: FlightTime, var end: LocalDate, val origin: String?,
        val domesticOrigin: String?, var domesticLegs: Int, var purpose: VisitPurpose?) {
        val flights = mutableListOf<FlightLeg>()
        val cities = linkedSetOf<String>()
        fun city(airport: FlightAirport) { if (airport.city.isNotEmpty()) cities += airport.city }
        fun finish(exit: LocalDate?, exitCountry: String?, exitTime: FlightTime?, openJaw: Boolean): FlightStay {
            val minutes = if (origin != null && exitCountry != null && origin != exitCountry && domesticLegs == 0 && exitTime != null)
                entry.minutesUntil(exitTime)?.takeIf { it in 0L until 1440L } else null
            return FlightStay(country, entry.day, exit?.takeIf { it >= entry.day } ?: end,
                cities.toList(), flights.toList(), purpose ?: VisitPurpose.leisure, minutes, openJaw)
        }
    }

    fun analyze(flights: List<FlightLeg>, airports: Map<String, FlightAirport>): FlightAnalysis {
        val unknown = mutableMapOf<String, UnknownAirport>()
        val touches = mutableMapOf<String, Int>()
        val stays = mutableListOf<FlightStay>()
        var current: Current? = null
        fun resolve(code: String, leg: FlightLeg): FlightAirport? {
            val airport = airports[code]
            if (airport == null) {
                val old = unknown[code]
                unknown[code] = old?.copy(count = old.count + 1) ?: UnknownAirport(code, leg.route, 1)
            } else touches[airport.country] = touches.getOrDefault(airport.country, 0) + 1
            return airport
        }
        fun finish(exit: LocalDate? = null, exitCountry: String? = null, time: FlightTime? = null, openJaw: Boolean = false) {
            current?.let { stays += it.finish(exit, exitCountry, time, openJaw) }
            current = null
        }
        for (leg in flights) {
            if (Thread.currentThread().isInterrupted) throw InterruptedException()
            val from = resolve(leg.from, leg)
            val to = resolve(leg.to, leg)
            val active = current
            if (from == null && to == null) continue
            if (from != null && to != null && from.country == to.country) {
                if (active != null && active.country == from.country &&
                    (active.origin != null || ChronoUnit.DAYS.between(active.end, leg.departure.day) <= 14)) {
                    active.end = maxOf(active.end, leg.arrival.day)
                    active.domesticLegs++; active.flights += leg
                    active.city(from); active.city(to)
                    if (active.purpose == null) active.purpose = leg.purpose
                    if (active.origin == null && active.domesticOrigin == leg.to) finish()
                } else {
                    finish(openJaw = active?.origin != null)
                    current = Current(from.country, leg.departure, maxOf(leg.departure.day, leg.arrival.day),
                        null, leg.from, 1, leg.purpose).apply { this.flights += leg; city(from); city(to) }
                }
                continue
            }
            if (from != null && active != null && active.country == from.country) {
                active.city(from); active.flights += leg
                if (active.purpose == null && to != null) active.purpose = leg.purpose
                finish(leg.departure.day, to?.country, leg.departure)
            } else {
                val gap = active?.origin != null
                finish(openJaw = gap)
                if (from != null) stays += FlightStay(from.country, leg.departure.day, leg.departure.day,
                    listOf(from.city).filter(String::isNotEmpty), listOf(leg), leg.purpose ?: VisitPurpose.leisure,
                    openJaw = gap)
            }
            if (to != null) current = Current(to.country, leg.arrival, leg.arrival.day, from?.country,
                null, 0, leg.purpose).apply { this.flights += leg; city(to) }
        }
        finish()
        return FlightAnalysis(stays, unknown.values.sortedWith(compareByDescending<UnknownAirport> { it.count }.thenBy { it.iata }),
            touches.keys.sortedWith(compareByDescending<String> { touches.getValue(it) }.thenBy { it }).take(5))
    }
}

internal enum class FlightSkip { Transit, Overlap, Visited }
internal data class FlightSelection(val active: List<FlightStay>, val skipped: List<FlightStay>, val reasons: Map<String, FlightSkip>,
    val selected: List<FlightStay>)

internal fun selectFlightStays(stays: List<FlightStay>, bases: Set<String>, includeTransit: Boolean, newOnly: Boolean,
    visits: List<Visit>, visited: Set<String>, manual: Map<String, Boolean>): FlightSelection {
    val eligible = stays.filter { it.country !in bases }
    val latest = mutableMapOf<String, FlightStay>()
    if (newOnly) for (stay in eligible) {
        if (stay.country in visited || (!includeTransit && stay.transitMinutes != null)) continue
        val other = latest[stay.country]
        if (other == null || stay.start >= other.start) latest[stay.country] = stay
    }
    val logged = visits.groupBy { it.countryCode }
    val reasons = buildMap {
        for (s in eligible) {
            val reason = when {
                !includeTransit && s.transitMinutes != null -> FlightSkip.Transit
                logged[s.country].orEmpty().any { v -> v.startDate?.let { start ->
                    start <= s.end && s.start <= (v.endDate ?: start) } == true } -> FlightSkip.Overlap
                newOnly && latest[s.country]?.id != s.id -> FlightSkip.Visited
                else -> continue
            }
            put(s.id, reason)
        }
    }
    val (active, skipped) = eligible.sortedWith(compareByDescending<FlightStay> { it.start }.thenByDescending { it.end })
        .partition { it.id !in reasons || manual[it.id] == true }
    return FlightSelection(active, skipped, reasons, eligible.filter { manual[it.id] ?: (it.id !in reasons) })
}
