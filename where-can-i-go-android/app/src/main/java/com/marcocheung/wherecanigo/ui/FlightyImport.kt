package com.marcocheung.wherecanigo.ui

import android.content.ActivityNotFoundException
import android.net.Uri
import androidx.activity.ComponentActivity
import androidx.activity.compose.LocalActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import com.marcocheung.wherecanigo.R
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runInterruptible

// Keep a potentially large review in memory across rotation, never in the saved-instance Bundle.
internal class FlightyHolder : ViewModel() {
    var review by mutableStateOf<FlightyReview?>(null)
}

internal class FlightyReview(val log: FlightLog, airports: Map<String, FlightAirport>, initial: FlightAnalysis, passport: String) {
    var airports by mutableStateOf(airports)
    var analysis by mutableStateOf(initial)
    var stays by mutableStateOf(initial.stays)
    var bases by mutableStateOf(setOfNotNull(initial.frequent.firstOrNull() ?: passport.ifEmpty { null }))
    var manual by mutableStateOf(emptyMap<String, Boolean>())
    var includeTransit by mutableStateOf(false)
    var newOnly by mutableStateOf(false)

    fun assign(airports: Map<String, FlightAirport>, next: FlightAnalysis) {
        this.airports = airports
        analysis = next
        stays = next.stays
        manual = emptyMap()
    }

    fun split(stay: FlightStay, selected: Boolean) {
        val parts = stay.split(airports)
        stays = stays.flatMap { if (it.id == stay.id) parts else listOf(it) }
        manual = manual - stay.id + parts.associate { it.id to selected }
    }

    fun merge(first: FlightStay, other: FlightStay) {
        val i = stays.indexOf(first)
        val j = stays.indexOf(other)
        if (i < 0 || j < 0) return
        val merged = first.merge(other)
        val index = minOf(i, j)
        stays = stays.toMutableList().apply { remove(first); remove(other); add(index, merged) }
        manual = manual - first.id - other.id + (merged.id to true)
    }
}

@Composable
internal fun FlightyGuide(state: AppState, onImported: () -> Unit) {
    val context = LocalContext.current
    val activity = LocalActivity.current as? ComponentActivity ?: return
    val holder = remember(activity) { ViewModelProvider(activity)[FlightyHolder::class.java] }
    DisposableEffect(activity) { onDispose { if (!activity.isChangingConfigurations) holder.review = null } }
    var uri by rememberSaveable { mutableStateOf<String?>(null) }
    var error by rememberSaveable { mutableStateOf<Int?>(null) }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { it?.let { uri = it.toString() } }
    LaunchedEffect(uri) {
        val file = uri ?: return@LaunchedEffect
        try {
            holder.review = runInterruptible(Dispatchers.IO) {
                val log = context.contentResolver.openInputStream(Uri.parse(file))?.use { FlightyCsv.read(it) }
                    ?: throw FlightyError(R.string.flighty_read_error)
                val airports = FlightAirport.catalog(context)
                FlightyReview(log, airports, FlightyStays.analyze(log.flights, airports), state.data.passportCode)
            }
        } catch (cancelled: CancellationException) { throw cancelled }
        catch (failure: FlightyError) { error = failure.label }
        catch (failure: Exception) {
            android.util.Log.e("FlightyImport", "Failed to read Flighty CSV", failure)
            error = R.string.flighty_read_error
        }
        uri = null
    }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        SectionLabel(stringResource(R.string.flighty_guide_header))
        listOf(R.string.flighty_guide_step1, R.string.flighty_guide_step2, R.string.flighty_guide_step3).forEachIndexed { index, text ->
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Text("${index + 1}.", style = MaterialTheme.typography.titleMedium)
                Text(stringResource(text))
            }
        }
        Button(enabled = uri == null, modifier = Modifier.fillMaxWidth().testTag("flighty-select-file"), onClick = {
            try { picker.launch(arrayOf("text/*", "application/csv", "application/vnd.ms-excel", "application/octet-stream")) }
            catch (_: ActivityNotFoundException) { error = R.string.flighty_read_error }
        }) { Text(stringResource(R.string.flighty_guide_select_file)) }
        if (uri != null) LinearProgressIndicator(Modifier.fillMaxWidth())
    }
    error?.let { message -> AlertDialog(onDismissRequest = { error = null }, text = { Text(stringResource(message)) },
        confirmButton = { TextButton(onClick = { error = null }) { Text(stringResource(R.string.ok)) } }) }
    holder.review?.let { review ->
        FlightyReviewSheet(state, review, onCancel = { holder.review = null }, onImported = { holder.review = null; onImported() })
    }
}

