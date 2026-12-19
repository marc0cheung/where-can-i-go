package com.marcocheung.wherecanigo.ui

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.collapse
import androidx.compose.ui.semantics.expand
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.marcocheung.wherecanigo.R

/** Dice options, kept for the process like the iOS `@State` in ContentView. */
@Stable
class DiceOptions {
    var continents by mutableStateOf(emptySet<Continent>())
    var airlines by mutableStateOf(emptySet<String>())
    var includeAll by mutableStateOf(false)

    companion object {
        val Saver = listSaver<DiceOptions, Any>(
            save = { listOf(it.continents.joinToString(",") { continent -> continent.name }, it.includeAll) + it.airlines.toList() },
            restore = { saved ->
                runCatching {
                    DiceOptions().apply {
                        val continentsRaw = saved[0] as String
                        continents = continentsRaw.split(",").filter(String::isNotEmpty).map(Continent::valueOf).toSet()
                        includeAll = saved[1] as Boolean
                        airlines = saved.drop(2).filterIsInstance<String>().toSet()
                    }
                }.getOrElse { DiceOptions() }
            },
        )
    }
}

@Composable
fun SheetHeader(
    state: AppState,
    dice: DiceOptions,
    onDicePicked: (String) -> Unit,
    onOpenProfile: () -> Unit,
    onOpenSettings: () -> Unit,
    modifier: Modifier = Modifier,
) {
    var diceMenu by rememberSaveable { mutableStateOf(false) }
    Column(modifier) {
        Row(
            Modifier.fillMaxWidth().padding(start = 20.dp, end = 12.dp, top = 0.dp, bottom = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.app_title), style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                Text(
                    passportLabel(state),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.testTag("passport-label"),
                )
            }
            DiceButton(state, dice, diceMenu, { diceMenu = it }, onDicePicked)
            Spacer(Modifier.width(8.dp))
            ProfileButton(onOpenProfile, onOpenSettings)
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun DiceButton(state: AppState, dice: DiceOptions, menu: Boolean, onMenuChange: (Boolean) -> Unit, onPicked: (String) -> Unit) {
    var noMatch by rememberSaveable { mutableStateOf(false) }
    var airlineError by rememberSaveable { mutableStateOf(false) }
    var expandedSection by rememberSaveable { mutableStateOf<String?>(null) }
    var everOpened by remember { mutableStateOf(false) }
    if (menu) everOpened = true
    LaunchedEffect(menu) { if (!menu) expandedSection = null }
    val badge = dice.continents.size + dice.airlines.size
    val description = stringResource(R.string.random_country)
    val optionsDescription = stringResource(R.string.dice_options)
    val continentLabels = dice.continents.map { stringResource(it.label) }
    val airlineLabels = state.airlines.orEmpty().filter { it.id in dice.airlines }.map { airlineName(it) }
    val selectedOptions = buildList {
        add(if (dice.continents.isEmpty()) stringResource(R.string.all_continents) else continentLabels.joinToString())
        add(if (dice.airlines.isEmpty()) stringResource(R.string.no_airline_restriction) else airlineLabels.joinToString())
        add(stringResource(if (dice.includeAll) R.string.include_all_requirements else R.string.accessible_only))
    }.joinToString(", ")
    fun roll() {
        val airlines = state.airlines ?: run { airlineError = true; return }
        val destinations = airlines.filter { it.id in dice.airlines }.flatMap { it.destinationCountryCodes }.toSet()
        val eligible = state.countries.filter { country ->
            country.code != state.data.passportCode &&
                (dice.continents.isEmpty() || Continent.of(country.code) in dice.continents) &&
                (dice.airlines.isEmpty() || country.code in destinations) &&
                (dice.includeAll || state.eligibility(country.code).isAccessible)
        }
        val picked = eligible.randomOrNull() ?: run { noMatch = true; return }
        onPicked(picked.code)
    }
    val diceTint by animateColorAsState(
        if (dice.includeAll) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface,
        animationSpec = tween(200),
        label = "dice-tint",
    )
    Box {
        Surface(
            shape = CircleShape,
            color = MaterialTheme.colorScheme.surfaceContainerHigh,
            modifier = Modifier.size(56.dp).clip(CircleShape)
                .combinedClickable(onClick = ::roll, onLongClickLabel = optionsDescription, onLongClick = { onMenuChange(true) })
                .semantics { contentDescription = description; stateDescription = selectedOptions }
                .testTag("dice-button"),
        ) {
            Box(contentAlignment = Alignment.Center) {
                AppIcon(
                    R.drawable.ic_dice,
                    Modifier.size(28.dp),
                    tint = diceTint,
                )
            }
        }
        AnimatedVisibility(
            visible = badge > 0,
            enter = scaleIn(tween(180)) + fadeIn(tween(180)),
            exit = scaleOut(tween(140)) + fadeOut(tween(140)),
            modifier = Modifier.align(Alignment.TopEnd).offset(x = 4.dp, y = (-4).dp),
        ) {
            Box(
                Modifier.size(18.dp).clip(CircleShape).background(MaterialTheme.colorScheme.primary),
                contentAlignment = Alignment.Center,
            ) {
                AnimatedContent(
                    targetState = badge,
                    transitionSpec = { fadeIn(tween(150)) togetherWith fadeOut(tween(100)) },
                    label = "dice-badge",
                ) { count ->
                    Text("$count", color = MaterialTheme.colorScheme.onPrimary, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                }
            }
        }
        if (everOpened) AppDropdownMenu(expanded = menu, onDismissRequest = { onMenuChange(false) }, modifier = Modifier.testTag("dice-menu")) {
            DiceSection(
                stringResource(R.string.continent), R.drawable.ic_globe,
                expandedSection == "continent", "dice-continent",
            ) { expandedSection = if (expandedSection == "continent") null else "continent" }
            AnimatedVisibility(expandedSection == "continent") {
                Column {
                    SelectableMenuItem(stringResource(R.string.all_continents), dice.continents.isEmpty(), onClick = { dice.continents = emptySet() })
                    Continent.entries.forEach { continent ->
                        SelectableMenuItem(stringResource(continent.label), continent in dice.continents, onClick = {
                            dice.continents = if (continent in dice.continents) dice.continents - continent else dice.continents + continent
                        })
                    }
                }
            }
            DiceSection(
                stringResource(R.string.airlines), R.drawable.ic_travel,
                expandedSection == "airlines", "dice-airlines",
            ) { expandedSection = if (expandedSection == "airlines") null else "airlines" }
            val airlines = state.airlines.orEmpty()
            AnimatedVisibility(expandedSection == "airlines") {
                Column {
                    if (airlines.isNotEmpty()) {
                        SelectableMenuItem(stringResource(R.string.no_airline_restriction), dice.airlines.isEmpty(), onClick = { dice.airlines = emptySet() })
                        val allIds = airlines.map { it.id }.toSet()
                        SelectableMenuItem(stringResource(R.string.all_airlines), dice.airlines.containsAll(allIds), onClick = {
                            dice.airlines = if (dice.airlines.containsAll(allIds)) emptySet() else allIds
                        })
                        airlines.forEach { airline ->
                            SelectableMenuItem(airlineName(airline), airline.id in dice.airlines, onClick = {
                                dice.airlines = if (airline.id in dice.airlines) dice.airlines - airline.id else dice.airlines + airline.id
                            })
                        }
                    } else {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.airline_unavailable)) },
                            onClick = { onMenuChange(false); airlineError = true },
                        )
                    }
                }
            }
            HorizontalDivider(Modifier.padding(horizontal = 16.dp, vertical = 8.dp))
            SelectableMenuItem(stringResource(R.string.accessible_only), !dice.includeAll, onClick = { dice.includeAll = !dice.includeAll })
            SelectableMenuItem(stringResource(R.string.include_all_requirements), dice.includeAll, onClick = { dice.includeAll = !dice.includeAll })
        }
    }
    if (noMatch) {
        val close = { noMatch = false }
        AlertDialog(
            onDismissRequest = close,
            title = { Text(stringResource(R.string.no_matching_countries)) },
            text = { Text(stringResource(R.string.dice_no_match)) },
            confirmButton = {
                Column(horizontalAlignment = Alignment.End) {
                    if (dice.continents.isNotEmpty()) {
                        TextButton(onClick = { dice.continents = emptySet(); close() }) { Text(stringResource(R.string.all_continents)) }
                    }
                    if (dice.airlines.isNotEmpty()) {
                        TextButton(onClick = { dice.airlines = emptySet(); close() }) {
                            Text(stringResource(R.string.remove_airline_restriction))
                        }
                    }
                    TextButton(onClick = close) { Text(stringResource(R.string.ok)) }
                }
            },
        )
    }
    if (airlineError) {
        AlertDialog(
            onDismissRequest = { airlineError = false },
            title = { Text(stringResource(R.string.airline_unavailable)) },
            text = { Text(stringResource(R.string.airline_unavailable_body)) },
            confirmButton = { TextButton(onClick = { airlineError = false }) { Text(stringResource(R.string.ok)) } },
        )
    }
}

