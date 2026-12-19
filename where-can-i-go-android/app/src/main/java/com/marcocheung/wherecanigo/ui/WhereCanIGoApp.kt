package com.marcocheung.wherecanigo.ui

import android.app.Activity
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandHorizontally
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.shrinkHorizontally
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.ui.graphics.graphicsLayer
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.activity.compose.BackHandler
import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.key
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.AlertDialog
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.saveable.SaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.layout.onSizeChanged
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.activity.compose.LocalActivity
import androidx.window.layout.FoldingFeature
import androidx.window.layout.WindowInfoTracker
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.collapse
import androidx.compose.ui.semantics.expand
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import androidx.core.view.WindowCompat
import com.marcocheung.wherecanigo.R
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlin.math.abs
import kotlin.math.roundToInt

private enum class Destination(@param:StringRes val title: Int, @param:DrawableRes val icon: Int) {
    Overview(R.string.overview, R.drawable.ic_globe),
    Visas(R.string.my_visas, R.drawable.ic_visa),
    Travels(R.string.travels, R.drawable.ic_travel),
    Friends(R.string.friends, R.drawable.ic_group),
}

private enum class Page { Main, Profile, Settings }

@Composable
fun WhereCanIGoApp() {
    val darkTheme = isSystemInDarkTheme()
    val view = LocalView.current
    val activity = LocalActivity.current
    if (!view.isInEditMode && activity != null) {
        DisposableEffect(darkTheme, activity, view) {
            val window = activity.window
            window.isNavigationBarContrastEnforced = false
            WindowCompat.getInsetsController(window, view).apply {
                isAppearanceLightStatusBars = !darkTheme
                isAppearanceLightNavigationBars = !darkTheme
            }
            onDispose {}
        }
    }
    WhereCanIGoTheme(darkTheme) {
        val context = LocalContext.current
        val state = remember { AppState.get(context) }
        val locale = currentLocale()
        LaunchedEffect(locale) { state.ensureCountriesAsync(locale) }
        val lifecycle = LocalLifecycleOwner.current.lifecycle
        DisposableEffect(lifecycle) {
            val observer = LifecycleEventObserver { _, event ->
                if (event == Lifecycle.Event.ON_RESUME) state.refreshReferenceDate()
            }
            lifecycle.addObserver(observer)
            onDispose { lifecycle.removeObserver(observer) }
        }
        var page by rememberSaveable { mutableStateOf(Page.Main) }
        var shareBackTravelCard by rememberSaveable { mutableStateOf(false) }
        var travelCardError by rememberSaveable { mutableStateOf<String?>(null) }
        val invalidTravelCard = stringResource(R.string.travel_card_invalid)
        val readyForCards = !state.dataLoadFailed && !state.needsPassportSelection
        LaunchedEffect(state.incomingTravelCard, readyForCards) {
            if (!readyForCards) return@LaunchedEffect
            val uri = state.incomingTravelCard ?: return@LaunchedEffect
            try {
                state.pendingIncomingTravelCard = withContext(Dispatchers.IO) {
                    val bytes = context.contentResolver.openInputStream(uri)?.use(::readTravelCard)
                        ?: throw java.io.IOException("Cannot read travel card")
                    val card = TravelCardCrypto.decodeAndVerify(bytes)
                    card to SharingIdentity.current(context)?.let { TravelCardCrypto.sharerID(it.publicKey) }
                }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (failure: Exception) {
                android.util.Log.e("WhereCanIGoApp", "Cannot open incoming travel card", failure)
                travelCardError = invalidTravelCard
            } finally {
                if (state.incomingTravelCard == uri) state.incomingTravelCard = null
            }
        }
        when {
            state.dataLoadFailed -> Column(
                Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing).padding(24.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp),
            ) {
                ErrorText(stringResource(R.string.saved_data_error))
                TextButton(onClick = state::loadSavedData) { Text(stringResource(R.string.retry)) }
            }
            state.needsPassportSelection -> PassportGate(state)
            else -> {
                MainScreen(state, onOpenProfile = { page = Page.Profile }, onOpenSettings = { page = Page.Settings })
                if (page != Page.Main) {
                    androidx.compose.ui.window.Dialog(
                        onDismissRequest = { page = Page.Main },
                        properties = androidx.compose.ui.window.DialogProperties(
                            usePlatformDefaultWidth = false, decorFitsSystemWindows = false,
                        ),
                    ) {
                        when (page) {
                            Page.Profile -> ProfilePage(state) { page = Page.Main }
                            Page.Settings -> SettingsPage(state) { page = Page.Main }
                            Page.Main -> Unit
                        }
                    }
                }
                state.pendingIncomingTravelCard?.let { (card, ownID) ->
                    ReceiveTravelCardDialog(
                        state = state,
                        card = card,
                        ownID = ownID,
                        onDismiss = { state.pendingIncomingTravelCard = null },
                        onShareBack = {
                            state.pendingIncomingTravelCard = null
                            shareBackTravelCard = true
                        },
                        onError = { travelCardError = it },
                    )
                }
                if (shareBackTravelCard) {
                    TravelCardOptionsDialog(state, onDismiss = { shareBackTravelCard = false })
                }
                travelCardError?.let { message ->
                    AlertDialog(
                        onDismissRequest = { travelCardError = null },
                        title = { Text(stringResource(R.string.travel_card_error_title)) },
                        text = { Text(message) },
                        confirmButton = {
                            TextButton(onClick = { travelCardError = null }) { Text(stringResource(R.string.ok)) }
                        },
                    )
                }
            }
        }
        state.operationError?.let { message ->
            AlertDialog(
                onDismissRequest = state::clearError,
                text = { Text(stringResource(message)) },
                confirmButton = { TextButton(onClick = state::clearError) { Text(stringResource(R.string.ok)) } },
            )
        }
    }
}