@Composable
private fun FlightyReviewSheet(state: AppState, review: FlightyReview, onCancel: () -> Unit, onImported: () -> Unit) {
    val locale = currentLocale()
    fun name(code: String) = state.countriesByCode[code]?.localizedName(locale) ?: code
    fun label(code: String) = listOfNotNull(state.countriesByCode[code]?.flag, name(code)).joinToString(" ")
    val visits = remember(state.data) { state.data.visitRecords }
    val visited = remember(visits) { visits.map { it.countryCode }.toSet() }
    val selection = remember(review.stays, review.bases, review.includeTransit, review.newOnly, visits, review.manual) {
        selectFlightStays(review.stays, review.bases, review.includeTransit, review.newOnly, visits, visited, review.manual)
    }
    val selectedIds = remember(selection) { selection.selected.map { it.id }.toSet() }
    var timeline by rememberSaveable { mutableStateOf(false) }
    var expanded by rememberSaveable { mutableStateOf(false) }
    var basePicker by rememberSaveable { mutableStateOf(false) }
    var airportPicker by rememberSaveable { mutableStateOf<String?>(null) }
    var editId by rememberSaveable { mutableStateOf<String?>(null) }
    var actionsId by rememberSaveable { mutableStateOf<String?>(null) }
    var pendingAirport by rememberSaveable { mutableStateOf<String?>(null) }
    var pendingCountry by rememberSaveable { mutableStateOf<String?>(null) }
    val busy = pendingAirport != null
    LaunchedEffect(pendingAirport, pendingCountry) {
        val airport = pendingAirport ?: return@LaunchedEffect
        val country = pendingCountry ?: return@LaunchedEffect
        try {
            val airports = review.airports + (airport to FlightAirport(country))
            val analysis = runInterruptible(Dispatchers.Default) { FlightyStays.analyze(review.log.flights, airports) }
            review.assign(airports, analysis)
        } finally {
            pendingAirport = null
            pendingCountry = null
        }
    }
    val groups = remember(timeline, selection.active, state.countriesByCode, locale) {
        if (timeline) mapOf("" to selection.active)
        else selection.active.groupBy { it.country }
            .toList()
            .sortedWith(compareByDescending<Pair<String, List<FlightStay>>> { it.second.first().start }
                .thenBy { name(it.first) })
            .toMap()
    }
    FullScreenSheet(stringResource(R.string.flighty_title), onCancel, null, testTag = "flighty-review") {
        Column(Modifier.fillMaxSize()) {
            LazyColumn(Modifier.fillMaxWidth().weight(1f), contentPadding = PaddingValues(16.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)) {
                item {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly) {
                        FlightyStat("${review.log.flights.size}", R.string.flighty_summary_flights)
                        FlightyStat("${selection.selected.size}", R.string.flighty_summary_trips)
                        FlightyStat("+${selection.selected.map { it.country }.toSet().minus(visited).size}", R.string.flighty_summary_new_countries)
                    }
                    val ignored = listOfNotNull(
                        review.log.future.takeIf { it > 0 }?.let { pluralStringResource(R.plurals.flighty_ignored_future, it, it) },
                        review.log.canceled.takeIf { it > 0 }?.let { pluralStringResource(R.plurals.flighty_ignored_canceled, it, it) },
                        review.log.duplicates.takeIf { it > 0 }?.let { pluralStringResource(R.plurals.flighty_ignored_duplicates, it, it) },
                    )
                    if (ignored.isNotEmpty()) FlightyHint(ignored.joinToString(" · "))
                }
                item {
                    SectionLabel(stringResource(R.string.flighty_base_header))
                    val suggestions = (listOf(state.data.passportCode) + review.analysis.frequent).distinct()
                        .filter { it.isNotBlank() && it !in review.bases }.take(3)
                    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        (review.bases.sortedBy(::name) + suggestions).forEach { code ->
                            FilterChip(code in review.bases, onClick = {
                                review.bases = if (code in review.bases) review.bases - code else review.bases + code
                            }, label = { Text(label(code)) }, modifier = Modifier.testTag("flighty-base-$code"))
                        }
                        AssistChip(onClick = { basePicker = true }, label = { Text(stringResource(R.string.flighty_base_add)) })
                    }
                    FlightyHint(stringResource(R.string.flighty_base_footer))
                }
                item {
                    SectionLabel(stringResource(R.string.flighty_rules_header))
                    FlightyOptions(R.string.flighty_transit_label, review.includeTransit, R.string.flighty_transit_skip,
                        R.string.flighty_transit_include) { review.includeTransit = it }
                    FlightyOptions(R.string.flighty_granularity_label, review.newOnly, R.string.flighty_granularity_all_trips,
                        R.string.flighty_granularity_new_countries) { review.newOnly = it }
                }
                if (review.analysis.unknown.isNotEmpty()) {
                    item { SectionLabel(stringResource(R.string.flighty_unknown_header)); FlightyHint(stringResource(R.string.flighty_unknown_footer)) }
                    items(review.analysis.unknown, key = { "airport-${it.iata}" }) { unknown ->
                        OutlinedButton(enabled = !busy, onClick = { airportPicker = unknown.iata }) {
                            Text("${unknown.iata} · ${unknown.route} · ${pluralStringResource(R.plurals.flighty_unknown_flight_count, unknown.count, unknown.count)}\n" +
                                stringResource(R.string.flighty_unknown_assign))
                        }
                    }
                }
                item {
                    SectionLabel(stringResource(R.string.flighty_trips_header))
                    FlightyOptions(R.string.flighty_view_mode, timeline, R.string.flighty_view_mode_by_country,
                        R.string.flighty_view_mode_timeline) { timeline = it }
                    FlightyHint(stringResource(if (selection.active.isEmpty()) R.string.flighty_trips_empty else R.string.flighty_trips_footer))
                }
                groups.forEach { (code, group) ->
                    if (!timeline) item(key = "group-$code") {
                        val checked = group.all { it.id in selectedIds }
                        Row(Modifier.fillMaxWidth().toggleable(checked, role = Role.Checkbox, onValueChange = { value ->
                            review.manual = review.manual + group.associate { it.id to value }
                        }).padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                            Checkbox(checked, null)
                            Column(Modifier.padding(start = 12.dp)) {
                                Text(label(code) + if (code !in visited) " · ${stringResource(R.string.flighty_badge_new)}" else "",
                                    style = MaterialTheme.typography.titleMedium)
                                val totalDays = group.sumOf { it.days }
                                FlightyHint(
                                    stringResource(
                                        R.string.flighty_group_subtitle,
                                        pluralStringResource(R.plurals.flighty_group_trips, group.size, group.size),
                                        pluralStringResource(R.plurals.days_count, totalDays.toInt(), totalDays),
                                    ),
                                )
                            }
                        }
                    }
                    items(group, key = { it.id }) { stay ->
                        FlightyStayRow(stay, if (timeline) label(stay.country) else null, timeline && stay.country !in visited,
                            review.includeTransit, stay.id in selectedIds, null,
                            { review.manual = review.manual + (stay.id to it) }, { editId = stay.id }, { actionsId = stay.id })
                    }
                }
                if (selection.skipped.isNotEmpty()) {
                    item {
                        TextButton(onClick = { expanded = !expanded }) {
                            Text("${stringResource(R.string.flighty_skipped_header)} (${selection.skipped.size})")
                        }
                        FlightyHint(stringResource(R.string.flighty_skipped_footer))
                    }
                    if (expanded) items(selection.skipped, key = { it.id }) { stay ->
                        FlightyStayRow(stay, label(stay.country), stay.country !in visited, review.includeTransit, false,
                            selection.reasons[stay.id], { review.manual = review.manual + (stay.id to it) },
                            { editId = stay.id }, { actionsId = stay.id })
                    }
                }
            }
            Button(modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp).testTag("flighty-import"),
                enabled = selection.selected.isNotEmpty() && !busy, onClick = {
                    if (state.addFlightyVisits(selection.selected.sortedBy { it.start }.map { it.visit(review.includeTransit) })) onImported()
                }) { Text(stringResource(R.string.flighty_import_action_count, selection.selected.size)) }
        }
    }
    if (basePicker) CountryPickerSheet(state.countries, { review.bases = review.bases + it.code; basePicker = false }, { basePicker = false })
    if (busy) AlertDialog(onDismissRequest = {}, text = { LinearProgressIndicator(Modifier.fillMaxWidth()) }, confirmButton = {})
    airportPicker?.let { airport -> CountryPickerSheet(state.countries, {
        pendingCountry = it.code; pendingAirport = airport; airportPicker = null
    }, { airportPicker = null }) }
    actionsId?.let { id -> review.stays.find { it.id == id }?.let { stay ->
        val peers = review.stays.filter { it.country == stay.country && it.id != id }
        AlertDialog(onDismissRequest = { actionsId = null }, title = { Text(flightyRange(stay)) },
            text = {
                Column {
                    TextButton(onClick = { actionsId = null; editId = id }) { Text(stringResource(R.string.flighty_action_edit)) }
                    if (stay.flights.size > 1) TextButton(onClick = {
                        review.split(stay, id in selectedIds); actionsId = null
                    }) { Text(stringResource(R.string.flighty_action_split)) }
                    MergeFlightButton(peers) { review.merge(stay, it); actionsId = null }
                }
            }, confirmButton = { TextButton(onClick = { actionsId = null }) { Text(stringResource(R.string.cancel)) } })
    } }
    editId?.let { id -> review.stays.find { it.id == id }?.let { stay ->
        FlightyEditor(state, stay, review.includeTransit, review.stays.filter { it.country == stay.country && it.id != id },
            onCancel = { editId = null }, onSave = { updated ->
                review.stays = review.stays.map { if (it.id == id) updated else it }; editId = null
            }, onSplit = { review.split(stay, id in selectedIds); editId = null },
            onMerge = { review.merge(stay, it); editId = null })
    } }
}

