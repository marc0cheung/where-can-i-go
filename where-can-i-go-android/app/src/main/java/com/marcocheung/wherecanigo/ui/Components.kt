package com.marcocheung.wherecanigo.ui

import android.graphics.Bitmap
import androidx.annotation.DrawableRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.DisplayMode
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.marcocheung.wherecanigo.R
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

val WarningOrange: Color
    @Composable get() = if (LocalIsDarkTheme.current) Color(0xFFFFB871) else Color(0xFF853E00)

@Composable
fun AppIcon(@DrawableRes icon: Int, modifier: Modifier = Modifier, tint: Color = Color.Unspecified) {
    Icon(
        painterResource(icon),
        contentDescription = null,
        modifier = modifier,
        tint = if (tint == Color.Unspecified) androidx.compose.material3.LocalContentColor.current else tint,
    )
}

@Composable
fun currentLocale(): Locale {
    val locales = LocalConfiguration.current.locales
    return if (locales.isEmpty) Locale.getDefault() else (locales[0] ?: Locale.getDefault())
}

/** Same as iOS `.formatted(date: .abbreviated, time: .omitted)`. */
@Composable
fun formatDate(date: LocalDate): String {
    val locale = currentLocale()
    val formatter = remember(locale) {
        DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(locale)
    }
    return formatter.format(date)
}

/** iOS uses en_GB for English so the bundled date reads "1 Jan 2026". */
@Composable
fun formatUpdatedDate(date: LocalDate): String {
    val locale = currentLocale().let { if (it.language == "en") Locale.UK else it }
    val formatter = remember(locale) {
        DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(locale)
    }
    return formatter.format(date)
}

@Composable
fun Avatar(size: Int, photo: ByteArray? = null) {
    val targetPx = with(LocalDensity.current) { size.dp.roundToPx().coerceIn(64, 512) }
    val keyBytes = remember(photo) { photo?.contentHashCode() }
    val bitmap by produceState<Bitmap?>(null, keyBytes, photo, targetPx) {
        value = if (photo == null) null else withContext(Dispatchers.IO) {
            runCatching { decodeProfilePhoto(photo, targetPx) }.getOrNull()
        }
    }
    Box(
        Modifier.size(size.dp).clip(CircleShape).background(MaterialTheme.colorScheme.secondaryContainer),
        contentAlignment = Alignment.Center,
    ) {
        val decoded = bitmap
        if (decoded != null) {
            Image(
                decoded.asImageBitmap(),
                contentDescription = null,
                modifier = Modifier.size(size.dp),
                contentScale = ContentScale.Crop,
            )
        } else {
            AppIcon(
                R.drawable.ic_person,
                Modifier.size((size * 0.6f).dp),
                tint = MaterialTheme.colorScheme.onSecondaryContainer,
            )
        }
    }
}