/** Callbacks and state shared by the phone and wide layouts. */
private class MainActions(
    val state: AppState,
    val dice: DiceOptions,
    val destination: Destination,
    val selectedCode: String?,
    val select: (String?) -> Unit,
    val locate: (String) -> Unit,
    val openPolicy: (String) -> Unit,
    val addVisa: (String) -> Unit,
    val addVisit: (String) -> Unit,
    val addWishlist: (String) -> Unit,
    val reviewWishlist: (String) -> Unit,
    val openProfile: () -> Unit,
    val openSettings: () -> Unit,
    val panelState: SaveableStateHolder,
    val retainVisaDraft: () -> Boolean,
)

@Composable
private fun MainScreen(state: AppState, onOpenProfile: () -> Unit, onOpenSettings: () -> Unit) {
    val dice = rememberSaveable(saver = DiceOptions.Saver) { DiceOptions() }
    val activity = checkNotNull(LocalActivity.current)
    val layoutInfo by remember(activity) {
        WindowInfoTracker.getOrCreate(activity).windowLayoutInfo(activity)
    }.collectAsStateWithLifecycle(initialValue = null)
    val fold = layoutInfo?.displayFeatures?.filterIsInstance<FoldingFeature>()?.firstOrNull {
        it.isSeparating || it.occlusionType == FoldingFeature.OcclusionType.FULL
    }
    val panelState = rememberSaveableStateHolder()
    var destination by rememberSaveable { mutableStateOf(Destination.Overview) }
    var selectedCode by rememberSaveable { mutableStateOf<String?>(null) }
    var policyCode by rememberSaveable { mutableStateOf<String?>(null) }
    var flyRequest by remember { mutableStateOf<FlyRequest?>(null) }
    val camera = rememberSaveable(saver = MapCamera.Saver) { MapCamera() }
    fun showTab(tab: Destination) {
        destination = tab
        selectedCode = null
    }
    val categoryByCode by remember(state) {
        derivedStateOf { state.countries.associate { it.code to state.eligibility(it.code).category } }
    }
    val actions = MainActions(
        state = state,
        dice = dice,
        destination = destination,
        selectedCode = selectedCode,
        select = { selectedCode = it },
        locate = {
            selectedCode = it
            flyRequest = FlyRequest(it)
        },
        openPolicy = { policyCode = it },
        addVisa = {
            state.pendingAddVisaCountryCode = it
            showTab(Destination.Visas)
        },
        addVisit = {
            state.pendingAddVisitCountryCode = it; showTab(Destination.Travels)
        },
        addWishlist = {
            state.pendingAddWishlistCountryCode = it; showTab(Destination.Travels)
        },
        reviewWishlist = {
            state.pendingReviewWishlistCountryCode = it; showTab(Destination.Travels)
        },
        openProfile = onOpenProfile,
        openSettings = onOpenSettings,
        panelState = panelState,
        retainVisaDraft = { destination == Destination.Visas },
    )
    val onCountrySelected: (MapCountry) -> Unit = { selectedCode = it.code }
    BackHandler(enabled = selectedCode != null) { selectedCode = null }
    Scaffold(
        containerColor = MaterialTheme.colorScheme.surfaceContainer,
        contentWindowInsets = WindowInsets(0, 0, 0, 0),
    ) { insets ->
        BoxWithConstraints(Modifier.fillMaxSize().padding(insets)) {
            val isSideSheet = maxWidth >= 600.dp || (fold != null && fold.orientation == FoldingFeature.Orientation.VERTICAL)
            val density = LocalDensity.current
            val sideSheetWidth = if (isSideSheet) {
                val verticalFoldLeft = fold?.takeIf { it.orientation == FoldingFeature.Orientation.VERTICAL }
                    ?.bounds?.left?.takeIf { it > 0 }
                if (verticalFoldLeft != null) {
                    with(density) { (verticalFoldLeft.toDp() - 24.dp).coerceIn(320.dp, 420.dp) }
                } else {
                    minOf(412.dp, (maxWidth * 0.48f).coerceAtLeast(340.dp))
                }
            } else {
                maxWidth
            }
            PhoneContent(
                actions = actions,
                camera = camera,
                categoryByCode = categoryByCode,
                flyRequest = flyRequest,
                onCountrySelected = onCountrySelected,
                onTab = ::showTab,
                sideSheetWidth = if (isSideSheet) sideSheetWidth else null,
                modifier = Modifier.fillMaxSize().testTag(if (isSideSheet) "wide-layout" else "compact-layout"),
            )
        }
    }
    policyCode?.let { code ->
        key(code) { EntryPolicySheet(state, code) { policyCode = null } }
    }
}

