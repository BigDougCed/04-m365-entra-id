# 4 – Exchange Online

```powershell
Connect-ExchangeOnline -UserPrincipalName adm-cedric@northwindlabcka.onmicrosoft.com
```

## Shared mailboxes
Shared mailboxes need **no licence**. Access follows the **department** (the same idea as AGDLP: the rule follows the role, not the person):

| Mailbox | Departments | Rights |
|---|---|---|
| `info@` | Management, Sales | FullAccess (AutoMapping) + SendAs |
| `buchhaltung@` | Accounting | FullAccess (AutoMapping) + SendAs |

```powershell
New-Mailbox -Shared -Name "Info" -DisplayName "Northwind Info" -Alias info -PrimarySmtpAddress info@northwindlabcka.onmicrosoft.com
New-Mailbox -Shared -Name "Buchhaltung" -DisplayName "Northwind Buchhaltung" -Alias buchhaltung -PrimarySmtpAddress buchhaltung@northwindlabcka.onmicrosoft.com

# Grant by department: FullAccess = open/read (AutoMapping adds it to Outlook), SendAs = send as the shared address
$map = @{ "info" = @("Management","Sales"); "buchhaltung" = @("Accounting") }
foreach ($mbx in $map.Keys) {
  foreach ($dept in $map[$mbx]) {
    Get-User -Filter "Department -eq '$dept'" -RecipientTypeDetails UserMailbox | ForEach-Object {
      Add-MailboxPermission   -Identity $mbx -User $_.UserPrincipalName -AccessRights FullAccess -AutoMapping $true | Out-Null
      Add-RecipientPermission -Identity $mbx -Trustee $_.UserPrincipalName -AccessRights SendAs -Confirm:$false | Out-Null
      "$mbx  <-  $($_.DisplayName) ($dept)"
    }
  }
}

# Keep a copy of sent items in the shared mailbox (not only in the user's own mailbox)
Set-Mailbox info -MessageCopyForSentAsEnabled $true -MessageCopyForSendOnBehalfEnabled $true
Set-Mailbox buchhaltung -MessageCopyForSentAsEnabled $true -MessageCopyForSendOnBehalfEnabled $true
```

**Verify** (one uniform table; FullAccess entries use `User`, SendAs entries use `Trustee`, so both are mapped to one column):
```powershell
$(foreach ($m in "info","buchhaltung") {
  Get-MailboxPermission -Identity $m | Where-Object { $_.User -like "*@*" } | Select-Object @{n="Mailbox";e={$m}}, @{n="User";e={$_.User}}, @{n="Right";e={"FullAccess"}}
  Get-RecipientPermission -Identity $m | Where-Object { $_.Trustee -like "*@*" } | Select-Object @{n="Mailbox";e={$m}}, @{n="User";e={$_.Trustee}}, @{n="Right";e={"SendAs"}}
}) | Format-Table -AutoSize
```
Result: 12 entries (info: 4 users × 2 rights, buchhaltung: 2 users × 2 rights) → [screenshot](../screenshots/shared-mailbox.png)

**Lab notes**
- `Connect-ExchangeOnline -Device` was not available in this module/PowerShell 5.1 combination: the normal sign-in window worked.
- Windows PowerShell 5.1 can't pipe a `foreach` statement directly (*"Ein leeres Pipeelement ist nicht zulässig"*): wrap it in `$( … )`.
- New joiners in Sales get **no** access automatically: the loop must be re-run (or added to the onboarding script). A mail-enabled security group would automate it, but FullAccess via a group does **not** AutoMap in Outlook, which is why direct user permissions are used here.

## Distribution list
```powershell
New-DistributionGroup -Name "Alle Mitarbeitenden" -Alias alle -Type Distribution
# All staff = every user mailbox with a department (excludes the admin account)
Get-User -RecipientTypeDetails UserMailbox | Where-Object Department | ForEach-Object {
  Add-DistributionGroupMember -Identity alle -Member $_.UserPrincipalName
}
Set-DistributionGroup alle -RequireSenderAuthenticationEnabled $true   # no external senders: spammers can't mail the whole company
Get-DistributionGroupMember alle | Format-Table DisplayName, PrimarySmtpAddress
```
Result: 10 members (all staff, `adm-cedric` not included). Sent-items copy is enabled on both shared mailboxes (see above).

## Mail flow rule: external sender warning
```powershell
New-TransportRule -Name 'External sender warning' -FromScope NotInOrganization -SentToScope InOrganization `
  -ApplyHtmlDisclaimerLocation Prepend -ApplyHtmlDisclaimerFallbackAction Wrap `
  -ApplyHtmlDisclaimerText '<p style="background:#fff3cd;padding:6px;border:1px solid #e0a800">ACHTUNG: Diese E-Mail kommt von außerhalb der Northwind Handel GmbH. Klicken Sie nicht auf Links, wenn Sie den Absender nicht kennen.</p>'
```

## Troubleshooting toolkit
| Problem | Tool |
|---|---|
| "My e-mail didn't arrive" | Exchange admin center › *Mail flow › Message trace* (or `Get-MessageTraceV2`) |
| Mailbox full | `Get-EXOMailboxStatistics user | Select TotalItemSize`; enable archive: `Enable-Mailbox user -Archive` |
| Outlook can't connect | Microsoft Remote Connectivity Analyzer / Support and Recovery Assistant |
| Spam / phishing reported | Microsoft Defender portal › *Submissions* and *Quarantine* |

📸 `screenshots/shared-mailbox.png`, `screenshots/message-trace.png`
