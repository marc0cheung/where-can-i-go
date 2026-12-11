package com.marcocheung.wherecanigo.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.marcocheung.wherecanigo.R

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Page(title: String, onBack: () -> Unit, tag: String, content: @Composable () -> Unit) {
    BackHandler(onBack = onBack)
    Scaffold(
        modifier = Modifier.testTag(tag),
        topBar = {
            TopAppBar(
                title = { Text(title, fontWeight = FontWeight.SemiBold) },
                navigationIcon = {
                    IconButton(onClick = onBack, modifier = Modifier.testTag("page-back")) {
                        AppIcon(R.drawable.ic_close)
                    }
                },
            )
        },
    ) { padding -> Box(Modifier.padding(padding).fillMaxSize()) { content() } }
}

@Composable
fun ProfilePage(state: AppState, onBack: () -> Unit) {
    ProfileEditorPage(state, onBack)
}

@Composable
fun SettingsPage(state: AppState, onBack: () -> Unit) {
    AppSettingsPage(state, onBack)
}

/** First-launch gate: passport picker, then the Before You Travel notice. */
@Composable
fun PassportGate(state: AppState) {
    var picked by rememberSaveable { mutableStateOf<String?>(null) }
    Surface(Modifier.fillMaxSize().testTag("passport-gate"), color = MaterialTheme.colorScheme.surfaceContainer) {
        Box(Modifier.safeDrawingPadding(), contentAlignment = Alignment.TopCenter) {
            Box(Modifier.widthIn(max = 560.dp)) {
                AnimatedContent(
                    targetState = picked,
                    transitionSpec = {
                        val forward = targetState != null
                        val dir = if (forward) 1 else -1
                        (slideInHorizontally(tween(300, easing = FastOutSlowInEasing)) { dir * it / 5 } +
                            fadeIn(tween(200, delayMillis = 60, easing = LinearOutSlowInEasing))) togetherWith
                            (slideOutHorizontally(tween(240, easing = FastOutLinearInEasing)) { -dir * it / 5 } +
                                fadeOut(tween(100, easing = FastOutLinearInEasing)))
                    },
                    label = "passport-gate-step",
                ) { code ->
                    if (code == null) {
                        PassportPicker(state, initial = null, showWelcome = true) { picked = it }
                    } else {
                        BeforeYouTravel { state.completePassportSelection(code) }
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun PassportPicker(state: AppState, initial: String?, showWelcome: Boolean, onUse: (String) -> Unit) {
    val locale = currentLocale()
    var search by rememberSaveable { mutableStateOf("") }
    var selected by rememberSaveable { mutableStateOf(initial) }
    val (supported, others) = remember(state.countries, search, locale) {
        state.countries.filter { it.matches(search.trim(), locale) }.partition { it.code in SupportedPassports }
    }
    Column(Modifier.fillMaxSize()) {
        LazyColumn(Modifier.weight(1f).selectableGroup(), contentPadding = PaddingValues(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(GroupedListGap)) {
            if (showWelcome) item(key = "welcome") {
                Column(Modifier.padding(vertical = 16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(stringResource(R.string.welcome), style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)
                    Text(stringResource(R.string.select_passport_prompt), color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            stickyHeader(key = "search") {
                Surface(color = MaterialTheme.colorScheme.surfaceContainer) {
                    PickerSearchField(search, { search = it }, Modifier.padding(vertical = 8.dp).testTag("country-search"))
                }
            }
            if (supported.isEmpty() && others.isEmpty()) item {
                EmptyState(R.drawable.ic_search, stringResource(R.string.no_matching_countries))
            }
            if (supported.isNotEmpty()) item(key = "h1") { PickerHeader(stringResource(R.string.supported_passports)) }
            itemsIndexed(supported, key = { _, country -> country.code }) { index, country ->
                PickerCountryRow(country, index, supported.size, "passport-${country.code}", selected == country.code) { selected = country.code }
            }
            if (others.isNotEmpty()) item(key = "h2") { PickerHeader(stringResource(R.string.more_to_come)) }
            itemsIndexed(others, key = { _, country -> country.code }) { index, country ->
                PickerCountryRow(country, index, others.size, "passport-${country.code}", selected = false, enabled = false) {}
            }
        }
        Button(
            onClick = { selected?.let(onUse) },
            enabled = selected in SupportedPassports,
            modifier = Modifier.fillMaxWidth().padding(16.dp).heightIn(min = 50.dp).testTag("use-passport"),
            shape = MaterialTheme.shapes.extraLarge,
        ) { Text(stringResource(R.string.use_this_passport), fontWeight = FontWeight.Bold) }
    }
}

@Composable
private fun PickerHeader(text: String) {
    SectionLabel(text, Modifier.padding(top = 16.dp))
}

@Composable
private fun BeforeYouTravel(onAccept: () -> Unit) {
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(24.dp).testTag("before-you-travel"),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(20.dp),
    ) {
        Spacer(Modifier.height(40.dp))
        AppIcon(R.drawable.ic_warning, Modifier.size(56.dp), tint = WarningOrange)
        Text(stringResource(R.string.before_you_travel), fontSize = 26.sp, fontWeight = FontWeight.Bold)
        Text(stringResource(R.string.travel_warning_body), textAlign = TextAlign.Center, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Spacer(Modifier.height(12.dp))
        Button(
            onClick = onAccept,
            modifier = Modifier.fillMaxWidth().heightIn(min = 50.dp).testTag("i-understand"),
            shape = MaterialTheme.shapes.extraLarge,
        ) { Text(stringResource(R.string.i_understand), fontWeight = FontWeight.Bold) }
    }
}

@Composable
fun CountryCard(
    state: AppState,
    code: String,
    onOpen: () -> Unit,
    onAddVisa: () -> Unit,
    onAddVisit: () -> Unit,
    onAddWishlist: () -> Unit,
    onReviewWishlist: () -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val locale = currentLocale()
    val country = state.countriesByCode[code] ?: return
    val eligibility = state.eligibility(code)
    val source = eligibility.sourceVisa
    val entry = state.data.defaultVisas.firstOrNull { it.countryCode == code }
    var menu by remember(code) { mutableStateOf(false) }
    val name = country.localizedName(locale)
    Surface(
        onClick = onOpen,
        modifier = modifier.widthIn(max = 480.dp).fillMaxWidth()
            .animateContentSize(spring(dampingRatio = Spring.DampingRatioNoBouncy, stiffness = Spring.StiffnessMediumLow))
            .testTag("country-card"),
        shape = groupedShape(0, 1),
        color = listItemColor(),
        contentColor = MaterialTheme.colorScheme.onSurface,
        shadowElevation = 4.dp,
    ) {
        Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(GroupedListGap)) {
          Row(verticalAlignment = Alignment.CenterVertically) {
            Text(country.flag, fontSize = 28.sp)
            Spacer(Modifier.width(8.dp))
            Text(name, Modifier.weight(1f), style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
            Box {
                IconButton(onClick = { menu = true }, modifier = Modifier.testTag("country-actions")) {
                    androidx.compose.material3.Icon(painter = androidx.compose.ui.res.painterResource(R.drawable.ic_more),
                        contentDescription = stringResource(R.string.country_actions))
                }
                AppDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    val hasPlans = state.data.plannedTripRecords.any { it.countryCode == code }
                    androidx.compose.material3.DropdownMenuItem(
                        text = { Text(stringResource(if (hasPlans) R.string.review_wishlist else R.string.add_wishlist)) },
                        leadingIcon = { AppIcon(if (hasPlans) R.drawable.ic_favorite_filled else R.drawable.ic_favorite) },
                        onClick = { menu = false; if (hasPlans) onReviewWishlist() else onAddWishlist() },
                        modifier = Modifier.testTag("card-wishlist"),
                    )
                    androidx.compose.material3.DropdownMenuItem(
                        text = { Text(stringResource(R.string.log_visit)) },
                        leadingIcon = { AppIcon(R.drawable.ic_add_location) },
                        onClick = { menu = false; onAddVisit() },
                        modifier = Modifier.testTag("card-log-visit"),
                    )
                    if (eligibility.category == VisaCategory.VisaRequired) {
                        androidx.compose.material3.DropdownMenuItem(
                            text = { Text(stringResource(R.string.add_visa)) },
                            leadingIcon = { AppIcon(R.drawable.ic_add) },
                            onClick = { menu = false; onAddVisa() },
                            modifier = Modifier.testTag("card-add-visa"),
                        )
                    }
                    androidx.compose.material3.DropdownMenuItem(
                        text = { Text(stringResource(R.string.search_on, state.searchEngine.displayName)) },
                        leadingIcon = { AppIcon(R.drawable.ic_search) },
                        onClick = {
                            menu = false
                            state.searchCountry(name)
                        },
                    )
                }
            }
            IconButton(onClick = onClose, modifier = Modifier.testTag("country-close")) {
                androidx.compose.material3.Icon(painter = androidx.compose.ui.res.painterResource(R.drawable.ic_close),
                    contentDescription = stringResource(R.string.close))
            }
          }
          androidx.compose.material3.HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.7f))
          Column(Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 4.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
              val title = if (source?.coverage == VisaCoverage.SchengenArea) {
                  stringResource(R.string.schengen_issued_by, state.countriesByCode[source.countryCode]?.localizedName(locale) ?: source.countryCode)
              } else stringResource(eligibility.category.label)
              Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                  Surface(shape = androidx.compose.foundation.shape.CircleShape, color = eligibility.category.color) {
                      Spacer(Modifier.size(10.dp))
                  }
                  Text(title, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold)
              }
              (source?.duration ?: entry?.duration)?.takeIf { it.isNotEmpty() }?.let {
                  Text(it, color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodySmall)
              }
              source?.let {
                  Text(stringResource(R.string.expires, formatDate(it.expiryDate)), color = it.expiryColor(state.referenceDate), style = MaterialTheme.typography.labelSmall)
              }
          }
        }
    }
}