@Composable
private fun AnimatedCountryCardHost(
    actions: MainActions,
    visible: Boolean,
    modifier: Modifier = Modifier,
) {
    var displayedCode by remember { mutableStateOf(actions.selectedCode) }
    SideEffect {
        if (actions.selectedCode != null) displayedCode = actions.selectedCode
    }
    AnimatedVisibility(
        visible = visible && displayedCode != null,
        modifier = modifier,
        enter = slideInVertically(spring(dampingRatio = 0.85f, stiffness = Spring.StiffnessMediumLow)) { it / 3 } +
            fadeIn(tween(200, easing = LinearOutSlowInEasing)) +
            scaleIn(tween(220, easing = FastOutSlowInEasing), initialScale = 0.94f),
        exit = slideOutVertically(tween(180, easing = FastOutLinearInEasing)) { it / 3 } +
            fadeOut(tween(140, easing = FastOutLinearInEasing)) +
            scaleOut(tween(160, easing = FastOutLinearInEasing), targetScale = 0.94f),
    ) {
        val code = displayedCode ?: return@AnimatedVisibility
        AnimatedContent(
            targetState = code,
            transitionSpec = {
                (fadeIn(tween(220, delayMillis = 40, easing = LinearOutSlowInEasing)) +
                    scaleIn(tween(240, easing = FastOutSlowInEasing), initialScale = 0.96f)) togetherWith
                    (fadeOut(tween(120, easing = FastOutLinearInEasing)) +
                        scaleOut(tween(140, easing = FastOutLinearInEasing), targetScale = 0.96f))
            },
            label = "country-card-switch",
        ) { currentCode ->
            SelectedCountryCard(actions, currentCode)
        }
    }
}

