#Requires AutoHotkey v2.0
#SingleInstance Force

; Remote Control Public Client
; Before distributing, set ServerUrl to your Railway backend URL.
; Example: ServerUrl := "https://your-service.up.railway.app"

ServerUrl := "https://YOUR-RAILWAY-BACKEND-URL"
ConfigFile := A_ScriptDir "\remote_control_client.ini"

LicenseKey := IniRead(ConfigFile, "License", "Key", "")
IsActivated := LicenseKey != ""
ScreenshotWebhookUrl := IniRead(ConfigFile, "Discord", "ScreenshotWebhookUrl", "")

RemoteEnabled := (IniRead(ConfigFile, "Remote", "Enabled", 1) + 0) != 0
NextPollMs := Max(3000, (IniRead(ConfigFile, "Remote", "NextPollSeconds", 75) + 0) * 1000)
NextPollAt := 0
IsPollingNow := false
LastRemoteStatus := "Idle"

ActivationGui := 0
RemoteGui := 0
KeyEdit := 0
WebhookEdit := 0
RemoteStatusText := 0
ToggleRemoteBtn := 0

if IsActivated
    ShowRemoteGui()
else
    ShowActivationGui()

SetTimer(RemoteControlTick, 250)


ShowActivationGui() {
    global ActivationGui, KeyEdit
    ActivationGui := Gui(, "Remote Control - Activate")
    ActivationGui.SetFont("s10", "Segoe UI")
    ActivationGui.AddText("x12 y12 w430", "Paste your Remote Control key:")
    KeyEdit := ActivationGui.AddEdit("x12 y40 w430")
    ActivateBtn := ActivationGui.AddButton("x12 y78 w130 h32", "Activate Key")
    ActivationGui.AddText("x12 y122 w430 c666666", "After activation, this menu will not show again.")
    ActivateBtn.OnEvent("Click", ActivatePremium)
    ActivationGui.OnEvent("Close", (*) => ExitApp())
    ActivationGui.Show("w460 h165")
}


ShowRemoteGui() {
    global RemoteGui, WebhookEdit, ScreenshotWebhookUrl
    global RemoteStatusText, ToggleRemoteBtn
    RemoteGui := Gui(, "Remote Control")
    RemoteGui.SetFont("s10", "Segoe UI")
    RemoteGui.AddText("x12 y12 w560", "Discord screenshot webhook URL:")
    WebhookEdit := RemoteGui.AddEdit("x12 y38 w560 h24", ScreenshotWebhookUrl)
    SaveWebhookBtn := RemoteGui.AddButton("x12 y76 w130 h34", "Save Webhook")
    TestShotBtn := RemoteGui.AddButton("x152 y76 w130 h34", "Test Shot")
    ToggleRemoteBtn := RemoteGui.AddButton("x292 y76 w130 h34", "Disable Remote")
    RemoteStatusText := RemoteGui.AddText("x12 y124 w560", "Remote Control: starting...")
    RemoteGui.AddText("x12 y148 w560 c666666", "Poll delay is controlled by the hosted backend.")
    SaveWebhookBtn.OnEvent("Click", SaveWebhook)
    TestShotBtn.OnEvent("Click", TestScreenshot)
    ToggleRemoteBtn.OnEvent("Click", ToggleRemoteControl)
    RemoteGui.OnEvent("Close", (*) => ExitApp())
    UpdateRemoteUi()
    RemoteGui.Show("w595 h190")
}


