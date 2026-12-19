package com.marcocheung.wherecanigo.ui

import android.util.Log
import androidx.annotation.DrawableRes
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import com.marcocheung.wherecanigo.R
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
internal fun SharingSettings(state: AppState) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var options by rememberSaveable(stateSaver = SharingOptions.Saver) { mutableStateOf(SharingOptions()) }
    var loaded by rememberSaveable { mutableStateOf(false) }
    var dirty by rememberSaveable { mutableStateOf(false) }
    var identity by remember { mutableStateOf<SigningIdentity?>(null) }
    var identityError by rememberSaveable { mutableStateOf<Int?>(null) }
    var confirmReset by rememberSaveable { mutableStateOf(false) }
    val latestOptions by rememberUpdatedState(options)
    val latestDirty by rememberUpdatedState(dirty)

    LaunchedEffect(Unit) {
        if (!loaded) {
            options = withContext(Dispatchers.IO) { SharingOptions.load(context) }
            loaded = true
        }
        try {
            identity = withContext(Dispatchers.IO) { SharingIdentity.current(context) }
            identityError = null
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (failure: Exception) {
            Log.e("SharingSettings", "Cannot read sharing identity", failure)
            identityError = R.string.identity_access_error
        }
    }

    LaunchedEffect(options, dirty) {
        if (!dirty) return@LaunchedEffect
        val snapshot = options
        delay(250)
        try {
            withContext(Dispatchers.IO) { SharingOptions.save(context, snapshot) }
            if (latestOptions == snapshot) dirty = false
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (failure: Exception) {
            state.reportError(R.string.save_data_error, failure)
        }
    }

    DisposableEffect(Unit) {
        onDispose {
            if (latestDirty) {
                runCatching { SharingOptions.saveAsync(context, latestOptions) }
            }
        }
    }

    fun update(next: SharingOptions) {
        options = next
        dirty = true
    }

    FooterText(stringResource(R.string.sharing_defaults_intro), Modifier.padding(top = 4.dp))
    SettingsGroup(stringResource(R.string.travel_card)) {
        Surface(shape = groupedShape(0, 2), color = listItemColor(), modifier = Modifier.fillMaxWidth()) {
            OutlinedTextField(
                options.displayName,
                { update(options.copy(displayName = it.take(60))) },
                label = { Text(stringResource(R.string.display_name)) },
                placeholder = { Text(state.profile.name) },
                singleLine = true,
                modifier = Modifier.fillMaxWidth().padding(16.dp).testTag("sharing-name"),
            )
        }
        SwitchRow(
            R.drawable.ic_photo, stringResource(R.string.include_photo), options.includePhoto, groupedShape(1, 2),
            enabled = state.profile.photoData != null,
        ) { update(options.copy(includePhoto = it)) }
    }
    ShareCategoryGroup(
        R.drawable.ic_pin, stringResource(R.string.share_been), options.includeBeen, options.beenFields,
        { update(options.copy(includeBeen = it)) }, { update(options.copy(beenFields = it)) },
    )
    ShareCategoryGroup(
        R.drawable.ic_favorite, stringResource(R.string.share_wishlist), options.includeWishlist, options.wishlistFields,
        { update(options.copy(includeWishlist = it)) }, { update(options.copy(wishlistFields = it)) },
    )
    SettingsGroup(stringResource(R.string.kept_on_device), footer = stringResource(R.string.travel_card_kept_private)) {
        SettingsRow(R.drawable.ic_notes, stringResource(R.string.notes_title), groupedShape(0, 3))
        SettingsRow(R.drawable.ic_passport, stringResource(R.string.passport), groupedShape(1, 3))
        SettingsRow(R.drawable.ic_doc, stringResource(R.string.visas_and_attachments), groupedShape(2, 3))
    }
    SettingsGroup(stringResource(R.string.sharing_identity), footer = stringResource(R.string.identity_explanation)) {
        val current = identity
        when {
            current != null -> {
                SettingsRow(
                    R.drawable.ic_key,
                    stringResource(R.string.safety_code_title),
                    groupedShape(0, 2),
                    trailing = {
                        Text(
                            TravelCardCrypto.safetyCode(current.publicKey),
                            fontFamily = FontFamily.Monospace,
                            style = MaterialTheme.typography.bodyLarge,
                            modifier = Modifier.testTag("safety-code"),
                        )
                    },
                )
                SettingsRow(
                    R.drawable.ic_refresh,
                    stringResource(R.string.reset_safety_code),
                    groupedShape(1, 2),
                    tag = "reset-safety-code",
                    destructive = true,
                ) { confirmReset = true }
            }
            else -> Surface(shape = groupedShape(0, 1), color = listItemColor(), modifier = Modifier.fillMaxWidth()) {
                Text(
                    stringResource(identityError ?: R.string.identity_not_created),
                    Modifier.padding(16.dp),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    style = MaterialTheme.typography.bodyMedium,
                )
            }
        }
    }
    if (confirmReset) AlertDialog(
        onDismissRequest = { confirmReset = false },
        icon = { AppIcon(R.drawable.ic_warning) },
        title = { Text(stringResource(R.string.reset_safety_code)) },
        text = { Text(stringResource(R.string.reset_identity_warning)) },
        confirmButton = {
            TextButton(
                onClick = {
                    confirmReset = false
                    scope.launch {
                        try {
                            withContext(Dispatchers.IO) { SharingIdentity.reset(context) }
                            identity = null
                            identityError = null
                        } catch (cancelled: CancellationException) {
                            throw cancelled
                        } catch (failure: Exception) {
                            Log.e("SharingSettings", "Cannot reset sharing identity", failure)
                            identityError = R.string.identity_access_error
                        }
                    }
                },
                colors = ButtonDefaults.textButtonColors(contentColor = MaterialTheme.colorScheme.error),
            ) { Text(stringResource(R.string.reset)) }
        },
        dismissButton = { TextButton(onClick = { confirmReset = false }) { Text(stringResource(R.string.cancel)) } },
    )
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ShareCategoryGroup(
    @DrawableRes icon: Int,
    title: String,
    checked: Boolean,
    fields: TravelCardFields,
    onChecked: (Boolean) -> Unit,
    onFields: (TravelCardFields) -> Unit,
) {
    SettingsGroup(null) {
        SwitchRow(icon, title, checked, if (checked) groupedShape(0, 2) else groupedShape(0, 1), onChecked = onChecked)
        AnimatedVisibility(checked, enter = expandVertically() + fadeIn(), exit = shrinkVertically() + fadeOut()) {
            Surface(
                shape = groupedShape(1, 2),
                color = listItemColor(),
                modifier = Modifier.fillMaxWidth().padding(top = GroupedListGap),
            ) {
                FlowRow(Modifier.padding(horizontal = 16.dp, vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf(
                        R.string.share_dates to fields.dates,
                        R.string.share_length to fields.length,
                        R.string.share_location to fields.location,
                        R.string.share_purpose to fields.purpose,
                    ).forEach { (label, value) ->
                        FilterChip(
                            value,
                            onClick = {
                                onFields(
                                    when (label) {
                                        R.string.share_dates -> fields.copy(dates = !value)
                                        R.string.share_length -> fields.copy(length = !value)
                                        R.string.share_location -> fields.copy(location = !value)
                                        else -> fields.copy(purpose = !value)
                                    },
                                )
                            },
                            label = { Text(stringResource(label)) },
                            leadingIcon = if (value) ({ AppIcon(R.drawable.ic_check, Modifier.size(FilterChipDefaults.IconSize)) }) else null,
                        )
                    }
                }
            }
        }
    }
}
