package com.marcocheung.wherecanigo.ui

import android.app.Activity
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.SizeTransform
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.lerp
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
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
import androidx.compose.runtime.Stable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.withFrameNanos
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
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.Placeable
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.layoutId
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.res.painterResource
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
        LaunchedEffect(state) { withContext(Dispatchers.IO) { state.friendStore } }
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
                val openProfile = remember { { page = Page.Profile } }
                val openSettings = remember { { page = Page.Settings } }
                MainScreen(state, onOpenProfile = openProfile, onOpenSettings = openSettings)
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
@Stable
private class MainActions(
    val state: AppState,
    val dice: DiceOptions,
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
    val currentDestination by rememberUpdatedState(destination)
    val currentOpenProfile by rememberUpdatedState(onOpenProfile)
    val currentOpenSettings by rememberUpdatedState(onOpenSettings)
    val onTab: (Destination) -> Unit = remember {
        { tab ->
            destination = tab
            selectedCode = null
        }
    }
    val categoryByCode by remember(state) {
        derivedStateOf { state.countries.associate { it.code to state.eligibility(it.code).category } }
    }
    val actions = remember(state, dice, panelState) {
        MainActions(
            state = state,
            dice = dice,
            select = { selectedCode = it },
            locate = {
                selectedCode = it
                flyRequest = FlyRequest(it)
            },
            openPolicy = { policyCode = it },
            addVisa = {
                state.pendingAddVisaCountryCode = it
                onTab(Destination.Visas)
            },
            addVisit = {
                state.pendingAddVisitCountryCode = it
                onTab(Destination.Travels)
            },
            addWishlist = {
                state.pendingAddWishlistCountryCode = it
                onTab(Destination.Travels)
            },
            reviewWishlist = {
                state.pendingReviewWishlistCountryCode = it
                onTab(Destination.Travels)
            },
            openProfile = { currentOpenProfile() },
            openSettings = { currentOpenSettings() },
            panelState = panelState,
            retainVisaDraft = { currentDestination == Destination.Visas },
        )
    }
    val onCountrySelected: (MapCountry) -> Unit = remember { { selectedCode = it.code } }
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
                destination = destination,
                selectedCode = selectedCode,
                camera = camera,
                categoryByCode = categoryByCode,
                flyRequest = flyRequest,
                onCountrySelected = onCountrySelected,
                onTab = onTab,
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
    selectedCode: String?,
    visible: Boolean,
    modifier: Modifier = Modifier,
) {
    var displayedCode by remember { mutableStateOf(selectedCode) }
    SideEffect {
        if (selectedCode != null) displayedCode = selectedCode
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
                        scaleOut(tween(140, easing = FastOutLinearInEasing), targetScale = 0.96f)) using
                    SizeTransform(clip = false)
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
private val NavBarSpring = spring<Float>(dampingRatio = Spring.DampingRatioNoBouncy, stiffness = 550f)

@Composable
@OptIn(ExperimentalMaterial3Api::class)
private fun PhoneContent(
    actions: MainActions,
    destination: Destination,
    selectedCode: String?,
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
    LaunchedEffect(destination) {
        if (destination == Destination.Travels || destination == Destination.Friends) {
            sheet.detent = PanelDetent.Expanded
        }
    }
    BackHandler(enabled = sheet.detent != PanelDetent.Peek && selectedCode == null) { sheet.collapse() }
    val reportPeek = remember { { value: Dp -> if (value > 0.dp) peekContent = value } }
    val onHeaderSizeChanged = remember(density) { { heightPx: Int -> headerHeight = with(density) { heightPx.toDp() } } }
    val onLocateFromPanel: (String) -> Unit = remember(actions, sheet) {
        { code ->
            actions.locate(code)
            sheet.detent = PanelDetent.Peek
        }
    }
    val settledVisibleHeight = with(density) { (sheet.containerHeightPx - targetOffset).coerceAtLeast(0f).toDp() }
    var lastNonExpandedHeight by remember { mutableStateOf(0.dp) }
    if (sheet.containerHeightPx > 0f && (isSideSheet || sheet.detent != PanelDetent.Expanded)) {
        lastNonExpandedHeight = settledVisibleHeight
    }
    val mapVisibleHeight = when {
        isSideSheet -> settledVisibleHeight
        lastNonExpandedHeight > 0.dp -> lastNonExpandedHeight
        else -> settledVisibleHeight
    }
    val isMapOccluded: () -> Boolean = remember(isSideSheet, sheet) {
        { !isSideSheet && sheet.containerHeightPx > 0f && sheet.currentOffset() <= 0.5f }
    }
    Box(
        modifier.fillMaxSize().clipToBounds().testTag("bottom-sheet")
            .onSizeChanged { sheet.updateBounds(it.height.toFloat(), expandedOffset, peekHeightPx) },
    ) {
        WorldMap(
            camera,
            selectedCode,
            categoryByCode,
            onCountrySelected,
            Modifier.fillMaxSize(),
            flyRequest = flyRequest,
            cameraBottomPadding = if (isSideSheet) {
                if (selectedCode != null) cardHeight + navInset + 24.dp else navInset + 24.dp
            } else {
                mapVisibleHeight + if (selectedCode != null) cardHeight + 16.dp else 12.dp
            },
            visitedCodes = actions.state.data.visitedCountryCodes,
            isOccluded = isMapOccluded,
        ) {
            AnimatedCountryCardHost(
                actions = actions,
                selectedCode = selectedCode,
                visible = selectedCode != null && (isSideSheet || sheet.detent != PanelDetent.Expanded),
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
        if (sheet.containerHeightPx > 0f) {
            val sheetHeight = with(density) { (sheet.containerHeightPx - expandedOffset).coerceAtLeast(0f).toDp() }
            SheetPanel(
                actions = actions,
                destination = destination,
                sheet = sheet,
                dragState = dragState,
                isSideSheet = isSideSheet,
                sheetHeight = sheetHeight,
                statusInset = statusInset,
                statusInsetPx = statusInsetPx,
                barZone = barZone,
                reportPeek = reportPeek,
                onHeaderSizeChanged = onHeaderSizeChanged,
                onLocate = onLocateFromPanel,
                modifier = if (sideSheetWidth != null) {
                    Modifier.align(Alignment.TopStart).padding(start = sheetStartMargin).width(sideSheetWidth)
                } else {
                    Modifier.align(Alignment.TopCenter).fillMaxWidth()
                },
            )
        }
        if (sideSheetWidth != null) {
            Box(
                Modifier.align(Alignment.BottomStart)
                    .padding(start = sheetStartMargin, bottom = navInset + FloatingBarMargin)
                    .width(sideSheetWidth),
                contentAlignment = Alignment.Center,
            ) {
                FloatingNavBar(
                    selected = destination,
                    onSelect = onTab,
                    modifier = Modifier.padding(horizontal = 12.dp),
                )
            }
        } else {
            FloatingNavBar(
                selected = destination,
                onSelect = onTab,
                modifier = Modifier.align(Alignment.BottomCenter)
                    .padding(bottom = navInset + FloatingBarMargin, start = 16.dp, end = 16.dp),
            )
        }
    }
}

@Composable
private fun SheetPanel(
    actions: MainActions,
    destination: Destination,
    sheet: SheetController,
    dragState: androidx.compose.foundation.gestures.DraggableState,
    isSideSheet: Boolean,
    sheetHeight: Dp,
    statusInset: Dp,
    statusInsetPx: Float,
    barZone: Dp,
    reportPeek: (Dp) -> Unit,
    onHeaderSizeChanged: (Int) -> Unit,
    onLocate: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val contentHeight = if (isSideSheet) sheetHeight else (sheetHeight - statusInset).coerceAtLeast(0.dp)
    Box(
        modifier
            .height(sheetHeight)
            .offset { IntOffset(0, sheet.currentOffset().roundToInt()) }
            .graphicsLayer {
                val maxCornerPx = 28.dp.toPx()
                val cornerPx = if (isSideSheet || statusInsetPx <= 0f) {
                    maxCornerPx
                } else {
                    val expandedFraction = (1f - (sheet.currentOffset() / statusInsetPx)).coerceIn(0f, 1f)
                    maxCornerPx * (1f - expandedFraction)
                }
                if (cornerPx <= 0.5f) {
                    shadowElevation = 0f
                    shape = RectangleShape
                    clip = false
                } else {
                    shadowElevation = 8.dp.toPx()
                    shape = RoundedCornerShape(topStart = cornerPx, topEnd = cornerPx, bottomEnd = 0f, bottomStart = 0f)
                    clip = true
                }
            }
            .background(MaterialTheme.colorScheme.surfaceContainer)
            .nestedScroll(sheet.nestedScrollConnection)
            .testTag("sheet-panel"),
    ) {
        Column(
            Modifier
                .fillMaxWidth()
                .height(contentHeight)
                .offset {
                    val padPx = if (isSideSheet || statusInsetPx <= 0f) 0
                    else (statusInsetPx - sheet.currentOffset()).coerceAtLeast(0f).roundToInt()
                    IntOffset(0, padPx)
                },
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
                    .onSizeChanged { onHeaderSizeChanged(it.height) },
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
                    onDicePicked = onLocate,
                    onOpenProfile = actions.openProfile,
                    onOpenSettings = actions.openSettings,
                )
            }
            CompositionLocalProvider(
                LocalSheetBottomPadding provides barZone,
                LocalPeekContentReporter provides reportPeek,
            ) {
                PanelContent(
                    actions = actions,
                    destination = destination,
                    onLocate = onLocate,
                    modifier = Modifier.weight(1f),
                )
            }
        }
    }
}

/**
 * Material 3 Expressive style floating navigation bar: a compact pill that floats over the
 * panel; a single continuous tonal pill glides between destinations while the selected tab
 * expands smoothly with zero per-frame recomposition.
 */
@Composable
private fun FloatingNavBar(selected: Destination, onSelect: (Destination) -> Unit, modifier: Modifier = Modifier) {
    val entries = Destination.entries
    val titles = entries.map { stringResource(it.title) }
    val density = LocalDensity.current
    val textMeasurer = rememberTextMeasurer()
    val labelStyle = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold)
    val measuredLabelWidths = remember(titles, labelStyle, density) {
        titles.map { title ->
            textMeasurer.measure(
                AnnotatedString(title),
                style = labelStyle,
                maxLines = 1,
                softWrap = false,
            ).size.width + 2
        }
    }
    val collapsedWidthPx = with(density) { 48.dp.roundToPx() }
    val gapPx = with(density) { 4.dp.roundToPx() }
    val selectedPadPx = with(density) { 16.dp.toPx() }
    val unselectedPadPx = with(density) { 13.dp.toPx() }
    val iconSizePx = with(density) { 22.dp.roundToPx() }
    val iconLabelGapPx = with(density) { 8.dp.roundToPx() }
    val expandedWidthsPx = remember(measuredLabelWidths, collapsedWidthPx, selectedPadPx, iconSizePx, iconLabelGapPx) {
        measuredLabelWidths.map { labelW ->
            maxOf(collapsedWidthPx, (selectedPadPx * 2f).roundToInt() + iconSizePx + iconLabelGapPx + labelW)
        }
    }
    val selectedIndex = selected.ordinal
    val targetLeft = (selectedIndex * (collapsedWidthPx + gapPx)).toFloat()
    val targetRight = targetLeft + expandedWidthsPx[selectedIndex].toFloat()
    val expansions = remember {
        List(entries.size) { index -> Animatable(if (index == selectedIndex) 1f else 0f) }
    }
    val pillLeft = remember { Animatable(targetLeft) }
    val pillRight = remember { Animatable(targetRight) }
    var lastAnimatedIndex by remember { mutableIntStateOf(selectedIndex) }
    LaunchedEffect(selectedIndex, targetLeft, targetRight) {
        if (selectedIndex == lastAnimatedIndex) {
            pillLeft.snapTo(targetLeft)
            pillRight.snapTo(targetRight)
            expansions.forEachIndexed { index, anim ->
                anim.snapTo(if (index == selectedIndex) 1f else 0f)
            }
            return@LaunchedEffect
        }
        lastAnimatedIndex = selectedIndex
        coroutineScope {
            launch { pillLeft.animateTo(targetLeft, NavBarSpring) }
            launch { pillRight.animateTo(targetRight, NavBarSpring) }
            expansions.forEachIndexed { index, anim ->
                launch { anim.animateTo(if (index == selectedIndex) 1f else 0f, NavBarSpring) }
            }
        }
    }
    val pillColor = MaterialTheme.colorScheme.primaryContainer
    val selectedContentColor = MaterialTheme.colorScheme.onPrimaryContainer
    val unselectedContentColor = MaterialTheme.colorScheme.onSurfaceVariant
    Surface(
        modifier = modifier.height(FloatingBarHeight),
        shape = CircleShape,
        color = listItemColor(),
        border = androidx.compose.foundation.BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.6f)),
        shadowElevation = 4.dp,
        tonalElevation = 0.dp,
    ) {
        Layout(
            modifier = Modifier
                .fillMaxHeight()
                .selectableGroup()
                .padding(6.dp)
                .drawBehind {
                    val rawLeft = pillLeft.value
                    val rawRight = pillRight.value
                    val left = if (layoutDirection == LayoutDirection.Rtl) size.width - rawRight else rawLeft
                    val right = if (layoutDirection == LayoutDirection.Rtl) size.width - rawLeft else rawRight
                    val clampedLeft = left.coerceIn(0f, size.width)
                    val clampedRight = right.coerceIn(clampedLeft, size.width)
                    val pillWidth = clampedRight - clampedLeft
                    if (pillWidth > 0f) {
                        val radius = size.height / 2f
                        drawRoundRect(
                            color = pillColor,
                            topLeft = Offset(clampedLeft, 0f),
                            size = Size(pillWidth, size.height),
                            cornerRadius = CornerRadius(radius, radius),
                        )
                    }
                },
            content = {
                entries.forEachIndexed { index, item ->
                    val expansion = expansions[index]
                    val onItemClick = remember(onSelect, item) { { onSelect(item) } }
                    FloatingNavItem(
                        item = item,
                        title = titles[index],
                        isSelected = index == selectedIndex,
                        unselectedContentColor = unselectedContentColor,
                        selectedContentColor = selectedContentColor,
                        labelStyle = labelStyle,
                        selectedPadPx = selectedPadPx,
                        unselectedPadPx = unselectedPadPx,
                        iconSizePx = iconSizePx,
                        iconLabelGapPx = iconLabelGapPx,
                        expansion = { expansion.value },
                        onClick = onItemClick,
                    )
                }
            },
        ) { measurables, constraints ->
            val gapsTotal = (measurables.size - 1).coerceAtLeast(0) * gapPx
            val rawWidths = measurables.indices.map { i ->
                collapsedWidthPx + (expandedWidthsPx[i] - collapsedWidthPx) * expansions[i].value.coerceIn(0f, 1f)
            }
            val rawTotal = rawWidths.sum() + gapsTotal
            val scale = if (constraints.hasBoundedWidth && rawTotal > constraints.maxWidth && rawTotal > gapsTotal) {
                ((constraints.maxWidth - gapsTotal).coerceAtLeast(0)).toFloat() / (rawTotal - gapsTotal).toFloat()
            } else 1f
            val itemWidths = rawWidths.map { (it * scale).roundToInt().coerceAtLeast(0) }
            val totalWidth = itemWidths.sum() + gapsTotal
            val height = if (constraints.hasBoundedHeight) constraints.maxHeight else 0
            val placeables = measurables.mapIndexed { index, measurable ->
                val itemWidth = itemWidths[index]
                measurable.measure(Constraints.fixed(itemWidth, height))
            }
            layout(totalWidth, height) {
                var x = 0
                placeables.forEachIndexed { index, placeable ->
                    placeable.placeRelative(x, 0)
                    x += placeable.width
                    if (index < placeables.lastIndex) x += gapPx
                }
            }
        }
    }
}