@Composable
private fun FlightyStat(value: String, label: Int) {
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, style = MaterialTheme.typography.headlineSmall)
        FlightyHint(stringResource(label))
    }
}

@Composable
private fun FlightyHint(text: String) = Text(text, style = MaterialTheme.typography.bodySmall,
    color = MaterialTheme.colorScheme.onSurfaceVariant)

@Composable
private fun FlightyOptions(label: Int, second: Boolean, firstLabel: Int, secondLabel: Int, choose: (Boolean) -> Unit) {
    Text(stringResource(label))
    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        FilterChip(!second, { choose(false) }, label = { Text(stringResource(firstLabel)) })
        FilterChip(second, { choose(true) }, label = { Text(stringResource(secondLabel)) })
    }
}

@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable
private fun FlightyStayRow(stay: FlightStay, country: String?, isNew: Boolean, includeTransit: Boolean, checked: Boolean,
    reason: FlightSkip?, onCheck: (Boolean) -> Unit, onEdit: () -> Unit, onActions: () -> Unit) {
    val dates = flightyRange(stay)
    val description = "${country ?: stay.country} · $dates"
    Surface(shape = MaterialTheme.shapes.medium, color = MaterialTheme.colorScheme.surfaceContainerHigh) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Checkbox(checked, onCheckedChange = onCheck, modifier = Modifier.semantics { contentDescription = description })
            Column(Modifier.weight(1f).combinedClickable(onClick = onEdit, onLongClick = onActions).padding(10.dp)) {
                if (country != null) Text(country + if (isNew) " · ${stringResource(R.string.flighty_badge_new)}" else "")
                Text(dates + " · ${stringResource(R.string.flighty_stay_days_short, stay.days)}")
                if (stay.location.isNotBlank()) FlightyHint(stay.location)
                if (stay.purpose(includeTransit) != VisitPurpose.leisure) FlightyHint(stringResource(stay.purpose(includeTransit).label))
                when (reason) {
                    FlightSkip.Transit -> FlightyHint(stringResource(R.string.flighty_skip_transit_duration,
                        stringResource(R.string.flighty_minutes, requireNotNull(stay.transitMinutes))))
                    FlightSkip.Overlap -> FlightyHint(stringResource(R.string.flighty_skip_already_logged))
                    FlightSkip.Visited -> FlightyHint(stringResource(R.string.flighty_skip_already_visited))
                    null -> if (stay.openJaw) FlightyHint(stringResource(R.string.flighty_open_jaw_badge))
                }
            }
        }
    }
}

