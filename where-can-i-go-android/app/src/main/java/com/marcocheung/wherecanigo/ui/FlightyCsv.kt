package com.marcocheung.wherecanigo.ui

import com.marcocheung.wherecanigo.R
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException
import java.time.DateTimeException
import java.time.Instant
import java.time.LocalDate
import java.time.OffsetDateTime
import java.time.ZoneOffset
import java.time.temporal.ChronoUnit
import java.util.Locale
import kotlin.math.abs

internal class FlightyError(val label: Int) : Exception()

internal data class FlightTime(
    val day: LocalDate,
    val minute: Int? = null,
    val instant: Instant? = null,
) : Comparable<FlightTime> {
    private fun sortInstant(): Instant =
        instant ?: day.atStartOfDay().plusMinutes((minute ?: 0).toLong()).toInstant(ZoneOffset.UTC)

    override fun compareTo(other: FlightTime): Int {
        val byInstant = sortInstant().compareTo(other.sortInstant())
        if (byInstant != 0) return byInstant
        return compareValuesBy(this, other, { it.day }, { it.minute ?: 0 })
    }

    fun minutesUntil(other: FlightTime): Long? {
        if (instant != null && other.instant != null) {
            return ChronoUnit.MINUTES.between(instant, other.instant)
        }
        if (minute == null || other.minute == null) return null
        return ChronoUnit.DAYS.between(day, other.day) * 1440 + other.minute - minute
    }
}

internal data class FlightLeg(val from: String, val to: String, val departure: FlightTime, val arrival: FlightTime,
    val airline: String?, val flight: String?, val purpose: VisitPurpose?) {
    val route get() = "$from → $to"
}

internal data class FlightLog(val flights: List<FlightLeg>, val canceled: Int, val future: Int, val duplicates: Int)

internal object FlightyCsv {
    const val maxBytes = 16 * 1024 * 1024

    fun read(input: InputStream, today: LocalDate = LocalDate.now()): FlightLog {
        val output = ByteArrayOutputStream()
        val buffer = ByteArray(8192)
        while (true) {
            if (Thread.currentThread().isInterrupted) throw InterruptedException()
            val n = input.read(buffer)
            if (n < 0) break
            if (output.size() + n > maxBytes) throw FlightyError(R.string.flighty_error_file_too_large)
            output.write(buffer, 0, n)
        }
        val bytes = output.toByteArray()
        val encoding = when {
            bytes.size >= 2 && ((bytes[0] == 0xff.toByte() && bytes[1] == 0xfe.toByte()) ||
                (bytes[0] == 0xfe.toByte() && bytes[1] == 0xff.toByte())) -> Charsets.UTF_16
            bytes.size >= 2 && bytes[0] == 0.toByte() -> Charsets.UTF_16BE
            bytes.size >= 2 && bytes[1] == 0.toByte() -> Charsets.UTF_16LE
            else -> Charsets.UTF_8
        }
        val text = try { encoding.newDecoder().decode(ByteBuffer.wrap(bytes)).toString() }
        catch (_: CharacterCodingException) { throw FlightyError(R.string.flighty_error_invalid_encoding) }
        return parse(text, today)
    }

    private data class Candidate(val leg: FlightLeg, val score: Int)
    private data class RouteDay(val from: String, val to: String, val day: LocalDate)

    fun parse(text: String, today: LocalDate): FlightLog {
        val rows = rows(text).iterator()
        val header = rows.asSequence().firstOrNull { row -> row.any { it.isNotBlank() } }
            ?: throw FlightyError(R.string.flighty_error_not_a_flighty_csv)
        val cols = mutableMapOf<String, Int>()
        header.forEachIndexed { index, name ->
            cols.putIfAbsent(name.replace("\uFEFF", "").trim().lowercase(Locale.ROOT), index)
        }
        if ("from" !in cols || "to" !in cols ||
            listOf("date", "gate departure (actual)", "gate departure (scheduled)").none { it in cols })
            throw FlightyError(R.string.flighty_error_not_a_flighty_csv)
        val candidates = mutableListOf<Candidate>()
        var canceled = 0
        var future = 0
        val cancelKey = if ("canceled" in cols) "canceled" else "cancelled"
        val reasonKey = if ("flight reason" in cols) "flight reason" else "reason"
        for (row in rows) {
            fun field(key: String) = cols[key]?.let(row::getOrNull)?.trim().orEmpty()
            when (field(cancelKey).lowercase(Locale.ROOT)) { "true", "1", "yes" -> { canceled++; continue } }
            val from = field("from").uppercase(Locale.ROOT)
            val to = field("to").uppercase(Locale.ROOT)
            if (!validCode(from) || !validCode(to) || from == to) continue
            fun time(key: String, alt: String) = timestamp(field(key)) ?: timestamp(field(alt))
            val depActual = time("gate departure (actual)", "take off (actual)")
            val departure = depActual ?: time("gate departure (scheduled)", "take off (scheduled)")
                ?: dateOnly(field("date"))?.let { FlightTime(it) } ?: continue
            val arrActual = time("gate arrival (actual)", "landing (actual)")
            if (depActual == null && arrActual == null && departure.day > today) { future++; continue }
            var arrival = arrActual ?: time("gate arrival (scheduled)", "landing (scheduled)") ?: FlightTime(departure.day)
            if (arrival.day < departure.day.minusDays(2)) arrival = arrival.copy(day = departure.day)
            val purpose = when (field(reasonKey).lowercase(Locale.ROOT)) {
                "" -> null
                "business", "work" -> VisitPurpose.business
                "leisure", "personal", "vacation", "holiday" -> VisitPurpose.leisure
                "family" -> VisitPurpose.family
                "study", "school", "education" -> VisitPurpose.study
                "transit", "connection" -> VisitPurpose.transit
                else -> VisitPurpose.other
            }
            val score = (if (depActual != null) 4 else 0) + (if (arrActual != null) 4 else 0) +
                (if (departure.minute != null) 2 else 0) + (if (arrival.minute != null) 2 else 0) + (if (purpose != null) 1 else 0)
            candidates += Candidate(FlightLeg(from, to, departure, arrival, field("airline").ifEmpty { null },
                field("flight").ifEmpty { null }, purpose), score)
        }
        if (candidates.isEmpty()) throw FlightyError(R.string.flighty_error_no_completed_flights)
        candidates.sortWith(compareBy({ it.leg.departure }, { it.leg.arrival }))
        val result = mutableListOf<Candidate>()
        val byRoute = mutableMapOf<RouteDay, MutableList<Int>>()
        for (candidate in candidates) {
            val leg = candidate.leg
            val sameDayKey = RouteDay(leg.from, leg.to, leg.departure.day)
            val prevDayKey = RouteDay(leg.from, leg.to, leg.departure.day.minusDays(1))
            val searchIndices = buildList {
                byRoute[prevDayKey]?.let(::addAll)
                byRoute[sameDayKey]?.let(::addAll)
            }
            val match = searchIndices.lastOrNull { i ->
                val prev = result[i].leg
                if (prev.departure.day == leg.departure.day) {
                    prev.departure.minutesUntil(leg.departure)?.let { abs(it) <= 30 } ?: true
                } else {
                    prev.departure.minutesUntil(leg.departure)?.let { abs(it) <= 30 } ?: false
                }
            }
            if (match == null) {
                byRoute.getOrPut(sameDayKey) { mutableListOf() }.add(result.size)
                result += candidate
            } else if (candidate.score > result[match].score) {
                result[match] = candidate
            }
        }
        return FlightLog(result.map { it.leg }, canceled, future, candidates.size - result.size)
    }