ActivatePremium(*) {
    global KeyEdit, ConfigFile, LicenseKey, IsActivated, ActivationGui
    global NextPollMs, LastRemoteStatus
    key := Trim(KeyEdit.Text)
    if key = "" {
        MsgBox("Paste your Remote Control key first.")
        return
    }
    response := PostJson("/license/activate", '{"license_key":"' JsonEscape(key) '","device_id":"' JsonEscape(GetDeviceId()) '","device_name":"' JsonEscape(A_ComputerName) '","client_version":"public-ahk-railway-1"}')
    if InStr(response, '"valid":true') {
        LicenseKey := key
        IsActivated := true
        pollSeconds := JsonFindNumber(response, "next_poll_seconds")
        if pollSeconds != ""
            NextPollMs := Max(3000, pollSeconds * 1000)
        IniWrite(key, ConfigFile, "License", "Key")
        IniWrite(1, ConfigFile, "License", "Activated")
        IniWrite(Round(NextPollMs / 1000), ConfigFile, "Remote", "NextPollSeconds")
        LastRemoteStatus := "Activated"
        try ActivationGui.Destroy()
        ShowRemoteGui()
    } else {
        reason := JsonFind(response, "reason")
        if reason = ""
            reason := response
        MsgBox("Activation failed.`n`n" reason)
    }
}


SaveWebhook(*) {
    global WebhookEdit, ConfigFile, ScreenshotWebhookUrl, LastRemoteStatus
    ScreenshotWebhookUrl := CleanWebhook(WebhookEdit.Text)
    WebhookEdit.Text := ScreenshotWebhookUrl
    IniWrite(ScreenshotWebhookUrl, ConfigFile, "Discord", "ScreenshotWebhookUrl")
    LastRemoteStatus := ScreenshotWebhookUrl = "" ? "Webhook cleared" : "Webhook saved"
    UpdateRemoteUi()
}


TestScreenshot(*) {
    global ScreenshotWebhookUrl, WebhookEdit, LastRemoteStatus
    ScreenshotWebhookUrl := CleanWebhook(WebhookEdit.Text)
    WebhookEdit.Text := ScreenshotWebhookUrl
    if ScreenshotWebhookUrl = "" {
        LastRemoteStatus := "No webhook saved"
        UpdateRemoteUi()
        return
    }
    LastRemoteStatus := HandleScreenshotCommand()
    UpdateRemoteUi()
}


ToggleRemoteControl(*) {
    global RemoteEnabled, ConfigFile, LastRemoteStatus
    RemoteEnabled := !RemoteEnabled
    IniWrite(RemoteEnabled ? 1 : 0, ConfigFile, "Remote", "Enabled")
    LastRemoteStatus := RemoteEnabled ? "Remote enabled" : "Remote disabled"
    UpdateRemoteUi()
}


UpdateRemoteUi() {
    global RemoteEnabled, ToggleRemoteBtn, RemoteStatusText, LastRemoteStatus, NextPollMs
    if !IsObject(ToggleRemoteBtn) || !IsObject(RemoteStatusText)
        return
    ToggleRemoteBtn.Text := RemoteEnabled ? "Disable Remote" : "Enable Remote"
    RemoteStatusText.Text := "Remote Control: " . (RemoteEnabled ? "enabled" : "disabled") . " | " . LastRemoteStatus . " | next " . Round(NextPollMs / 1000) . "s"
}


RemoteControlTick(*) {
    global IsActivated, RemoteEnabled, IsPollingNow, NextPollAt
    if !IsActivated || !RemoteEnabled
        return
    if IsPollingNow
        return
    if A_TickCount < NextPollAt
        return
    PollCommands()
}


ScheduleNextPoll() {
    global NextPollAt, NextPollMs
    NextPollAt := A_TickCount + NextPollMs
}