@Composable
private fun SelectedCountryCard(actions: MainActions, code: String, modifier: Modifier = Modifier) {
    CountryCard(
        actions.state,
        code,
        onOpen = { actions.openPolicy(code) },
        onAddVisa = { actions.addVisa(code) },
        onAddVisit = { actions.addVisit(code) },
        onAddWishlist = { actions.addWishlist(code) },
        onReviewWishlist = { actions.reviewWishlist(code) },
        onClose = { actions.select(null) },
        modifier = modifier,
    )
}

private val FloatingBarHeight = 64.dp
private val FloatingBarMargin = 12.dp
private val DefaultHeaderHeight = 78.dp
private val DefaultPeekContent = 120.dp

@Composable
@OptIn(ExperimentalMaterial3Api::class)
private fun PhoneContent(
    actions: MainActions,
    camera: MapCamera,
    categoryByCode: Map<String, VisaCategory>,
    flyRequest: FlyRequest?,
    onCountrySelected: (MapCountry) -> Unit,
    onTab: (Destination) -> Unit,
    modifier: Modifier = Modifier,
    sideSheetWidth: Dp? = null,
) {
    val isSideSheet = sideSheetWidth != null
    val sheetStartMargin = if (isSideSheet) 16.dp else 0.dp
    val density = LocalDensity.current
    val navInset = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val statusInset = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    val statusInsetPx = with(density) { statusInset.toPx() }
    val expandedOffset = if (isSideSheet) with(density) { (statusInset + 12.dp).toPx() } else 0f
    // Area at the bottom of the panel covered by the floating navigation bar.
    val barZone = navInset + FloatingBarMargin + FloatingBarHeight + FloatingBarMargin
    var cardHeight by remember { mutableStateOf(140.dp) }
    var headerHeight by remember { mutableStateOf(DefaultHeaderHeight) }
    var peekContent by rememberSaveable(stateSaver = DpSaver) { mutableStateOf(DefaultPeekContent) }
    val sheet = rememberSheetController()
    val peekHeightPx = with(density) { (headerHeight + peekContent + barZone).toPx() }
    SideEffect {
        if (sheet.containerHeightPx > 0f) {
            sheet.updateBounds(sheet.containerHeightPx, expandedOffset, peekHeightPx)
        }
    }
    val targetOffset = sheet.offsetFor()
    LaunchedEffect(sheet.containerHeightPx, targetOffset) {
        if (sheet.containerHeightPx <= 0f) return@LaunchedEffect
        if (!sheet.offsetAnim.value.isFinite()) {
            sheet.offsetAnim.snapTo(targetOffset)
        } else if (abs(sheet.offsetAnim.targetValue - targetOffset) > 0.5f) {
            sheet.offsetAnim.animateTo(
                targetOffset,
                spring(dampingRatio = Spring.DampingRatioNoBouncy, stiffness = Spring.StiffnessMediumLow),
            )
        }
    }
    val dragState = rememberDraggableState { delta -> sheet.applyDragDelta(delta) }
    LaunchedEffect(actions.destination) {
        if (actions.destination == Destination.Travels || actions.destination == Destination.Friends) {
            sheet.detent = PanelDetent.Expanded
        }
    }
    BackHandler(enabled = sheet.detent != PanelDetent.Peek && actions.selectedCode == null) { sheet.collapse() }
    val reportPeek = remember { { value: Dp -> if (value > 0.dp) peekContent = value } }
    val settledVisibleHeight = with(density) { (sheet.containerHeightPx - targetOffset).coerceAtLeast(0f).toDp() }
    Box(
        modifier.fillMaxSize().clipToBounds().testTag("bottom-sheet")
            .onSizeChanged { sheet.updateBounds(it.height.toFloat(), expandedOffset, peekHeightPx) },
    ) {
        WorldMap(
            camera,
            actions.selectedCode,
            categoryByCode,
            onCountrySelected,
            Modifier.fillMaxSize(),
            flyRequest = flyRequest,
            cameraBottomPadding = if (isSideSheet) {
                if (actions.selectedCode != null) cardHeight + navInset + 24.dp else navInset + 24.dp
            } else {
                settledVisibleHeight + if (actions.selectedCode != null) cardHeight + 16.dp else 12.dp
            },
            visitedCodes = actions.state.data.visitedCountryCodes,
        ) {
            AnimatedCountryCardHost(
                actions,
                visible = actions.selectedCode != null && (isSideSheet || sheet.detent != PanelDetent.Expanded),
                modifier = if (sideSheetWidth != null) {
                    Modifier.align(Alignment.BottomEnd)
                        .padding(start = sheetStartMargin + sideSheetWidth + 16.dp, end = 16.dp, bottom = navInset + 16.dp)
                        .widthIn(max = 400.dp)
                        .onSizeChanged { cardHeight = with(density) { it.height.toDp() } }
                } else {
                    val cardGapPx = with(density) { 12.dp.roundToPx() }
                    Modifier.align(Alignment.BottomCenter)
                        .padding(start = 12.dp, end = 12.dp)
                        .offset {
                            val visibleSheetPx = (sheet.containerHeightPx - sheet.currentOffset()).coerceAtLeast(0f)
                            IntOffset(0, -(visibleSheetPx.roundToInt() + cardGapPx))
                        }
                        .onSizeChanged { cardHeight = with(density) { it.height.toDp() } }
                },
            )
        }
        val sheetHeight = with(density) { (sheet.containerHeightPx - expandedOffset).coerceAtLeast(0f).toDp() }
        val topStatusPadding by remember(isSideSheet, statusInsetPx) {
            derivedStateOf {
                if (isSideSheet || statusInsetPx <= 0f) 0.dp
                else with(density) { (statusInsetPx - sheet.currentOffset()).coerceAtLeast(0f).toDp() }
            }
        }
        val sheetCorner by remember(isSideSheet, statusInsetPx) {
            derivedStateOf {
                if (isSideSheet || statusInsetPx <= 0f) 28.dp
                else {
                    val expandedFraction = (1f - (sheet.currentOffset() / statusInsetPx)).coerceIn(0f, 1f)
                    28.dp * (1f - expandedFraction)
                }
            }
        }
        val sheetShape = RoundedCornerShape(topStart = sheetCorner, topEnd = sheetCorner)
        if (sheet.containerHeightPx > 0f) Column(
            (if (sideSheetWidth != null) {
                Modifier.align(Alignment.TopStart).padding(start = sheetStartMargin).width(sideSheetWidth)
            } else {
                Modifier.align(Alignment.TopCenter).fillMaxWidth()
            })
                .height(sheetHeight)
                .offset { IntOffset(0, sheet.currentOffset().roundToInt()) }
                .shadow(8.dp, sheetShape, clip = false)
                .clip(sheetShape)
                .background(MaterialTheme.colorScheme.surfaceContainer)
                .padding(top = topStatusPadding)
                .nestedScroll(sheet.nestedScrollConnection)
                .testTag("sheet-panel"),
        ) {
            val handleLabel = stringResource(R.string.sheet_drag_handle)
            val detentLabel = stringResource(when (sheet.detent) {
                PanelDetent.Peek -> R.string.sheet_peek
                PanelDetent.Half -> R.string.sheet_half
                PanelDetent.Expanded -> R.string.sheet_expanded
            })
            Column(
                Modifier.fillMaxWidth()
                    .draggable(
                        state = dragState,
                        orientation = Orientation.Vertical,
                        onDragStopped = { velocity -> sheet.settleWithVelocity(velocity) },
                    )
                    .onSizeChanged { headerHeight = with(density) { it.height.toDp() } },
            ) {
                Box(
                    Modifier.fillMaxWidth().padding(top = 10.dp, bottom = 8.dp).clickable { sheet.cycleDetent() }
                        .semantics {
                            contentDescription = handleLabel
                            stateDescription = detentLabel
                            collapse { sheet.detent = PanelDetent.Peek; true }
                            expand { sheet.detent = PanelDetent.Expanded; true }
                        }.testTag("sheet-handle"),
                    contentAlignment = Alignment.Center,
                ) {
                    Box(
                        Modifier.size(width = 32.dp, height = 4.dp).clip(CircleShape)
                            .background(MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.4f)),
                    )
                }
                SheetHeader(
                    actions.state, actions.dice,
                    onDicePicked = { actions.locate(it); sheet.detent = PanelDetent.Peek },
                    onOpenProfile = actions.openProfile,
                    onOpenSettings = actions.openSettings,
                )
            }
            CompositionLocalProvider(
                LocalSheetBottomPadding provides barZone,
                LocalPeekContentReporter provides reportPeek,
            ) {
                PanelContent(
                    actions,
                    onLocate = { actions.locate(it); sheet.detent = PanelDetent.Peek },
                    modifier = Modifier.weight(1f),
                )
            }
        }
        if (sideSheetWidth != null) {
            Box(
                Modifier.align(Alignment.BottomStart)
                    .padding(start = sheetStartMargin, bottom = navInset + FloatingBarMargin)
                    .width(sideSheetWidth),
                contentAlignment = Alignment.Center,
            ) {
                FloatingNavBar(
                    selected = actions.destination,
                    onSelect = onTab,
                    modifier = Modifier.padding(horizontal = 12.dp),
                )
            }
        } else {
            FloatingNavBar(
                selected = actions.destination,
                onSelect = onTab,
                modifier = Modifier.align(Alignment.BottomCenter)
                    .padding(bottom = navInset + FloatingBarMargin, start = 16.dp, end = 16.dp),
            )
        }
    }
}