@Composable
internal fun LabeledSwitchRow(
    label: String,
    checked: Boolean,
    enabled: Boolean = true,
    testTag: String? = null,
    onCheckedChange: (Boolean) -> Unit,
) {
    Row(
        Modifier.fillMaxWidth()
            .then(if (testTag != null) Modifier.testTag(testTag) else Modifier)
            .toggleable(checked, enabled = enabled, role = Role.Switch, onValueChange = onCheckedChange)
            .heightIn(min = 48.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(
            label,
            Modifier.weight(1f),
            color = if (enabled) MaterialTheme.colorScheme.onSurface else MaterialTheme.colorScheme.onSurface.copy(alpha = 0.38f),
        )
        Switch(checked = checked, onCheckedChange = null, enabled = enabled)
    }
}

@Composable
internal fun CountryPickerCard(
    state: AppState,
    code: String?,
    label: String,
    testTag: String,
    onClick: () -> Unit,
    onClear: (() -> Unit)? = null,
) {
    val locale = currentLocale()
    val country = code?.let { state.countriesByCode[it] }
    Column {
        SectionLabel(label)
        Surface(
            onClick = onClick,
            shape = groupedShape(0, 1),
            color = listItemColor(),
            modifier = Modifier.fillMaxWidth().testTag(testTag),
        ) {
            Row(Modifier.fillMaxWidth().padding(start = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(
                    country?.let { "${it.flag}  ${it.localizedName(locale)}" }
                        ?: code
                        ?: stringResource(R.string.select_a_country),
                    Modifier.weight(1f).padding(vertical = 16.dp),
                    color = if (country == null && code == null) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.onSurface,
                )
                if (country != null && onClear != null) {
                    IconButton(onClick = onClear) {
                        Icon(
                            painterResource(R.drawable.ic_clear),
                            contentDescription = "${stringResource(R.string.delete)}: $label",
                            modifier = Modifier.size(18.dp),
                        )
                    }
                } else {
                    AppIcon(
                        R.drawable.ic_chevron_right,
                        Modifier.padding(end = 16.dp),
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        }
    }
}

@Composable
fun PersonalVisa.expiryColor(today: LocalDate): Color {
    return when {
        today.isAfter(expiryDate) -> MaterialTheme.colorScheme.error
        !today.isBefore(expiryDate.minusDays(31)) -> WarningOrange
        else -> MaterialTheme.colorScheme.onSurfaceVariant
    }
}

@Composable
fun SectionLabel(text: String, modifier: Modifier = Modifier) {
    Text(
        text,
        modifier = modifier.padding(start = 12.dp, bottom = 6.dp).semantics { heading() },
        style = MaterialTheme.typography.labelLarge,
        fontWeight = FontWeight.SemiBold,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
}

@Composable
fun FormCard(modifier: Modifier = Modifier, index: Int = 0, count: Int = 1, content: @Composable () -> Unit) {
    Surface(
        modifier = modifier.fillMaxWidth(),
        shape = groupedShape(index, count),
        color = listItemColor(),
    ) {
        Column(Modifier.padding(horizontal = 16.dp, vertical = 4.dp)) { content() }
    }
}

@Composable
fun FormTextField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
    singleLine: Boolean = true,
    clearable: Boolean = false,
) {
    androidx.compose.material3.TextField(
        value = value,
        onValueChange = onValueChange,
        modifier = modifier.fillMaxWidth().semantics { contentDescription = placeholder },
        placeholder = { Text(placeholder) },
        singleLine = singleLine,
        minLines = if (singleLine) 1 else 3,
        keyboardOptions = KeyboardOptions(
            capitalization = KeyboardCapitalization.Sentences,
            imeAction = if (singleLine) ImeAction.Done else ImeAction.Default,
        ),
        trailingIcon = if (clearable && value.isNotEmpty()) {
            { IconButton(onClick = { onValueChange("") }) {
                Icon(painterResource(R.drawable.ic_clear), "${stringResource(R.string.delete)}: $placeholder", Modifier.size(18.dp))
            } }
        } else null,
        colors = androidx.compose.material3.TextFieldDefaults.colors(
            focusedContainerColor = Color.Transparent,
            unfocusedContainerColor = Color.Transparent,
            focusedIndicatorColor = Color.Transparent,
            unfocusedIndicatorColor = Color.Transparent,
        ),
    )
}

/** Keep close and commit in predictable positions; let the title use two lines at large font scales. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun FormAppBar(title: String, onCancel: () -> Unit, onDone: (() -> Unit)?,
    doneEnabled: Boolean = true, doneText: String = stringResource(R.string.done),
    cancelTag: String = "sheet-cancel", doneTag: String = "sheet-done",
    insets: WindowInsets = TopAppBarDefaults.windowInsets) {
    val density = LocalDensity.current
    val largeText = density.fontScale >= 1.3f
    val style = if (largeText) MaterialTheme.typography.titleMedium else MaterialTheme.typography.titleLarge
    TopAppBar(
        windowInsets = insets,
        expandedHeight = if (largeText) with(density) { style.lineHeight.toDp() * 2 + 16.dp } else 64.dp,
        colors = TopAppBarDefaults.topAppBarColors(containerColor = MaterialTheme.colorScheme.surfaceContainer),
        title = { Text(title, style = style, maxLines = if (largeText) 2 else 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis) },
        navigationIcon = {
            IconButton(onClick = onCancel, modifier = Modifier.testTag(cancelTag)) {
                Icon(painterResource(R.drawable.ic_close), stringResource(R.string.cancel))
            }
        },
        actions = {
            if (onDone != null) TextButton(onClick = onDone, enabled = doneEnabled, modifier = Modifier.testTag(doneTag)) {
                Text(doneText, fontWeight = FontWeight.SemiBold)
            }
        },
    )
}

/** Material editor with explicit cancel and commit actions. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FullScreenSheet(
    title: String,
    onCancel: () -> Unit,
    onDone: (() -> Unit)?,
    doneEnabled: Boolean = true,
    testTag: String? = null,
    content: @Composable () -> Unit,
) {
    Dialog(
        onDismissRequest = onCancel,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        Surface(
            Modifier.fillMaxSize().let { if (testTag != null) it.testTag(testTag) else it },
            color = MaterialTheme.colorScheme.surfaceContainer,
        ) {
            Column(Modifier.windowInsetsPadding(WindowInsets.safeDrawing).imePadding()) {
                FormAppBar(title, onCancel, onDone, doneEnabled, insets = WindowInsets(0))
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
                    Column(Modifier.widthIn(max = FormContentWidth).fillMaxSize()) { content() }
                }
            }
        }
    }
}

@Composable
fun CountryPickerSheet(
    countries: List<Country>,
    onSelect: (Country) -> Unit,
    onCancel: () -> Unit,
) {
    val locale = currentLocale()
    var search by rememberSaveable { mutableStateOf("") }
    FullScreenSheet(stringResource(R.string.select_country), onCancel, null) {
        PickerSearchField(search, { search = it }, Modifier.padding(horizontal = 16.dp, vertical = 8.dp).testTag("picker-search"))
        val matches = remember(countries, search, locale) { countries.filter { it.matches(search.trim(), locale) } }
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(horizontal = 16.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(GroupedListGap)) {
            if (matches.isEmpty()) item {
                EmptyState(R.drawable.ic_search, stringResource(R.string.no_matching_countries))
            }
            itemsIndexed(matches, key = { _, country -> country.code }) { index, country ->
                PickerCountryRow(country, index, matches.size, "pick-${country.code}") { onSelect(country) }
            }
        }
    }
}

@Composable
internal fun PickerSearchField(value: String, onChange: (String) -> Unit, modifier: Modifier) {
    val label = stringResource(R.string.search_countries)
    OutlinedTextField(value = value, onValueChange = onChange, modifier = modifier.fillMaxWidth(),
        label = { Text(label) }, leadingIcon = { AppIcon(R.drawable.ic_search) },
        trailingIcon = if (value.isNotEmpty()) ({
            IconButton(onClick = { onChange("") }) {
                Icon(painterResource(R.drawable.ic_clear), "${stringResource(R.string.delete)}: $label", Modifier.size(18.dp))
            }
        }) else null,
        singleLine = true, keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search, autoCorrectEnabled = false),
        shape = RoundedCornerShape(20.dp))
}

@Composable
internal fun PickerCountryRow(country: Country, index: Int, count: Int, tag: String,
    selected: Boolean? = null, enabled: Boolean = true, onClick: () -> Unit) {
    val interaction = if (selected == null) Modifier.clickable(enabled, role = Role.Button, onClick = onClick)
        else Modifier.selectable(selected, enabled = enabled, role = Role.RadioButton, onClick = onClick)
    Surface(shape = groupedShape(index, count),
        color = if (selected == true) MaterialTheme.colorScheme.secondaryContainer else listItemColor()) {
        Row(Modifier.fillMaxWidth().testTag(tag).then(interaction).heightIn(min = 56.dp)
            .padding(horizontal = 16.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(country.flag, style = MaterialTheme.typography.titleLarge)
            Text(country.localizedName(currentLocale()), Modifier.weight(1f),
                color = if (enabled) Color.Unspecified else MaterialTheme.colorScheme.onSurfaceVariant)
            if (selected == true) AppIcon(R.drawable.ic_check, Modifier.size(20.dp))
            if (!enabled) AppIcon(R.drawable.ic_lock, Modifier.size(18.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

/** Port of iOS `DateInputRow`: label, a tappable date, and an optional clear button. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DateInputRow(
    label: String,
    date: LocalDate?,
    onDateChange: (LocalDate?) -> Unit,
    clearDescription: String,
    defaultDate: LocalDate = LocalDate.now(),
    minDate: LocalDate? = null,
    maxDate: LocalDate? = null,
    testTag: String,
) {
    var picking by rememberSaveable { mutableStateOf(false) }
    val focus = LocalFocusManager.current
    Row(
        Modifier.fillMaxWidth().padding(vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(Modifier.weight(1f).testTag(testTag).clickable(role = Role.Button) {
            focus.clearFocus()
            picking = true
        }.heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            AppIcon(R.drawable.ic_calendar, Modifier.size(24.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
            Column {
                Text(label, style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Text(date?.let { formatDate(it) } ?: stringResource(R.string.select_date),
                    style = MaterialTheme.typography.bodyLarge,
                    color = if (date == null) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface)
            }
        }
        if (date != null) {
            IconButton(onClick = { onDateChange(null) }) {
                Icon(
                    painterResource(R.drawable.ic_clear),
                    contentDescription = clearDescription,
                    modifier = Modifier.size(18.dp),
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
    if (picking) {
        val rawLower = minDate ?: LocalDate.of(minOf(1900, maxDate?.year ?: 1900), 1, 1)
        val rawUpper = maxDate ?: LocalDate.of(maxOf(2100, minDate?.year ?: 2100), 12, 31)
        val lower = if (rawLower.isAfter(rawUpper)) rawUpper else rawLower
        val upper = if (rawLower.isAfter(rawUpper)) rawLower else rawUpper
        val initial = (date ?: defaultDate).coerceIn(lower, upper)
        val windowWidthDp = with(LocalDensity.current) { androidx.compose.ui.platform.LocalWindowInfo.current.containerSize.width.toDp() }
        val state = rememberDatePickerState(
            initialSelectedDateMillis = initial.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli(),
            yearRange = lower.year..upper.year,
            initialDisplayMode = if (windowWidthDp < 360.dp || LocalDensity.current.fontScale >= 1.5f)
                DisplayMode.Input else DisplayMode.Picker,
            selectableDates = object : SelectableDates {
                override fun isSelectableDate(utcTimeMillis: Long): Boolean {
                    val day = Instant.ofEpochMilli(utcTimeMillis).atZone(ZoneOffset.UTC).toLocalDate()
                    return (minDate == null || !day.isBefore(minDate)) && (maxDate == null || !day.isAfter(maxDate))
                }
            },
        )
        DatePickerDialog(
            onDismissRequest = { picking = false },
            confirmButton = {
                TextButton(onClick = {
                    state.selectedDateMillis?.let {
                        onDateChange(Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate())
                    }
                    picking = false
                }, enabled = state.selectedDateMillis?.let {
                    val day = Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate()
                    !day.isBefore(lower) && !day.isAfter(upper)
                } == true) { Text(stringResource(R.string.done)) }
            },
            dismissButton = { TextButton(onClick = { picking = false }) { Text(stringResource(R.string.cancel)) } },
        ) { DatePicker(state, modifier = Modifier.verticalScroll(rememberScrollState())) }
    }
}

@Composable
fun passportLabel(state: AppState): String {
    val country = state.countriesByCode[state.data.passportCode]
    return stringResource(
        R.string.passport_label,
        country?.flag.orEmpty(),
        country?.localizedName(currentLocale()) ?: state.data.passportCode,
    )
}

@Composable
fun airlineName(airline: Airline): String = when (airline.id) {
    "CX" -> stringResource(R.string.airline_CX)
    "UO" -> stringResource(R.string.airline_UO)
    else -> airline.name
}
