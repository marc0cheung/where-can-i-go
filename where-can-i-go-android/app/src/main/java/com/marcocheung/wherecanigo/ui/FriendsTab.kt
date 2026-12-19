package com.marcocheung.wherecanigo.ui

import android.util.Log
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.marcocheung.wherecanigo.R
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.Locale

@Composable
internal fun FriendsTab(state: AppState) {
    val context = LocalContext.current
    val invalidCard = stringResource(R.string.travel_card_invalid)
    val scope = rememberCoroutineScope()
    var sharing by rememberSaveable { mutableStateOf(false) }
    var identity by rememberSaveable { mutableStateOf(false) }
    var detailId by rememberSaveable { mutableStateOf<String?>(null) }
    var error by rememberSaveable { mutableStateOf<String?>(null) }
    suspend fun receive(uri: android.net.Uri) {
        try {
            state.pendingIncomingTravelCard = withContext(Dispatchers.IO) {
                val bytes = context.contentResolver.openInputStream(uri)?.use(::readTravelCard)
                    ?: throw IOException("Cannot read travel card")
                val card = TravelCardCrypto.decodeAndVerify(bytes)
                card to SharingIdentity.current(context)?.let { TravelCardCrypto.sharerID(it.publicKey) }
            }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (failure: Exception) {
            Log.e("FriendsTab", "Cannot import travel card", failure)
            error = invalidCard
        }
    }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) scope.launch { receive(uri) }
    }
    val sortedFriends = remember(state.friendStore.friends) {
        state.friendStore.friends.sortedBy { it.name.lowercase(Locale.getDefault()) }
    }

    LazyColumn(
        Modifier.fillMaxSize().testTag("content-Friends"),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(
            start = 16.dp, end = 16.dp, top = 8.dp, bottom = LocalSheetBottomPadding.current + 16.dp,
        ),
        verticalArrangement = Arrangement.spacedBy(GroupedListGap),
    ) {
        item {
            Column(Modifier.padding(bottom = 12.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                Text(stringResource(R.string.friends), style = MaterialTheme.typography.titleLarge,
                    fontWeight = FontWeight.Bold)
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(onClick = { sharing = true }, modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp)
                        .testTag("share-travel-card")) {
                        Text(stringResource(R.string.share_my_travel_card))
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedButton(onClick = {
                            picker.launch(arrayOf("application/vnd.com.marcocheung.wherecanigo.travelcard",
                                "application/json", "text/plain", "application/octet-stream"))
                        }, modifier = Modifier.weight(1f).heightIn(min = 48.dp).testTag("add-travel-card")) {
                            Text(stringResource(R.string.add_friend), maxLines = 1)
                        }
                        OutlinedButton(onClick = { identity = true }, modifier = Modifier.weight(1f).heightIn(min = 48.dp)) {
                            Text(stringResource(R.string.sharing_identity), maxLines = 1)
                        }
                    }
                }
            }
        }
        if (state.friendStore.loadFailed) {
            item {
                Text(stringResource(R.string.friends_load_error), color = MaterialTheme.colorScheme.error)
                OutlinedButton(onClick = state.friendStore::load) { Text(stringResource(R.string.retry)) }
            }
        } else if (state.friendStore.friends.isEmpty()) {
            item {
                EmptyState(R.drawable.ic_person, stringResource(R.string.no_friends), body = stringResource(R.string.friends_offline_hint))
            }
        } else {
            itemsIndexed(sortedFriends, key = { _, friend -> friend.sharerID }) { index, friend ->
                Surface(
                    onClick = { detailId = friend.sharerID },
                    shape = groupedShape(index, sortedFriends.size),
                    color = listItemColor(),
                    modifier = Modifier.animateItem().fillMaxWidth().testTag("friend-${friend.sharerID}"),
                ) {
                    Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        Avatar(48, friend.card.photo)
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text(friend.name, fontWeight = FontWeight.SemiBold)
                            Text(
                                stringResource(
                                    R.string.friend_updated,
                                    formatDate(friend.lastReceivedAt.atZone(ZoneId.systemDefault()).toLocalDate()),
                                ),
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                    }
                }
            }
        }
    }

    if (sharing) TravelCardOptionsDialog(state, { sharing = false })
    if (identity) SharingIdentityDialog(state, onDismiss = { identity = false })
    val detail = detailId?.let { id -> state.friendStore.friends.firstOrNull { it.sharerID == id } }
    detail?.let { friend ->
        FriendDetailsDialog(state, friend, onDismiss = { detailId = null }, onError = { error = it })
    }
    error?.let { message ->
        AlertDialog(onDismissRequest = { error = null }, title = { Text(stringResource(R.string.travel_card_error_title)) },
            text = { Text(message) }, confirmButton = { TextButton(onClick = { error = null }) { Text(stringResource(R.string.ok)) } })
    }
}

