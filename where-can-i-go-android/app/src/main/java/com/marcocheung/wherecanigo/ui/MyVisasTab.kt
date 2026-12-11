package com.marcocheung.wherecanigo.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.clickable
import androidx.activity.compose.LocalActivity
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.marcocheung.wherecanigo.R
import java.time.LocalDate

@Composable
fun MyVisasTab(state: AppState, retainDraftOnDispose: () -> Boolean) {
    val locale = currentLocale()
    val activity = LocalActivity.current
    var draftId by rememberSaveable { mutableStateOf(PersonalVisa.newId()) }
    var draft by rememberSaveable(stateSaver = VisaDraft.Saver) { mutableStateOf(VisaDraft()) }
    var error by rememberSaveable { mutableStateOf<Int?>(null) }
    var editingDraft by rememberSaveable { mutableStateOf(false) }
    var editingId by rememberSaveable { mutableStateOf<String?>(null) }
    var deletingId by rememberSaveable { mutableStateOf<String?>(null) }
    val editing = state.data.personalVisas.firstOrNull { it.id == editingId }
    val deleting = state.data.personalVisas.firstOrNull { it.id == deletingId }
    CleanupVisaAttachments(state, draftId) {
        if (activity?.isFinishing != true && retainDraftOnDispose()) draft.attachments else emptyList()
    }

    LaunchedEffect(state.pendingAddVisaCountryCode) {
        state.pendingAddVisaCountryCode?.let {
            draft = draft.copy(countryCode = it, coverage = VisaCoverage.IssuingCountry)
            state.pendingAddVisaCountryCode = null
        }
    }

    val canAdd = draft.countryCode != null && draft.isComplete
    val country = draft.countryCode?.let { state.countriesByCode[it] }
    fun validation(): Int? = when {
        draft.countryCode == null -> R.string.error_select_country
        draft.visaType.isBlank() || draft.duration.isBlank() || draft.expiryDate == null ||
            (draft.hasEffectiveDate && draft.effectiveDate == null) -> R.string.error_fill_fields
        !draft.hasValidPeriod -> R.string.error_effective_after
        else -> null
    }
    val visibleError = error?.takeIf { validation() != null }

    LazyColumn(
        Modifier.fillMaxSize().testTag("content-Visas"),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(bottom = LocalSheetBottomPadding.current + 16.dp),
        verticalArrangement = Arrangement.spacedBy(GroupedListGap),
    ) {
        item(key = "add") {
            Column(Modifier.padding(horizontal = 16.dp).padding(top = 8.dp, bottom = 8.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(stringResource(R.string.add_personal_visa), style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                val cards: @Composable (Modifier) -> Unit = { cardModifier ->
                    ButtonCard(
                        icon = R.drawable.ic_globe,
                        title = stringResource(R.string.issuing_country),
                        body = country?.let { "${it.flag} ${it.localizedName(locale)}" },
                        tag = "draft-country",
                        modifier = cardModifier,
                    ) { editingDraft = true }
                    val details = if (draft.duration.isNotBlank() && draft.expiryDate != null) {
                        "${draft.duration}\n${formatDate(draft.expiryDate!!)}"
                    } else null
                    ButtonCard(
                        icon = R.drawable.ic_visa,
                        title = stringResource(R.string.visa_details),
                        body = details,
                        tag = "draft-details",
                        modifier = cardModifier,
                    ) { editingDraft = true }
                }
                BoxWithConstraints(Modifier.fillMaxWidth()) {
                    if (maxWidth / LocalDensity.current.fontScale < 236.dp) {
                        Column(verticalArrangement = Arrangement.spacedBy(GroupedListGap)) { cards(Modifier.fillMaxWidth()) }
                    } else Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        cards(Modifier.weight(1f))
                    }
                }
                AnimatedVisibility(
                    visible = visibleError != null,
                    enter = expandVertically(tween(200)) + fadeIn(tween(180)),
                    exit = shrinkVertically(tween(180)) + fadeOut(tween(120)),
                ) {
                    visibleError?.let { ErrorText(stringResource(it)) }
                }
                val addContainer by animateColorAsState(
                    if (canAdd) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.secondaryContainer,
                    animationSpec = tween(200),
                    label = "add-visa-bg",
                )
                val addContent by animateColorAsState(
                    if (canAdd) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSecondaryContainer,
                    animationSpec = tween(200),
                    label = "add-visa-fg",
                )
                Button(
                    onClick = {
                        val problem = validation()
                        if (problem != null) {
                            error = problem
                        } else {
                            if (state.addPersonalVisa(draft.toVisa(draftId, draft.countryCode!!))) {
                                state.pruneAttachments(draftId, draft.attachments)
                                draft = VisaDraft()
                                draftId = PersonalVisa.newId()
                                error = null
                            }
                        }
                    },
                    modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp).testTag("add-visa"),
                    colors = ButtonDefaults.buttonColors(
                        containerColor = addContainer,
                        contentColor = addContent,
                    ),
                ) {
                    AppIcon(R.drawable.ic_add, Modifier.size(20.dp))
                    Text(stringResource(R.string.add_visa), Modifier.padding(start = 8.dp), fontWeight = FontWeight.SemiBold)
                }
                Text(
                    stringResource(R.string.saved_personal_visas),
                    style = MaterialTheme.typography.titleSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(start = 4.dp, top = 12.dp),
                )
            }
        }
        if (state.data.personalVisas.isEmpty()) item(key = "empty") {
            EmptyState(R.drawable.ic_visa, stringResource(R.string.no_personal_visas), modifier = Modifier.testTag("no-visas"))
        }
        val visas = state.data.personalVisas
        itemsIndexed(visas, key = { _, visa -> visa.id }) { index, visa ->
            Box(Modifier.animateItem()) {
                SwipeAction(MaterialTheme.colorScheme.error, R.drawable.ic_delete, stringResource(R.string.delete), { deletingId = visa.id },
                    groupedShape(index, visas.size)) {
                    SavedVisaRow(state, visa, onDelete = { deletingId = visa.id }) { editingId = visa.id }
                }
            }
        }
    }

    if (editingDraft) {
        VisaDetailsSheet(state, draftId, draft, onCancel = { editingDraft = false }) {
            draft = it
            editingDraft = false
            true
        }
    }
    editing?.let { visa ->
        VisaDetailsSheet(state, visa.id, VisaDraft.from(visa), onCancel = { editingId = null }) { updated ->
            val saved = state.updatePersonalVisa(updated.toVisa(visa.id, requireNotNull(updated.countryCode)))
            if (saved) editingId = null
            saved
        }
    }
    deleting?.let { visa ->
        val name = state.countriesByCode[visa.countryCode]?.localizedName(locale) ?: visa.countryCode
        AlertDialog(
            onDismissRequest = { deletingId = null },
            title = { Text(stringResource(R.string.delete_visa_title)) },
            text = { Text("$name · ${visa.visaType}\n\n${stringResource(R.string.delete_visa_body)}") },
            confirmButton = {
                TextButton(onClick = { if (state.removePersonalVisa(visa.id)) deletingId = null }, modifier = Modifier.testTag("confirm-delete")) {
                    Text(stringResource(R.string.delete), color = MaterialTheme.colorScheme.error)
                }
            },
            dismissButton = { TextButton(onClick = { deletingId = null }) { Text(stringResource(R.string.cancel)) } },
        )
    }
}