PollCommands() {
    global LicenseKey, IsPollingNow, LastRemoteStatus
    global NextPollMs, ConfigFile
    if IsPollingNow
        return ""
    if LicenseKey = "" {
        LastRemoteStatus := "No key"
        UpdateRemoteUi()
        return ""
    }
    IsPollingNow := true
    try {
        response := PostJson("/client/poll", '{"license_key":"' JsonEscape(LicenseKey) '","device_id":"' JsonEscape(GetDeviceId()) '"}')
        pollSeconds := JsonFindNumber(response, "next_poll_seconds")
        if pollSeconds != ""
            NextPollMs := Max(3000, pollSeconds * 1000)
        IniWrite(Round(NextPollMs / 1000), ConfigFile, "Remote", "NextPollSeconds")
        if InStr(response, '"command":null') {
            LastRemoteStatus := "No command • " FormatTime(, "HH:mm:ss")
            UpdateRemoteUi()
            ScheduleNextPoll()
            return ""
        }
        if InStr(response, '"ok":false') {
            reason := JsonFind(response, "reason")
            LastRemoteStatus := reason != "" ? reason : "Server rejected request"
            UpdateRemoteUi()
            ScheduleNextPoll()
            return ""
        }
        action := JsonFind(response, "action")
        commandId := JsonFindNumber(response, "id")
        if action = "" {
            LastRemoteStatus := "Could not parse command"
            UpdateRemoteUi()
            ScheduleNextPoll()
            return ""
        }
        switch action {
            case "start":
                result := "Started macro."
            case "pause":
                result := "Paused macro."
            case "resume":
                result := "Resumed macro."
            case "stop":
                result := "Stopped macro."
            case "status":
                result := "Remote Control client is online."
            case "screenshot":
                result := HandleScreenshotCommand()
            default:
                result := "Unknown action: " action
        }
        if commandId != ""
            CompleteCommand(commandId, result)
        LastRemoteStatus := "Ran " action " • " FormatTime(, "HH:mm:ss")
        UpdateRemoteUi()
        ScheduleNextPoll()
        return result
    } catch Error as err {
        LastRemoteStatus := "Remote error • " FormatTime(, "HH:mm:ss")
        UpdateRemoteUi()
        ScheduleNextPoll()
        return ""
    } finally {
        IsPollingNow := false
    }
}


HandleScreenshotCommand() {
    global ScreenshotWebhookUrl, WebhookEdit
    if IsObject(WebhookEdit) {
        ScreenshotWebhookUrl := CleanWebhook(WebhookEdit.Text)
        WebhookEdit.Text := ScreenshotWebhookUrl
    }
    if ScreenshotWebhookUrl = ""
        return "Screenshot failed: no webhook"
    try {
        shot := TakeScreenshot()
    } catch Error as err {
        return "Screenshot capture failed"
    }
    try {
        ok := SendScreenshotToDiscord(ScreenshotWebhookUrl, shot, "")
        try FileDelete(shot)
        return ok ? "Screenshot uploaded" : "Screenshot upload failed"
    } catch Error as err {
        try FileDelete(shot)
        return "Screenshot upload failed"
    }
}


TakeScreenshot() {
    timestamp := FormatTime(, "yyyyMMdd_HHmmss")
    shot := A_Temp "\RemoteMacroScreenshot_" timestamp "_" A_TickCount ".png"
    ps := A_Temp "\RemoteMacroScreenshot_" A_TickCount ".ps1"
    errFile := shot ".err.txt"
    psLines := [
        "param([Parameter(Mandatory=$true)][string]$OutputPath)",
        "$ErrorActionPreference = 'Stop'",
        "$bitmap = $null",
        "$graphics = $null",
        "try {",
        "    Add-Type -AssemblyName System.Windows.Forms",
        "    Add-Type -AssemblyName System.Drawing",
        "    $bounds = [System.Windows.Forms.SystemInformation]::VirtualScreen",
        "    $bitmap = [System.Drawing.Bitmap]::new($bounds.Width, $bounds.Height)",
        "    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)",
        "    $graphics.CopyFromScreen($bounds.Left, $bounds.Top, 0, 0, $bitmap.Size)",
        "    $bitmap.Save($OutputPath, [System.Drawing.Imaging.ImageFormat]::Png)",
        "    exit 0",
        "}",
        "catch {",
        "    Set-Content -Path ($OutputPath + '.err.txt') -Value $_.Exception.ToString()",
        "    exit 1",
        "}",
        "finally {",
        "    if ($graphics) { $graphics.Dispose() }",
        "    if ($bitmap) { $bitmap.Dispose() }",
        "}"
    ]
    psText := ""
    for index, line in psLines
        psText .= (index = 1 ? "" : "`r`n") . line
    try FileDelete(ps)
    try FileDelete(errFile)
    FileAppend(psText, ps, "UTF-8-RAW")
    powershell := A_WinDir "\System32\WindowsPowerShell\v1.0\powershell.exe"
    if !FileExist(powershell)
        throw Error("Windows PowerShell was not found.")
    cmd := Format('"{1}" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{2}" -OutputPath "{3}"', powershell, ps, shot)
    code := RunWait(cmd, , "Hide")
    try FileDelete(ps)
    if code != 0
        throw Error("PowerShell capture failed.")
    if !FileExist(shot)
        throw Error("Screenshot file was not created.")
    return shot
}