@Composable
internal fun TravelCardOptionsDialog(state: AppState, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val createError = stringResource(R.string.travel_card_create_error)
    val scope = rememberCoroutineScope()
    var options by rememberSaveable(stateSaver = SharingOptions.Saver) { mutableStateOf(SharingOptions()) }
    var optionsLoaded by rememberSaveable { mutableStateOf(false) }
    var rememberAsDefault by rememberSaveable { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var error by rememberSaveable { mutableStateOf<String?>(null) }
    LaunchedEffect(Unit) {
        if (!optionsLoaded) {
            options = withContext(Dispatchers.IO) { SharingOptions.load(context) }
            optionsLoaded = true
        }
    }
    AlertDialog(
        onDismissRequest = { if (!busy) onDismiss() },
        title = { Text(stringResource(R.string.share_my_travel_card)) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(options.displayName, { options = options.copy(displayName = it.take(60)) },
                    label = { Text(stringResource(R.string.display_name)) }, singleLine = true)
                Text(stringResource(R.string.travel_card_kept_private), style = MaterialTheme.typography.bodySmall)
                LabeledSwitchRow(stringResource(R.string.include_photo), options.includePhoto,
                    enabled = state.profile.photoData != null) {
                    options = options.copy(includePhoto = it)
                }
                ShareCategory(stringResource(R.string.share_been), options.includeBeen, options.beenFields,
                    { options = options.copy(includeBeen = it) }, { options = options.copy(beenFields = it) })
                ShareCategory(stringResource(R.string.share_wishlist), options.includeWishlist, options.wishlistFields,
                    { options = options.copy(includeWishlist = it) }, { options = options.copy(wishlistFields = it) })
                LabeledSwitchRow(stringResource(R.string.remember_as_default), rememberAsDefault) { rememberAsDefault = it }
                error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
            }
        },
        confirmButton = {
            TextButton(onClick = {
                busy = true
                error = null
                val snapshotOptions = options
                val snapshotRemember = rememberAsDefault
                val snapshotProfile = state.profile
                val snapshotData = state.data
                scope.launch {
                    try {
                        val file = withContext(Dispatchers.IO) {
                            if (snapshotRemember) SharingOptions.save(context, snapshotOptions)
                            TravelCardBuilder.create(context, snapshotOptions, snapshotProfile, snapshotData)
                        }
                        context.startActivity(TravelCardBuilder.shareIntent(context, file))
                        onDismiss()
                    } catch (cancelled: CancellationException) {
                        throw cancelled
                    } catch (failure: Exception) {
                        Log.e("FriendsTab", "Cannot create travel card", failure)
                        error = createError
                    } finally {
                        busy = false
                    }
                }
            }, enabled = !busy && (options.displayName.trim().isNotEmpty() || state.profile.name.isNotBlank())) {
                Text(stringResource(R.string.share))
            }
        },
        dismissButton = { TextButton(enabled = !busy, onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ShareCategory(
    title: String,
    checked: Boolean,
    fields: TravelCardFields,
    onChecked: (Boolean) -> Unit,
    onFields: (TravelCardFields) -> Unit,
) {
    Column {
        LabeledSwitchRow(title, checked, onCheckedChange = onChecked)
        AnimatedVisibility(checked, enter = expandVertically() + fadeIn(), exit = shrinkVertically() + fadeOut()) {
            FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                listOf(
                    R.string.share_dates to fields.dates,
                    R.string.share_length to fields.length,
                    R.string.share_location to fields.location,
                    R.string.share_purpose to fields.purpose,
                ).forEach { (label, value) ->
                    FilterChip(value, onClick = {
                        val next = when (label) {
                            R.string.share_dates -> fields.copy(dates = !value)
                            R.string.share_length -> fields.copy(length = !value)
                            R.string.share_location -> fields.copy(location = !value)
                            else -> fields.copy(purpose = !value)
                        }
                        onFields(next)
                    }, label = { Text(stringResource(label), style = MaterialTheme.typography.labelSmall) })
                }
            }
        }
    }
}

@Composable
internal fun ReceiveTravelCardDialog(
    state: AppState,
    card: VerifiedTravelCard,
    ownID: String?,
    onDismiss: () -> Unit,
    onShareBack: () -> Unit,
    onError: (String) -> Unit,
) {
    val scope = rememberCoroutineScope()
    val saveError = stringResource(R.string.friend_save_error)
    val receipt = remember(card, ownID) { state.friendStore.receipt(card, ownID) }
    var replaceId by rememberSaveable(card.sharerID) { mutableStateOf<String?>(null) }
    var savedId by rememberSaveable(card.sharerID) { mutableStateOf<String?>(null) }
    val replace = replaceId?.let { id -> state.friendStore.friends.firstOrNull { it.sharerID == id } }
    val saved = savedId?.let { id -> state.friendStore.friends.firstOrNull { it.sharerID == id } }
    val sameName = (receipt as? TravelCardReceipt.New)?.sameName.orEmpty()
    val createdDate = remember(card.payload.createdAt) {
        runCatching { Instant.parse(card.payload.createdAt).atZone(ZoneId.systemDefault()).toLocalDate() }.getOrNull()
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(saved?.let { stringResource(R.string.friend_added, it.name) } ?: card.payload.displayName) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(stringResource(R.string.safety_code, TravelCardCrypto.safetyCode(card.publicKey)))
                Text(stringResource(R.string.travel_card_created, createdDate?.let { formatDate(it) } ?: card.payload.createdAt))
                val previous = (receipt as? TravelCardReceipt.Update)?.existing?.card
                ReceiptField(R.string.display_name, card.payload.displayName, previous?.displayName)
                val notShared = stringResource(R.string.friend_not_shared)
                ReceiptField(R.string.been, card.payload.been?.size?.toString() ?: notShared,
                    previous?.let { it.been?.size?.toString() ?: notShared })
                ReceiptField(R.string.wishlist, card.payload.wishlist?.size?.toString() ?: notShared,
                    previous?.let { it.wishlist?.size?.toString() ?: notShared })
                if (card.payload.photo != null) Avatar(48, card.payload.photo)
                if (saved != null || receipt is TravelCardReceipt.Unchanged) {
                    OutlinedButton(onClick = onShareBack) { Text(stringResource(R.string.share_my_travel_card)) }
                }
                if (saved != null) return@Column
                when (receipt) {
                    TravelCardReceipt.OwnCard -> Text(stringResource(R.string.own_travel_card))
                    is TravelCardReceipt.Unchanged -> Text(stringResource(R.string.card_unchanged, receipt.existing.name))
                    is TravelCardReceipt.Older -> Text(stringResource(R.string.card_is_older, receipt.existing.name))
                    is TravelCardReceipt.Update -> Text(stringResource(R.string.card_update_prompt, receipt.existing.name))
                    is TravelCardReceipt.New -> {
                        Text(stringResource(R.string.card_includes))
                        if (sameName.isNotEmpty()) Text(stringResource(R.string.same_name_warning))
                    }
                }
                sameName.forEach { friend ->
                    OutlinedButton(onClick = { replaceId = friend.sharerID }, modifier = Modifier.fillMaxWidth()) {
                        Text(stringResource(R.string.replace_friend, friend.name))
                    }
                }
            }
        },
        confirmButton = {
            val label = when {
                saved != null -> stringResource(R.string.done)
                receipt == TravelCardReceipt.OwnCard -> stringResource(R.string.done)
                receipt is TravelCardReceipt.Unchanged -> stringResource(R.string.done)
                receipt is TravelCardReceipt.Older -> stringResource(R.string.done)
                receipt is TravelCardReceipt.Update -> stringResource(R.string.update_friend)
                else -> stringResource(R.string.add_friend)
            }
            TextButton(onClick = {
                if (saved != null || receipt == TravelCardReceipt.OwnCard ||
                    receipt is TravelCardReceipt.Unchanged || receipt is TravelCardReceipt.Older) onDismiss()
                else scope.launch {
                    try {
                        val added = withContext(Dispatchers.IO) { state.friendStore.save(card) }
                        savedId = added.sharerID
                    } catch (cancelled: CancellationException) {
                        throw cancelled
                    } catch (failure: Exception) {
                        Log.e("FriendsTab", "Cannot save friend", failure)
                        onError(saveError)
                    }
                }
            }) { Text(label) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
    replace?.let { friend ->
        AlertDialog(
            onDismissRequest = { replaceId = null },
            title = { Text(stringResource(R.string.replace_friend, friend.name)) },
            text = {
                Text(
                    stringResource(
                        R.string.replace_friend_warning,
                        friend.name,
                        TravelCardCrypto.safetyCode(card.publicKey),
                    ),
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    val targetId = friend.sharerID
                    replaceId = null
                    scope.launch {
                        try {
                            val added = withContext(Dispatchers.IO) { state.friendStore.save(card, targetId) }
                            savedId = added.sharerID
                        } catch (cancelled: CancellationException) {
                            throw cancelled
                        } catch (failure: Exception) {
                            Log.e("FriendsTab", "Cannot replace friend", failure)
                            onError(saveError)
                        }
                    }
                }) { Text(stringResource(R.string.replace)) }
            },
            dismissButton = { TextButton(onClick = { replaceId = null }) { Text(stringResource(R.string.cancel)) } },
        )
    }
}

@Composable
private fun ReceiptField(label: Int, value: String, old: String?) {
    Text("${stringResource(label)}: " + if (old != null && old != value) "$old → $value" else value)
}

@Composable
private fun FriendDetailsDialog(state: AppState, friend: TravelCardFriend, onDismiss: () -> Unit, onError: (String) -> Unit) {
    val scope = rememberCoroutineScope()
    val saveError = stringResource(R.string.friend_save_error)
    val removeError = stringResource(R.string.friend_remove_error)
    var nickname by rememberSaveable(friend.sharerID) { mutableStateOf(friend.nickname.orEmpty()) }
    var confirmRemove by rememberSaveable(friend.sharerID) { mutableStateOf(false) }
    var wishlist by rememberSaveable(friend.sharerID) { mutableStateOf(false) }
    var countryCode by rememberSaveable(friend.sharerID) { mutableStateOf<String?>(null) }
    var showSummary by rememberSaveable(friend.sharerID) { mutableStateOf(false) }
    val records = if (wishlist) friend.card.wishlist else friend.card.been
    val stats = remember(records, wishlist) { records?.let { TravelStats.shared(it, wishlist) } }
    val summaryTitle = stringResource(R.string.friend_where_been, friend.name)
    if (showSummary && stats != null) {
        TravelSummarySheet(state, stats, summaryTitle) { showSummary = false }
        return
    }
    val locale = currentLocale()
    countryCode?.let { code ->
        val filteredRows = remember(records, code, wishlist) {
            records.orEmpty().filter { it.countryCode == code }.let { rows ->
                if (wishlist) rows.sortedWith(compareBy(nullsLast()) { it.startDate })
                else rows.sortedByDescending { it.startDate }
            }
        }
        AlertDialog(
            onDismissRequest = { countryCode = null },
            title = { Text(state.countryName(code, locale)) },
            text = {
                LazyColumn {
                    itemsIndexed(filteredRows, key = { idx, row -> "${row.countryCode}-${row.startDate}-${row.endDate}-$idx" }) { _, row ->
                        TravelCardRecordRow(state, row)
                    }
                }
            },
            confirmButton = { TextButton(onClick = { countryCode = null }) { Text(stringResource(R.string.done)) } },
        )
        return
    }
    val counts = remember(records) { records?.groupingBy { it.countryCode }?.eachCount().orEmpty() }
    val sortedCodes = remember(counts, state.countriesByCode, locale) {
        counts.keys.sortedBy { state.countryName(it, locale) }
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(friend.name) },
        text = {
            LazyColumn(
                modifier = Modifier.heightIn(max = 480.dp),
                contentPadding = PaddingValues(vertical = 4.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                item(key = "header") {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedTextField(nickname, { nickname = it.take(60) },
                            label = { Text(stringResource(R.string.nickname)) })
                        Text(stringResource(R.string.safety_code, friend.safetyCode))
                        Text(stringResource(R.string.friend_data_offline))
                    }
                }
                item(key = "tabs") {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        FilterChip(!wishlist, { wishlist = false }, label = { Text(stringResource(R.string.been)) })
                        FilterChip(wishlist, { wishlist = true }, label = { Text(stringResource(R.string.wishlist)) })
                    }
                }
                if (records.isNullOrEmpty() || stats == null) {
                    item(key = "empty") { Text(stringResource(if (records == null) R.string.friend_not_shared else R.string.friend_no_trips)) }
                } else {
                    item(key = "summary") {
                        TravelSummaryCard(
                            state, stats, wishlist,
                            if (wishlist) Modifier else Modifier.clickable { showSummary = true }.testTag("friend-travel-summary"),
                            title = if (wishlist) null else summaryTitle,
                        )
                    }
                    items(sortedCodes, key = { it }) { code ->
                        Column(Modifier.fillMaxWidth().clickable { countryCode = code }.padding(vertical = 8.dp)) {
                            Text(state.countryName(code, locale), fontWeight = FontWeight.SemiBold)
                            val tripCount = counts.getValue(code)
                            Text(pluralStringResource(R.plurals.trips_count, tripCount, tripCount))
                            if (wishlist && code in state.data.visitedCountryCodes) Text(stringResource(R.string.visited_before))
                        }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = {
                val targetName = nickname
                scope.launch {
                    try {
                        withContext(Dispatchers.IO) { state.friendStore.rename(friend.sharerID, targetName) }
                        onDismiss()
                    } catch (cancelled: CancellationException) {
                        throw cancelled
                    } catch (failure: Exception) {
                        Log.e("FriendsTab", "Cannot rename friend", failure)
                        onError(saveError)
                    }
                }
            }) { Text(stringResource(R.string.save)) }
        },
        dismissButton = {
            Row {
                TextButton(onClick = { confirmRemove = true }) { Text(stringResource(R.string.remove_friend)) }
                TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) }
            }
        },
    )
    if (confirmRemove) AlertDialog(
        onDismissRequest = { confirmRemove = false },
        title = { Text(stringResource(R.string.remove_friend_title, friend.name)) },
        text = { Text(stringResource(R.string.remove_friend_body)) },
        confirmButton = {
            TextButton(onClick = {
                confirmRemove = false
                scope.launch {
                    try {
                        withContext(Dispatchers.IO) { state.friendStore.remove(friend.sharerID) }
                        onDismiss()
                    } catch (cancelled: CancellationException) {
                        throw cancelled
                    } catch (failure: Exception) {
                        Log.e("FriendsTab", "Cannot remove friend", failure)
                        onError(removeError)
                    }
                }
            }) { Text(stringResource(R.string.remove_friend)) }
        },
        dismissButton = { TextButton(onClick = { confirmRemove = false }) { Text(stringResource(R.string.cancel)) } },
    )
}

@Composable
private fun SharingIdentityDialog(state: AppState, onDismiss: () -> Unit) {
    val scope = rememberCoroutineScope()
    val accessError = stringResource(R.string.identity_access_error)
    val resetError = stringResource(R.string.identity_reset_error)
    var identity by remember { mutableStateOf<SigningIdentity?>(null) }
    var confirmReset by rememberSaveable { mutableStateOf(false) }
    var error by rememberSaveable { mutableStateOf<String?>(null) }
    LaunchedEffect(state.appContext) {
        try {
            identity = withContext(Dispatchers.IO) { SharingIdentity.current(state.appContext) }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (failure: Exception) {
            Log.e("FriendsTab", "Cannot read sharing identity", failure)
            error = accessError
        }
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.sharing_identity)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (identity == null) Text(stringResource(R.string.identity_not_created))
                else {
                    Text(
                        stringResource(
                            R.string.safety_code,
                            TravelCardCrypto.safetyCode(requireNotNull(identity).publicKey),
                        ),
                    )
                    Text(stringResource(R.string.identity_explanation))
                }
                if (identity != null || error != null)
                    TextButton(onClick = { confirmReset = true }) { Text(stringResource(R.string.reset_safety_code)) }
                error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.done)) } },
    )
    if (confirmReset) AlertDialog(
        onDismissRequest = { confirmReset = false },
        title = { Text(stringResource(R.string.reset_safety_code)) },
        text = { Text(stringResource(R.string.reset_identity_warning)) },
        confirmButton = {
            TextButton(onClick = {
                confirmReset = false
                scope.launch {
                    try {
                        withContext(Dispatchers.IO) { SharingIdentity.reset(state.appContext) }
                        identity = null
                        error = null
                    } catch (cancelled: CancellationException) {
                        throw cancelled
                    } catch (failure: Exception) {
                        Log.e("FriendsTab", "Cannot reset identity", failure)
                        error = resetError
                    }
                }
            }) { Text(stringResource(R.string.reset)) }
        },
        dismissButton = { TextButton(onClick = { confirmReset = false }) { Text(stringResource(R.string.cancel)) } },
    )
}