@Composable
private fun DiceSection(text: String, icon: Int, expanded: Boolean, tag: String, onClick: () -> Unit) {
    val rotation = animateFloatAsState(
        if (expanded) 180f else 0f,
        animationSpec = tween(200, easing = FastOutSlowInEasing),
        label = "dice-section-arrow",
    )
    DropdownMenuItem(
        text = { Text(text, fontWeight = FontWeight.Medium) },
        leadingIcon = { AppIcon(icon) },
        trailingIcon = {
            AppIcon(R.drawable.ic_dropdown, Modifier.size(20.dp).graphicsLayer { rotationZ = rotation.value })
        },
        onClick = onClick,
        modifier = Modifier.testTag(tag).semantics {
            if (expanded) {
                collapse { onClick(); true }
            } else {
                expand { onClick(); true }
            }
        },
    )
}

@Composable
private fun ProfileButton(onOpenProfile: () -> Unit, onOpenSettings: () -> Unit) {
    var menu by rememberSaveable { mutableStateOf(false) }
    var everOpened by remember { mutableStateOf(false) }
    val description = stringResource(R.string.profile)
    val profile = AppState.get(androidx.compose.ui.platform.LocalContext.current).profile
    Box {
        Surface(
            onClick = { everOpened = true; menu = true },
            shape = CircleShape,
            color = MaterialTheme.colorScheme.surfaceContainerHigh,
            modifier = Modifier.size(56.dp).testTag("profile-button")
                .semantics { contentDescription = description },
        ) {
            Box(contentAlignment = Alignment.Center) { Avatar(40, profile.photoData) }
        }
        if (everOpened) AppDropdownMenu(expanded = menu, onDismissRequest = { menu = false }, modifier = Modifier.widthIn(max = 248.dp).testTag("profile-menu")) {
            DropdownMenuItem(
                text = {
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(profile.name.ifBlank { stringResource(R.string.your_profile) }, fontWeight = FontWeight.SemiBold,
                            maxLines = 2, overflow = TextOverflow.Ellipsis)
                        Text(stringResource(R.string.edit_profile), color = MaterialTheme.colorScheme.onSurfaceVariant,
                            style = MaterialTheme.typography.bodySmall)
                    }
                },
                leadingIcon = { Avatar(40, profile.photoData) },
                onClick = { menu = false; onOpenProfile() },
                contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
                modifier = Modifier.heightIn(min = 80.dp).testTag("menu-profile"),
            )
            HorizontalDivider(Modifier.padding(horizontal = 16.dp, vertical = 8.dp))
            DropdownMenuItem(
                text = { Text(stringResource(R.string.settings)) },
                leadingIcon = { AppIcon(R.drawable.ic_settings) },
                onClick = { menu = false; onOpenSettings() },
                contentPadding = PaddingValues(horizontal = 16.dp, vertical = 8.dp),
                modifier = Modifier.testTag("menu-settings"),
            )
        }
    }
}