/**
 * Material 3 Expressive style floating navigation bar: a compact pill that floats over the
 * panel; the selected destination expands into a tonal pill showing icon and label.
 */
@Composable
private fun FloatingNavBar(selected: Destination, onSelect: (Destination) -> Unit, modifier: Modifier = Modifier) {
    Surface(
        modifier = modifier.height(FloatingBarHeight),
        shape = CircleShape,
        color = listItemColor(),
        border = androidx.compose.foundation.BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.6f)),
        shadowElevation = 4.dp,
        tonalElevation = 0.dp,
    ) {
        Row(
            Modifier.fillMaxHeight()
                .selectableGroup()
                .padding(6.dp),
            horizontalArrangement = Arrangement.spacedBy(4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Destination.entries.forEach { item ->
                val isSelected = item == selected
                val title = stringResource(item.title)
                val container by animateColorAsState(
                    if (isSelected) MaterialTheme.colorScheme.primaryContainer else Color.Transparent,
                    animationSpec = tween(200),
                    label = "nav-container",
                )
                val content by animateColorAsState(
                    if (isSelected) MaterialTheme.colorScheme.onPrimaryContainer else MaterialTheme.colorScheme.onSurfaceVariant,
                    animationSpec = tween(200),
                    label = "nav-content",
                )
                Row(
                    Modifier
                        .fillMaxHeight()
                        .widthIn(min = 48.dp)
                        .clip(CircleShape)
                        .background(container)
                        .selectable(selected = isSelected, role = Role.Tab, onClick = { onSelect(item) })
                        .padding(horizontal = if (isSelected) 16.dp else 13.dp)
                        .semantics { if (!isSelected) contentDescription = title }
                        .testTag("tab-${item.name}"),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.Center,
                ) {
                    AnimatedNavIcon(item, isSelected, content)
                    AnimatedVisibility(
                        visible = isSelected,
                        enter = expandHorizontally(tween(220, easing = FastOutSlowInEasing)) +
                            fadeIn(tween(180, delayMillis = 40, easing = LinearOutSlowInEasing)),
                        exit = shrinkHorizontally(tween(180, easing = FastOutLinearInEasing)) +
                            fadeOut(tween(100, easing = FastOutLinearInEasing)),
                    ) {
                        Row {
                            Spacer(Modifier.width(8.dp))
                            Text(
                                title,
                                style = MaterialTheme.typography.labelLarge,
                                fontWeight = FontWeight.SemiBold,
                                color = content,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun PanelContent(
    actions: MainActions,
    modifier: Modifier = Modifier,
    onLocate: (String) -> Unit = actions.locate,
) {
    AnimatedContent(
        targetState = actions.destination,
        modifier = modifier.fillMaxSize(),
        transitionSpec = {
            val direction = if (targetState.ordinal > initialState.ordinal) 1 else -1
            (slideInHorizontally(tween(200, easing = FastOutSlowInEasing)) { direction * it / 12 } +
                fadeIn(tween(180, easing = LinearOutSlowInEasing))) togetherWith
                fadeOut(tween(100, easing = FastOutLinearInEasing))
        },
        label = "tab-content",
    ) { destination ->
      actions.panelState.SaveableStateProvider("panel-${destination.name}") {
        Box(Modifier.fillMaxSize()) {
            when (destination) {
                Destination.Overview -> if (actions.state.loadError) {
                    val locale = currentLocale()
                    Column(Modifier.padding(20.dp).testTag("content-Overview")) {
                        ErrorText(stringResource(R.string.entry_data_error))
                        TextButton(onClick = { actions.state.ensureCountries(locale) }) { Text(stringResource(R.string.retry)) }
                    }
                } else {
                    OverviewTab(actions.state, onOpenPolicy = actions.openPolicy, onLocate = onLocate,
                        onAddVisit = actions.addVisit, onWishlist = { code ->
                            if (actions.state.data.plannedTripRecords.any { it.countryCode == code }) actions.reviewWishlist(code)
                            else actions.addWishlist(code)
                        })
                }
                Destination.Visas -> MyVisasTab(actions.state, actions.retainVisaDraft)
                Destination.Travels -> TravelsTab(actions.state)
                Destination.Friends -> FriendsTab(actions.state)
            }
        }
      }
    }
}

/**
 * Destination icon that plays a short, characterful motion when its tab becomes selected:
 * the globe spins, the visa card pops, and the plane flies off and lands again.
 */
@Composable
private fun AnimatedNavIcon(item: Destination, selected: Boolean, tint: Color, modifier: Modifier = Modifier) {
    val rotation = remember { Animatable(0f) }
    val scale = remember { Animatable(1f) }
    val travel = remember { Animatable(0f) }
    val alpha = remember { Animatable(1f) }
    var wasSelected by remember { mutableStateOf(selected) }
    LaunchedEffect(selected) {
        val play = selected && !wasSelected
        wasSelected = selected
        if (!play) {
            rotation.snapTo(0f); scale.snapTo(1f); travel.snapTo(0f); alpha.snapTo(1f)
            return@LaunchedEffect
        }
        when (item) {
            Destination.Overview -> {
                rotation.snapTo(0f)
                rotation.animateTo(360f, tween(900, easing = FastOutSlowInEasing))
                rotation.snapTo(0f)
            }
            Destination.Visas -> {
                scale.animateTo(1.35f, spring(dampingRatio = Spring.DampingRatioNoBouncy, stiffness = Spring.StiffnessMedium))
                scale.animateTo(1f, spring(dampingRatio = Spring.DampingRatioMediumBouncy, stiffness = Spring.StiffnessLow))
            }
            Destination.Travels -> {
                coroutineScope {
                    launch { travel.animateTo(1f, tween(240, easing = FastOutLinearInEasing)) }
                    launch { alpha.animateTo(0f, tween(240, easing = FastOutLinearInEasing)) }
                }
                travel.snapTo(-1f)
                coroutineScope {
                    launch { travel.animateTo(0f, spring(dampingRatio = 0.7f, stiffness = Spring.StiffnessMediumLow)) }
                    launch { alpha.animateTo(1f, tween(180)) }
                }
            }
            Destination.Friends -> {
                scale.animateTo(1.28f, spring(dampingRatio = Spring.DampingRatioNoBouncy, stiffness = Spring.StiffnessMedium))
                scale.animateTo(1f, spring(dampingRatio = Spring.DampingRatioMediumBouncy, stiffness = Spring.StiffnessLow))
            }
        }
    }
    AppIcon(
        item.icon,
        modifier.size(22.dp).graphicsLayer {
            rotationY = rotation.value
            cameraDistance = 12f * density
            scaleX = scale.value
            scaleY = scale.value
            val distance = 22.dp.toPx() * 1.4f
            translationX = travel.value * distance
            translationY = -travel.value * distance
            this.alpha = alpha.value
        },
        tint = tint,
    )
}