@Composable
private fun TravelCardRecordRow(state: AppState, record: TravelCardRecord) {
    val locale = currentLocale()
    Column(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(state.countryName(record.countryCode, locale), fontWeight = FontWeight.SemiBold)
        val start = remember(record.startDate) { record.startDate?.let { runCatching { LocalDate.parse(it) }.getOrNull() } }
        val end = remember(record.endDate) { record.endDate?.let { runCatching { LocalDate.parse(it) }.getOrNull() } }
        if (start != null || end != null) {
            Text(
                if (start != null && end != null && start == end) formatDate(start) else tripDateRange(start, end),
                style = MaterialTheme.typography.bodySmall,
            )
        }
        record.days?.let { Text(pluralStringResource(R.plurals.shared_days, it, it), style = MaterialTheme.typography.bodySmall) }
        record.location?.let { Text(it, style = MaterialTheme.typography.bodySmall) }
        record.purpose?.let { purpose ->
            VisitPurpose.entries.firstOrNull { it.name == purpose }?.let {
                Text(stringResource(it.label), style = MaterialTheme.typography.bodySmall)
            }
        }
    }
}

internal fun readTravelCard(input: java.io.InputStream): ByteArray {
    val output = ByteArrayOutputStream()
    val buffer = ByteArray(8192)
    while (true) {
        val count = input.read(buffer)
        if (count < 0) break
        if (output.size() + count > 4 * 1024 * 1024) throw IOException("Travel card is too large")
        output.write(buffer, 0, count)
    }
    return output.toByteArray()
}