@Composable
private fun flightyRange(stay: FlightStay) = if (stay.start == stay.end) formatDate(stay.start) else tripDateRange(stay.start, stay.end)

@Composable
private fun FlightyEditor(state: AppState, stay: FlightStay, includeTransit: Boolean, peers: List<FlightStay>, onCancel: () -> Unit,
    onSave: (FlightStay) -> Unit, onSplit: () -> Unit, onMerge: (FlightStay) -> Unit) {
    var draft by rememberSaveable(stay.id, includeTransit, stateSaver = TravelDraft.Saver) {
        mutableStateOf(TravelDraft.from(stay.visit(includeTransit)).copy(id = stay.id))
    }
    var picking by rememberSaveable { mutableStateOf(false) }
    FullScreenSheet(stringResource(R.string.flighty_action_edit), onCancel, onDone = {
        onSave(stay.copy(country = requireNotNull(draft.countryCode), start = requireNotNull(draft.startDate),
            end = requireNotNull(draft.endDate), purpose = draft.purpose, notes = draft.notes,
            customLocation = draft.location.trim().takeUnless { it == stay.cities.joinToString(", ") }))
    }, doneEnabled = draft.canSaveVisit && draft.startDate != null && draft.endDate != null, testTag = "flighty-editor") {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)) {
            TravelCountryField(state, draft.countryCode) { picking = true }
            OutlinedTextField(draft.location, { draft = draft.copy(location = it) }, Modifier.fillMaxWidth(),
                label = { Text(stringResource(R.string.location_optional)) })
            SectionLabel(stringResource(R.string.purpose))
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                VisitPurpose.entries.forEach { purpose ->
                    FilterChip(draft.purpose == purpose, { draft = draft.copy(purpose = purpose) }, label = { Text(stringResource(purpose.label)) })
                }
            }
            DateInputRow(stringResource(R.string.start_date), draft.startDate, { draft = draft.copy(startDate = it) },
                stringResource(R.string.clear_start), maxDate = draft.endDate, testTag = "flighty-start")
            DateInputRow(stringResource(R.string.end_date), draft.endDate, { draft = draft.copy(endDate = it) },
                stringResource(R.string.clear_end), minDate = draft.startDate, testTag = "flighty-end")
            OutlinedTextField(draft.notes, { draft = draft.copy(notes = it) }, Modifier.fillMaxWidth(),
                label = { Text(stringResource(R.string.notes_optional)) })
            SectionLabel(stringResource(R.string.flighty_editor_flights_header))
            stay.flights.forEach { flight ->
                Text(listOfNotNull(listOfNotNull(flight.airline, flight.flight).joinToString(" ").ifEmpty { null },
                    flight.route, formatDate(flight.departure.day)).joinToString(" · "))
            }
            if (stay.flights.size > 1) OutlinedButton(onClick = onSplit) { Text(stringResource(R.string.flighty_action_split)) }
            MergeFlightButton(peers, onMerge)
        }
    }
    if (picking) CountryPickerSheet(state.countries, { draft = draft.copy(countryCode = it.code); picking = false }, { picking = false })
}

@Composable
private fun MergeFlightButton(peers: List<FlightStay>, onMerge: (FlightStay) -> Unit) {
    if (peers.isEmpty()) return
    var merging by remember { mutableStateOf(false) }
    Box {
        OutlinedButton(onClick = { merging = true }) { Text(stringResource(R.string.flighty_action_merge_with)) }
        AppDropdownMenu(merging, { merging = false }) {
            peers.forEach { peer ->
                DropdownMenuItem(
                    text = { Text(listOf(flightyRange(peer), peer.location).filter(String::isNotBlank).joinToString(" · ")) },
                    onClick = { merging = false; onMerge(peer) },
                )
            }
        }
    }
}