@Composable
private fun ButtonCard(icon: Int, title: String, body: String?, tag: String, modifier: Modifier, onClick: () -> Unit) {
    Surface(
        onClick = onClick,
        modifier = modifier.fillMaxHeight().testTag(tag),
        shape = RoundedCornerShape(16.dp),
        color = listItemColor(),
        border = androidx.compose.foundation.BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.65f)),
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            AppIcon(icon, Modifier.size(22.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(title, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
            Text(
                body ?: stringResource(R.string.tap_to_edit),
                style = MaterialTheme.typography.bodyMedium,
                color = if (body == null) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.onSurface,
            )
        }
    }
}

@Composable
private fun SavedVisaRow(state: AppState, visa: PersonalVisa, onDelete: () -> Unit, onClick: () -> Unit) {
    val locale = currentLocale()
    val country = state.countriesByCode[visa.countryCode]
    val secondary = MaterialTheme.colorScheme.onSurfaceVariant
    Surface(
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick).testTag("visa-${visa.id}"),
        color = listItemColor(),
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    "${country?.flag.orEmpty()}  ${country?.localizedName(locale) ?: visa.countryCode}",
                    modifier = Modifier.weight(1f),
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.SemiBold,
                )
                androidx.compose.material3.IconButton(onClick = onDelete, modifier = Modifier.testTag("delete-visa-${visa.id}")) {
                    androidx.compose.material3.Icon(androidx.compose.ui.res.painterResource(R.drawable.ic_delete),
                        contentDescription = stringResource(R.string.delete), tint = MaterialTheme.colorScheme.error)
                }
            }
            if (visa.coverage == VisaCoverage.SchengenArea) {
                Text(stringResource(R.string.schengen_area), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.primary)
            }
            Text("${visa.visaType} · ${visa.duration}", style = MaterialTheme.typography.bodySmall, color = secondary)
            visa.effectiveDate?.let {
                Text(
                    stringResource(R.string.valid_from, formatDate(it)),
                    style = MaterialTheme.typography.bodySmall,
                    color = if (it.isAfter(state.referenceDate)) WarningOrange else secondary,
                )
            }
            Text(
                stringResource(R.string.expires, formatDate(visa.expiryDate)),
                style = MaterialTheme.typography.bodySmall,
                color = visa.expiryColor(state.referenceDate),
            )
            visa.notes?.takeIf { it.isNotBlank() }?.let {
                Text(it, style = MaterialTheme.typography.bodySmall, color = secondary, maxLines = 3, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

/** Port of iOS `VisaDetailsSheet`; edits a local copy and commits it on Done. */
@Composable
private fun VisaDetailsSheet(
    state: AppState,
    visaId: String,
    initial: VisaDraft,
    onCancel: () -> Unit,
    onDone: (VisaDraft) -> Boolean,
) {
    val locale = currentLocale()
    var draft by rememberSaveable(visaId, stateSaver = VisaDraft.Saver) { mutableStateOf(initial) }
    var picking by rememberSaveable { mutableStateOf(false) }
    var retained by rememberSaveable { mutableStateOf(initial.attachments) }
    CleanupVisaAttachments(state, visaId) { retained }
    val country = draft.countryCode?.let { state.countriesByCode[it] }
    FullScreenSheet(
        title = stringResource(R.string.visa_details),
        onCancel = onCancel,
        onDone = { if (onDone(draft)) retained = draft.attachments },
        doneEnabled = draft.countryCode != null && draft.isComplete,
        testTag = "visa-details-sheet",
    ) {
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Column {
                SectionLabel(stringResource(R.string.issuing_country).uppercase(locale))
                Surface(
                    onClick = { picking = true },
                    shape = groupedShape(0, 1),
                    color = listItemColor(),
                    modifier = Modifier.testTag("visa-country"),
                ) {
                    Row(Modifier.fillMaxWidth().padding(start = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            country?.let { "${it.flag}  ${it.localizedName(locale)}" } ?: stringResource(R.string.select_a_country),
                            Modifier.weight(1f).padding(vertical = 16.dp),
                            color = if (country == null) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.onSurface,
                        )
                        if (country != null) {
                            androidx.compose.material3.IconButton(onClick = { draft = draft.copy(countryCode = null, coverage = VisaCoverage.IssuingCountry) }) {
                                androidx.compose.material3.Icon(androidx.compose.ui.res.painterResource(R.drawable.ic_clear),
                                    "${stringResource(R.string.delete)}: ${stringResource(R.string.issuing_country)}", Modifier.size(18.dp))
                            }
                        } else AppIcon(R.drawable.ic_chevron_right, Modifier.padding(end = 16.dp))
                    }
                }
            }
            PersonalVisaFields(draft, visaId) { draft = it }
        }
    }
    if (picking) {
        CountryPickerSheet(
            state.countries,
            onSelect = {
                val coverage = if (it.code in VisaCoverage.schengenCountryCodes) draft.coverage else VisaCoverage.IssuingCountry
                draft = draft.copy(countryCode = it.code, coverage = coverage)
                picking = false
            },
            onCancel = { picking = false },
        )
    }
}