SendScreenshotToDiscord(webhookUrl, screenshotPath, message) {
    curl := A_WinDir "\System32\curl.exe"
    if !FileExist(curl)
        throw Error("curl.exe was not found.")
    uploadUrl := webhookUrl . (InStr(webhookUrl, "?") ? "&wait=true" : "?wait=true")
    if Trim(message) = "" {
        cmd := Format('"{1}" --fail --silent --show-error --connect-timeout 10 --max-time 60 --output NUL --request POST --form "file=@{2};type=image/png" "{3}"', curl, screenshotPath, uploadUrl)
    } else {
        cmd := Format('"{1}" --fail --silent --show-error --connect-timeout 10 --max-time 60 --output NUL --request POST --form-string "content={2}" --form "file=@{3};type=image/png" "{4}"', curl, EscapeCommandText(message), screenshotPath, uploadUrl)
    }
    return RunWait(cmd, , "Hide") = 0
}


CompleteCommand(commandId, result) {
    global LicenseKey
    response := PostJson("/command/complete", '{"license_key":"' JsonEscape(LicenseKey) '","device_id":"' JsonEscape(GetDeviceId()) '","command_id":' commandId ',"result_message":"' JsonEscape(result) '"}')
    pollSeconds := JsonFindNumber(response, "next_poll_seconds")
    if pollSeconds != ""
        SetNextPollSeconds(pollSeconds)
}


SetNextPollSeconds(seconds) {
    global NextPollMs, ConfigFile
    NextPollMs := Max(3000, seconds * 1000)
    IniWrite(Round(NextPollMs / 1000), ConfigFile, "Remote", "NextPollSeconds")
}


PostJson(path, body) {
    global ServerUrl
    http := ComObject("WinHttp.WinHttpRequest.5.1")
    http.Open("POST", ServerUrl path, false)
    http.SetRequestHeader("Content-Type", "application/json")
    http.Send(body)
    return http.ResponseText
}


GetDeviceId() {
    try {
        id := RegRead("HKLM\SOFTWARE\Microsoft\Cryptography", "MachineGuid")
        if id != ""
            return id
    }
    return A_ComputerName "|" A_UserName
}


CleanWebhook(value) {
    value := Trim(value)
    value := StrReplace(value, "`r", "")
    value := StrReplace(value, "`n", "")
    value := StrReplace(value, " ", "")
    return value
}


JsonEscape(value) {
    value := StrReplace(value, "\", "\\")
    value := StrReplace(value, '"', '\"')
    value := StrReplace(value, "`r", "")
    value := StrReplace(value, "`n", "\n")
    return value
}


JsonFind(json, key) {
    if RegExMatch(json, '"' key '"\s*:\s*"([^"]*)"', &m)
        return m[1]
    return ""
}


JsonFindNumber(json, key) {
    if RegExMatch(json, '"' key '"\s*:\s*([0-9]+)', &m)
        return m[1]
    return ""
}


EscapeCommandText(value) {
    value := StrReplace(value, "`r", " ")
    value := StrReplace(value, "`n", " ")
    value := StrReplace(value, '"', '\"')
    return value
}
