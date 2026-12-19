package com.marcocheung.wherecanigo.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.RadioButton
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import com.marcocheung.wherecanigo.R

@Composable
internal fun ExportSettings(
    state: AppState,
    busy: Boolean,
    identityAvailable: Boolean,
    includePhoto: Boolean,
    onPhoto: (Boolean) -> Unit,
    includeAttachments: Boolean,
    onAttachments: (Boolean) -> Unit,
    includeFriends: Boolean,
    onFriends: (Boolean) -> Unit,
    includeIdentity: Boolean,
    onIdentity: (Boolean) -> Unit,
    onExport: () -> Unit,
) {
    FooterText(stringResource(R.string.backup_intro), Modifier.padding(top = 4.dp))
    SettingsGroup(null) {
        SwitchRow(
            R.drawable.ic_person, stringResource(R.string.include_profile_photo), includePhoto, groupedShape(0, 2),
            enabled = !busy, onChecked = onPhoto,
        )
        SwitchRow(
            R.drawable.ic_attach, stringResource(R.string.include_attachments), includeAttachments, groupedShape(1, 2),
            enabled = !busy, onChecked = onAttachments,
        )
    }
    SettingsGroup(stringResource(R.string.friends)) {
        SwitchRow(
            R.drawable.ic_group, stringResource(R.string.include_friends, state.friendStore.friends.size), includeFriends,
            groupedShape(0, 2), enabled = !busy && state.friendStore.friends.isNotEmpty() && !state.friendStore.loadFailed,
            onChecked = onFriends,
        )
        SwitchRow(
            R.drawable.ic_key, stringResource(R.string.include_sharing_identity), includeIdentity, groupedShape(1, 2),
            enabled = !busy && identityAvailable, onChecked = onIdentity,
        )
        AnimatedVisibility(includeFriends, enter = expandVertically() + fadeIn(), exit = shrinkVertically() + fadeOut()) {
            WarningText(stringResource(R.string.backup_friends_warning), error = false)
        }
        AnimatedVisibility(includeIdentity, enter = expandVertically() + fadeIn(), exit = shrinkVertically() + fadeOut()) {
            WarningText(stringResource(R.string.backup_identity_warning), error = true)
        }
    }
    Button(
        onClick = onExport,
        enabled = !busy && !state.profileLoadFailed,
        modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp).testTag("backup-export"),
    ) {
        if (busy) CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp, color = LocalContentColor.current)
        else AppIcon(R.drawable.ic_upload, Modifier.size(ButtonDefaults.IconSize))
        Spacer(Modifier.width(ButtonDefaults.IconSpacing))
        Text(stringResource(R.string.export_data))
    }
}

@Composable
internal fun ImportSettings(
    plan: RestorePlan?,
    busy: Boolean,
    replacing: Boolean,
    skipText: String,
    onReplacing: (Boolean) -> Unit,
    onRestore: () -> Unit,
) {
    SettingsGroup(null, footer = stringResource(if (replacing) R.string.replace_explanation else R.string.merge_explanation)) {
        val modes = listOf(false to R.string.merge_data, true to R.string.replace_data)
        val windowWidthDp = currentWindowWidthDp()
        if (LocalDensity.current.fontScale >= 1.3f && windowWidthDp < 600.dp) {
            Column(Modifier.fillMaxWidth().selectableGroup(), verticalArrangement = Arrangement.spacedBy(GroupedListGap)) {
                modes.forEachIndexed { index, (value, label) ->
                    Surface(shape = groupedShape(index, modes.size), color = listItemColor()) {
                        Row(
                            Modifier.fillMaxWidth()
                                .testTag(if (value) "backup-replace" else "backup-merge")
                                .selectable(replacing == value, enabled = !busy, role = Role.RadioButton) { onReplacing(value) }
                                .heightIn(min = 56.dp)
                                .padding(horizontal = 16.dp, vertical = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            RadioButton(selected = replacing == value, onClick = null, enabled = !busy)
                            Text(stringResource(label))
                        }
                    }
                }
            }
        } else SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
            modes.forEachIndexed { index, (value, label) ->
                SegmentedButton(
                    selected = replacing == value,
                    onClick = { onReplacing(value) },
                    enabled = !busy,
                    shape = SegmentedButtonDefaults.itemShape(index, 2),
                    modifier = Modifier.testTag(if (value) "backup-replace" else "backup-merge"),
                ) { Text(stringResource(label)) }
            }
        }
    }
    if (plan == null) {
        Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
        return
    }
    val lines = buildList {
        val visaCount = plan.data.personalVisas.size
        val visitCount = plan.data.visitRecords.size
        val planCount = plan.data.plannedTripRecords.size
        add(
            R.drawable.ic_visa to stringResource(
                R.string.restore_counts,
                pluralStringResource(R.plurals.restore_visas_count, visaCount, visaCount),
                pluralStringResource(R.plurals.restore_visits_count, visitCount, visitCount),
                pluralStringResource(R.plurals.restore_plans_count, planCount, planCount),
            ),
        )
        plan.friends?.let { add(R.drawable.ic_group to stringResource(R.string.restore_friend_count, it.size)) }
        if (plan.sharingIdentity != null) add(R.drawable.ic_key to stringResource(R.string.restore_identity_included))
        add(R.drawable.ic_passport to stringResource(R.string.passport) + ": " + plan.data.passportCode)
        add(R.drawable.ic_warning to "$skipText: ${plan.skippedRecords + plan.skippedMedia}")
    }
    SettingsGroup(stringResource(R.string.import_preview)) {
        lines.forEachIndexed { index, (icon, text) -> SettingsRow(icon, text, groupedShape(index, lines.size)) }
    }
    Button(
        onClick = onRestore,
        enabled = !busy,
        modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp).testTag("backup-restore"),
    ) {
        AppIcon(R.drawable.ic_download, Modifier.size(ButtonDefaults.IconSize))
        Spacer(Modifier.width(ButtonDefaults.IconSpacing))
        Text(stringResource(R.string.restore_data))
    }
}