@Composable
private fun FloatingNavItem(
    item: Destination,
    title: String,
    isSelected: Boolean,
    unselectedContentColor: Color,
    selectedContentColor: Color,
    labelStyle: androidx.compose.ui.text.TextStyle,
    selectedPadPx: Float,
    unselectedPadPx: Float,
    iconSizePx: Int,
    iconLabelGapPx: Int,
    expansion: () -> Float,
    onClick: () -> Unit,
) {
    val showLabel by remember(isSelected) {
        derivedStateOf { isSelected || expansion() > 0.01f }
    }
    Layout(
        modifier = Modifier
            .fillMaxHeight()
            .clip(CircleShape)
            .selectable(selected = isSelected, role = Role.Tab, onClick = onClick)
            .semantics { if (!isSelected) contentDescription = title }
            .testTag("tab-${item.name}"),
        content = {
            AnimatedNavIcon(
                item = item,
                selected = isSelected,
                unselectedTint = unselectedContentColor,
                selectedTint = selectedContentColor,
                expansion = expansion,
            )
            if (showLabel) {
                Text(
                    text = title,
                    modifier = Modifier.graphicsLayer {
                        alpha = ((expansion() - 0.2f) / 0.8f).coerceIn(0f, 1f)
                    },
                    style = labelStyle,
                    color = selectedContentColor,
                    maxLines = 1,
                    softWrap = false,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        },
    ) { measurables, constraints ->
        val width = constraints.maxWidth
        val height = constraints.maxHeight
        val iconPlaceable = measurables[0].measure(Constraints.fixed(iconSizePx, iconSizePx))
        val labelPlaceable = measurables.getOrNull(1)?.measure(Constraints(maxHeight = height))
        val t = expansion().coerceIn(0f, 1f)
        val iconX = (unselectedPadPx + (selectedPadPx - unselectedPadPx) * t).roundToInt()
        val iconY = (height - iconPlaceable.height) / 2
        layout(width, height) {
            iconPlaceable.placeRelative(iconX, iconY)
            if (labelPlaceable != null) {
                val labelX = iconX + iconPlaceable.width + iconLabelGapPx
                val labelY = (height - labelPlaceable.height) / 2
                labelPlaceable.placeRelative(labelX, labelY)
            }
        }
    }
}

@Composable
private fun PanelContent(
    actions: MainActions,
    destination: Destination,
    modifier: Modifier = Modifier,
    onLocate: (String) -> Unit = actions.locate,
) {
    var mountedTabs by remember { mutableStateOf(setOf(destination)) }
    val warmedTabs = remember { mutableSetOf<Destination>() }
    var displayedDestination by remember { mutableStateOf(destination) }
    var exitingDestination by remember { mutableStateOf<Destination?>(null) }
    var direction by remember { mutableIntStateOf(1) }
    val transition = remember { Animatable(1f) }

    // Gently pre-warm unmounted tabs after startup so first switches don't hitch.
    LaunchedEffect(Unit) {
        withFrameNanos {}
        delay(250)
        Destination.entries.forEach { tab ->
            if (tab !in mountedTabs) {
                mountedTabs = mountedTabs + tab
                withFrameNanos {}
                withFrameNanos {}
            }
        }
    }

    val onWishlist: (String) -> Unit = remember(actions) {
        { code ->
            if (actions.state.data.plannedTripRecords.any { it.countryCode == code }) {
                actions.reviewWishlist(code)
            } else {
                actions.addWishlist(code)
            }
        }
    }

    LaunchedEffect(destination) {
        if (destination !in mountedTabs) mountedTabs = mountedTabs + destination
        if (destination == displayedDestination) return@LaunchedEffect
        exitingDestination = displayedDestination
        direction = if (destination.ordinal > displayedDestination.ordinal) 1 else -1
        displayedDestination = destination
        transition.snapTo(0f)
        transition.animateTo(1f, tween(240, easing = EmphasizedDecelerateEasing))
        exitingDestination = null
    }

    val activeTabs = mountedTabs + destination + displayedDestination
    Layout(
        modifier = modifier.fillMaxSize(),
        content = {
            Destination.entries.forEach { tab ->
                if (tab in activeTabs) {
                    key(tab) {
                        val isCurrent = tab == displayedDestination
                        val isExiting = tab == exitingDestination
                        val isAnimating = exitingDestination != null
                        Box(
                            Modifier
                                .layoutId(tab)
                                .graphicsLayer {
                                    compositingStrategy = if (isAnimating && (isCurrent || isExiting)) {
                                        CompositingStrategy.ModulateAlpha
                                    } else {
                                        CompositingStrategy.Auto
                                    }
                                    val p = transition.value
                                    when {
                                        isCurrent -> {
                                            alpha = ((p - 0.10f) / 0.75f).coerceIn(0f, 1f)
                                            translationX = (1f - p) * direction * size.width * 0.045f
                                        }
                                        isExiting -> {
                                            alpha = (1f - p / 0.40f).coerceIn(0f, 1f)
                                            translationX = -p * direction * size.width * 0.03f
                                        }
                                        else -> {
                                            alpha = 0f
                                            translationX = 0f
                                        }
                                    }
                                },
                        ) {
                            TabSlot(tab, actions, onLocate, onWishlist)
                        }
                    }
                }
            }
        },
    ) { measurables, constraints ->
        val width = constraints.maxWidth
        val height = constraints.maxHeight
        val childConstraints = constraints.copy(minWidth = width, minHeight = height)
        val placed = ArrayList<Pair<Destination, Placeable>>(2)
        measurables.forEach { measurable ->
            val tab = measurable.layoutId as Destination
            if (tab == displayedDestination || tab == exitingDestination) {
                placed.add(tab to measurable.measure(childConstraints))
                warmedTabs.add(tab)
            } else if (tab !in warmedTabs && width > 0 && height > 0) {
                measurable.measure(childConstraints)
                warmedTabs.add(tab)
            }
        }
        layout(width, height) {
            placed.forEach { (tab, placeable) ->
                placeable.placeRelative(0, 0, zIndex = if (tab == displayedDestination) 1f else 0f)
            }
        }
    }
}

@Composable
private fun TabSlot(
    tab: Destination,
    actions: MainActions,
    onLocate: (String) -> Unit,
    onWishlist: (String) -> Unit,
) {
    actions.panelState.SaveableStateProvider("panel-${tab.name}") {
        Box(Modifier.fillMaxSize()) {
            when (tab) {
                Destination.Overview -> if (actions.state.loadError) {
                    val locale = currentLocale()
                    Column(Modifier.padding(20.dp).testTag("content-Overview")) {
                        ErrorText(stringResource(R.string.entry_data_error))
                        TextButton(onClick = { actions.state.ensureCountries(locale) }) {
                            Text(stringResource(R.string.retry))
                        }
                    }
                } else {
                    OverviewTab(
                        actions.state,
                        onOpenPolicy = actions.openPolicy,
                        onLocate = onLocate,
                        onAddVisit = actions.addVisit,
                        onWishlist = onWishlist,
                    )
                }
                Destination.Visas -> MyVisasTab(actions.state, actions.retainVisaDraft)
                Destination.Travels -> TravelsTab(actions.state)
                Destination.Friends -> FriendsTab(actions.state)
            }
        }
    }
}

/**
 * Destination icon that plays a short, characterful motion when its tab becomes selected:
 * the globe spins, the visa card pops, and the plane flies off and lands again.
 */
@Composable
private fun AnimatedNavIcon(
    item: Destination,
    selected: Boolean,
    unselectedTint: Color,
    selectedTint: Color,
    expansion: () -> Float,
    modifier: Modifier = Modifier,
) {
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
                rotation.animateTo(360f, tween(600, easing = EmphasizedDecelerateEasing))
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
    val painter = painterResource(item.icon)
    Box(
        modifier
            .size(22.dp)
            .graphicsLayer {
                rotationY = rotation.value
                cameraDistance = 12f * density
                scaleX = scale.value
                scaleY = scale.value
                val distance = 22.dp.toPx() * 1.4f
                translationX = travel.value * distance
                translationY = -travel.value * distance
                this.alpha = alpha.value
            }
            .drawBehind {
                val tint = lerp(unselectedTint, selectedTint, expansion().coerceIn(0f, 1f))
                with(painter) {
                    draw(size = size, colorFilter = ColorFilter.tint(tint))
                }
            },
    )
}