    fun validCode(s: String) = s.length == 3 && s.all { it in 'A'..'Z' }

    private fun day(y: Int?, m: Int?, d: Int?): LocalDate? {
        if (y == null || y !in 1900..2100 || m == null || d == null) return null
        return try { LocalDate.of(y, m, d) } catch (_: DateTimeException) { null }
    }

    private val timestampRegex = Regex(
        """^(\d{4})[-/](\d{1,2})[-/](\d{1,2})(?:[Tt ](\d{1,2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?([Zz]|[+-]\d{2}:?\d{2})?)?""",
    )

    private fun timestamp(s: String): FlightTime? {
        val match = timestampRegex.find(s) ?: return null
        val y = match.groupValues[1].toIntOrNull()
        val mo = match.groupValues[2].toIntOrNull()
        val d = match.groupValues[3].toIntOrNull()
        val date = day(y, mo, d) ?: return null
        val hStr = match.groupValues[4]
        val mStr = match.groupValues[5]
        if (hStr.isEmpty() || mStr.isEmpty()) return FlightTime(date)
        val h = hStr.toIntOrNull()
        val m = mStr.toIntOrNull()
        if (h == null || h !in 0..23 || m == null || m !in 0..59) return FlightTime(date)
        val offset = match.groupValues[7]
        val instant = if (offset.isNotEmpty()) {
            val sec = match.groupValues[6].toIntOrNull()?.takeIf { it in 0..59 } ?: 0
            val normalizedOffset = when {
                offset.equals("Z", ignoreCase = true) -> "Z"
                offset.length == 5 -> "${offset.substring(0, 3)}:${offset.substring(3, 5)}"
                else -> offset
            }
            val iso = "%04d-%02d-%02dT%02d:%02d:%02d%s".format(Locale.ROOT, y, mo, d, h, m, sec, normalizedOffset)
            runCatching { OffsetDateTime.parse(iso).toInstant() }.getOrNull()
        } else null
        return FlightTime(date, h * 60 + m, instant)
    }

    private fun dateOnly(s: String): LocalDate? {
        timestamp(s)?.let { return it.day }
        val sep = "/-.".firstOrNull { it in s } ?: return null
        val parts = s.split(sep).map { it.trim() }
        if (parts.size != 3) return null
        val (a, b, c) = parts.map { it.toIntOrNull() ?: return null }
        if (parts[0].length == 4) return day(a, b, c)
        val year = when (c) { in 0..69 -> 2000 + c; in 70..99 -> 1900 + c; else -> c }
        return if (sep == '.' || a > 12) day(year, b, a) else day(year, a, b)
    }

    private fun rows(text: String): Sequence<List<String>> = sequence {
        var row = mutableListOf<String>()
        val field = StringBuilder()
        var quoted = false
        var i = if (text.startsWith('\uFEFF')) 1 else 0
        while (i < text.length) {
            if (i % 8192 == 0 && Thread.currentThread().isInterrupted) throw InterruptedException()
            val c = text[i++]
            when {
                quoted && c == '"' -> if (text.getOrNull(i) == '"') { field.append('"'); i++ } else quoted = false
                quoted -> field.append(c)
                c == '"' && field.isBlank() -> { field.clear(); quoted = true }
                c == ',' -> { row += field.toString(); field.clear() }
                c == '\r' || c == '\n' -> {
                    if (c == '\r' && text.getOrNull(i) == '\n') i++
                    row += field.toString(); field.clear()
                    yield(row); row = mutableListOf()
                }
                else -> field.append(c)
            }
        }
        if (field.isNotEmpty() || row.isNotEmpty()) { row += field.toString(); yield(row) }
    }
}
