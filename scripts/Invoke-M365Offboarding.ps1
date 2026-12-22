#Requires -Modules Microsoft.Graph.Authentication, Microsoft.Graph.Users, Microsoft.Graph.Groups, Microsoft.Graph.Users.Actions, ExchangeOnlineManagement
<#
.SYNOPSIS
    Microsoft 365 leaver process: block, revoke, shared mailbox for the manager, auto-reply, remove groups.

.DESCRIPTION
    Order matters: the mailbox is converted to shared BEFORE the licence group is removed,
    otherwise the mailbox would be deleted 30 days after the licence is gone.

.EXAMPLE
    .\Invoke-M365Offboarding.ps1 -UserPrincipalName juergen.mueller@northwindlabcka.onmicrosoft.com `
        -ManagerUpn katrin.hoffmann@northwindlabcka.onmicrosoft.com -TicketNumber REQ-1077 -WhatIf
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory)][string]$UserPrincipalName,
    [Parameter(Mandatory)][string]$ManagerUpn,
    [Parameter(Mandatory)][ValidatePattern('^(INC|REQ)-\d+$')][string]$TicketNumber
)

$ErrorActionPreference = 'Stop'
# Graph FIRST, then Exchange: both modules bundle the same sign-in library, and the one loaded first wins.
# Run in PowerShell 7 (Windows PowerShell 5.1 + Graph 2.42 fails with a TypeLoadException).
$scopes = 'User.ReadWrite.All', 'Group.ReadWrite.All', 'Directory.ReadWrite.All'
$ctx = Get-MgContext
if (-not $ctx -or ($scopes | Where-Object { $_ -notin $ctx.Scopes })) { Connect-MgGraph -Scopes $scopes -NoWelcome }
if (-not (Get-ConnectionInformation -ErrorAction SilentlyContinue)) { Connect-ExchangeOnline -ShowBanner:$false -DisableWAM }   # -DisableWAM: avoids the WithBroker MissingMethodException when Graph is already loaded

$user = Get-MgUser -UserId $UserPrincipalName -Property Id, DisplayName, AccountEnabled, Mail
$manager = Get-MgUser -UserId $ManagerUpn -Property Id, DisplayName, Mail
if (-not $PSCmdlet.ShouldProcess("$($user.DisplayName) <$UserPrincipalName>", "Offboard ($TicketNumber)")) { return }

function Write-Step($text) { Write-Host ("[{0:HH:mm:ss}] {1}" -f (Get-Date), $text) -ForegroundColor Green }

# 1. Block sign-in + revoke all refresh tokens / sessions
Update-MgUser -UserId $user.Id -AccountEnabled:$false
Revoke-MgUserSignInSession -UserId $user.Id | Out-Null
Write-Step 'Sign-in blocked and sessions revoked'

# 2. Mailbox -> shared, manager gets access
Set-Mailbox -Identity $UserPrincipalName -Type Shared
Add-MailboxPermission -Identity $UserPrincipalName -User $ManagerUpn -AccessRights FullAccess -AutoMapping $true | Out-Null
Write-Step "Mailbox converted to shared, FullAccess for $($manager.DisplayName)"

# 3. Auto-reply in German and English
$reply = @"
<p>Vielen Dank f&uuml;r Ihre Nachricht. $($user.DisplayName) ist nicht mehr bei der Northwind Handel GmbH t&auml;tig.
Bitte wenden Sie sich an $($manager.DisplayName) ($($manager.Mail)).</p>
<p>Thank you for your message. $($user.DisplayName) no longer works at Northwind Handel GmbH.
Please contact $($manager.DisplayName) ($($manager.Mail)).</p>
"@
Set-MailboxAutoReplyConfiguration -Identity $UserPrincipalName -AutoReplyState Enabled `
    -InternalMessage $reply -ExternalMessage $reply -ExternalAudience All
Write-Step 'Auto-reply set'

# 4. Remove from all groups (frees the licence via the licence group)
$memberships = Get-MgUserMemberOf -UserId $user.Id -All |
               Where-Object { $_.AdditionalProperties.'@odata.type' -eq '#microsoft.graph.group' }
foreach ($g in $memberships) {
    $name = $g.AdditionalProperties.displayName
    if ($g.AdditionalProperties.groupTypes -contains 'DynamicMembership') { Write-Host "    skip dynamic group $name"; continue }
    # Distribution lists / mail-enabled security groups are Exchange objects: Graph returns 400, step 4b handles them
    if ($g.AdditionalProperties.mailEnabled -and $g.AdditionalProperties.groupTypes -notcontains 'Unified') {
        Write-Host "    skip $name (Exchange object, handled in step 4b)"; continue
    }
    try {
        Remove-MgGroupMemberDirectoryObjectByRef -GroupId $g.Id -DirectoryObjectId $user.Id -ErrorAction Stop
        Write-Host "    removed from $name"
    } catch {
        Write-Warning "Could not remove from $name (mail-enabled security / distribution groups need Exchange): $($_.Exception.Message)"
    }
}
Write-Step "Removed from $(@($memberships).Count) group(s) via Graph"

# 4b. Distribution lists and other people's shared mailboxes are Exchange objects: Graph can't change them
foreach ($dl in Get-DistributionGroup -ResultSize Unlimited) {
    if (Get-DistributionGroupMember -Identity $dl.Identity -ResultSize Unlimited | Where-Object PrimarySmtpAddress -eq $UserPrincipalName) {
        Remove-DistributionGroupMember -Identity $dl.Identity -Member $UserPrincipalName -BypassSecurityGroupManagerCheck -Confirm:$false
        Write-Host "    removed from distribution list $($dl.DisplayName)"
    }
}
foreach ($mbx in Get-Mailbox -RecipientTypeDetails SharedMailbox -ResultSize Unlimited | Where-Object PrimarySmtpAddress -ne $UserPrincipalName) {
    if (Get-MailboxPermission -Identity $mbx.Identity -User $UserPrincipalName -ErrorAction SilentlyContinue) {
        Remove-MailboxPermission -Identity $mbx.Identity -User $UserPrincipalName -AccessRights FullAccess -Confirm:$false
        Write-Host "    FullAccess removed: $($mbx.PrimarySmtpAddress)"
    }
    if (Get-RecipientPermission -Identity $mbx.Identity -Trustee $UserPrincipalName -ErrorAction SilentlyContinue) {
        Remove-RecipientPermission -Identity $mbx.Identity -Trustee $UserPrincipalName -AccessRights SendAs -Confirm:$false
        Write-Host "    SendAs removed: $($mbx.PrimarySmtpAddress)"
    }
}
Write-Step 'Distribution lists and shared mailbox permissions cleaned up'

# 5. Audit note on the account
Update-MgUser -UserId $user.Id -Department ("LEAVER {0:yyyy-MM-dd} {1}" -f (Get-Date), $TicketNumber)
Write-Step 'Done. Remaining: Intune wipe/retire of devices (project 05), hardware return, delete account after retention period.'
