# Dashboard page "Jarvis" (dot-sourced by dashboard.ps1): start/stop the HUD, switch the voice on or off, list what it understands.
$script:jarvisFile = Join-Path $DataDir 'jarvis.json'
function Get-JarvisCfg {
    $c = @{ Listen = $false; Speak = $true }
    if (Test-Path $script:jarvisFile) { try { $j = Get-Content $script:jarvisFile -Raw | ConvertFrom-Json; if ($null -ne $j.Listen) { $c.Listen = [bool]$j.Listen }; if ($null -ne $j.Speak) { $c.Speak = [bool]$j.Speak } } catch { } }
    $c
}
function Set-JarvisCfg($c) { ([ordered]@{ Listen = [bool]$c.Listen; Speak = [bool]$c.Speak } | ConvertTo-Json) | Set-Content -Path $script:jarvisFile -Encoding UTF8 }
function Build-PageJarvis {
    $page = New-Object Windows.Controls.StackPanel
    [void]$page.Children.Add((D-Title 'Jarvis' 'An Iron-Man style J.A.R.V.I.S in the middle of your home screen: rotating rings, an arc-reactor core and a waveform that moves with your voice.'))
    # ---- the HUD
    $s1 = New-Object Windows.Controls.StackPanel
    [void]$s1.Children.Add((D-Text 'Jarvis HUD' 14 'SemiBold'))
    $script:dashUi.JvStatus = D-Text '' 13 'SemiBold'; [void]$s1.Children.Add((D-Gap $script:dashUi.JvStatus 8))
    $vbs = { param([string]$arg) Start-DeskScript 'desk-jarvis.ps1' $(if ($arg -eq 'stop') { '-Stop' } else { '' }) }
    $script:dashUi.JvVbs = $vbs
    $gb = D-Row @(
        (D-Btn 'Start' { & $script:dashUi.JvVbs ''; Start-Sleep -Milliseconds 3500; Refresh-DashJarvis }),
        (D-Btn 'Stop' { & $script:dashUi.JvVbs 'stop'; Start-Sleep -Milliseconds 1800; Refresh-DashJarvis }),
        (D-Btn 'Restart' { & $script:dashUi.JvVbs 'stop'; Start-Sleep -Milliseconds 2500; & $script:dashUi.JvVbs ''; Start-Sleep -Milliseconds 3500; Refresh-DashJarvis })
    )
    [void]$s1.Children.Add((D-Gap $gb 10))
    [void]$s1.Children.Add((D-Gap (New-StartupToggle 'DeskJarvis' 'launch-jarvis.vbs' 'Show Jarvis at sign-in') 14))
    [void]$s1.Children.Add((D-Gap (D-Text 'It shows only on the home screen (behind your app windows) and stops drawing while something covers it. It cannot be dragged: it always sits exactly in the middle of the screen. Right-click the core for a small menu.' 12 'Normal' $dim) 12))
    [void]$page.Children.Add((D-Panel $s1))
    # ---- voice
    $s2 = New-Object Windows.Controls.StackPanel
    [void]$s2.Children.Add((D-Text 'Voice' 14 'SemiBold'))
    $lis = New-Object Windows.Controls.CheckBox; $lis.Content = (D-Text 'Listen to my voice (uses the microphone)' 13); $lis.Margin = New-Object Windows.Thickness -ArgumentList 0, 10, 0, 0
    $lis.Add_Click({ param($s, $e) $c = Get-JarvisCfg; $c.Listen = [bool]$s.IsChecked; Set-JarvisCfg $c; $script:dashUi.JvNote.Text = $(if ($c.Listen) { 'Listening starts within a couple of seconds. The core turns bright while it listens.' } else { 'Listening is off.' }) })
    $script:dashUi.JvListen = $lis; [void]$s2.Children.Add($lis)
    $spk = New-Object Windows.Controls.CheckBox; $spk.Content = (D-Text 'Speak the replies out loud' 13); $spk.Margin = New-Object Windows.Thickness -ArgumentList 0, 8, 0, 0
    $spk.Add_Click({ param($s, $e) $c = Get-JarvisCfg; $c.Speak = [bool]$s.IsChecked; Set-JarvisCfg $c })
    $script:dashUi.JvSpeak = $spk; [void]$s2.Children.Add($spk)
    $script:dashUi.JvNote = D-Text '' 12 'Normal' $dim; [void]$s2.Children.Add((D-Gap $script:dashUi.JvNote 10))
    [void]$s2.Children.Add((D-Gap (D-Text 'You can also click the glowing core on the desktop to switch listening on or off. Listening is off until you switch it on, and the setting is remembered.' 12 'Normal' $dim) 6))
    [void]$s2.Children.Add((D-Gap (D-Text 'Privacy: the microphone feeds the speech recognizer that comes with Windows, on this PC. Nothing is recorded, saved or sent. (Only the weather question goes online, to the same weather service the Weather card uses.)' 12 'Normal' $dim) 6))
    [void]$s2.Children.Add((D-Gap (D-Btn 'Open Windows microphone privacy settings' { Start-Process 'ms-settings:privacy-microphone' }) 12))
    [void]$page.Children.Add((D-Gap (D-Panel $s2) 12))
    # ---- widget style
    $s4 = New-Object Windows.Controls.StackPanel
    [void]$s4.Children.Add((D-Text 'Widget style' 14 'SemiBold'))
    [void]$s4.Children.Add((D-Gap (D-Text ('Now: ' + (Get-StyleName) + '. The HUD and its voice run only in the Jarvis HUD style (or Pure glass).') 12 'Normal' $dim) 8))
    $sty = D-Row @(
        (D-Btn 'Minimal' { Set-WidgetTheme 'Minimal' }),
        (D-Btn 'Jarvis HUD' { Set-WidgetTheme 'Jarvis' }),
        (D-Btn 'Pure glass' { Set-WidgetTheme 'Glass' })
    )
    [void]$s4.Children.Add((D-Gap $sty 10))
    [void]$s4.Children.Add((D-Gap (D-Text 'Changing the style restarts the widgets and reopens this dashboard after about 15 seconds.' 12 'Normal' $dim) 10))
    [void]$page.Children.Add((D-Gap (D-Panel $s4) 12))
    # ---- phrases
    $s3 = New-Object Windows.Controls.StackPanel
    [void]$s3.Children.Add((D-Text 'What you can say' 14 'SemiBold'))
    [void]$s3.Children.Add((D-Gap (D-Text 'Say "Jarvis" first, then the command. Say only "Jarvis" and it waits about 8 seconds for the command. (English; the Windows English recognizer is used.)' 12 'Normal' $dim) 6))
    $lines = @(
        'Apps:  "open dashboard", "open Chrome", "open Notepad", "open calculator", "open file explorer", "open downloads", "open settings", "open task manager", "open terminal", "open YouTube", "open Google"',
        'Info:  "what time is it", "what is the date", "battery status", "system status", "what is the weather"',
        'Sound:  "volume up", "volume down", "mute", "be quiet" (stops it talking)',
        'Chat:  "hello", "how are you", "who are you", "tell me a joke", "what can you do", "thank you"',
        'Control:  "stop listening" or "go to sleep" (click the core to wake it)'
    )
    foreach ($l in $lines) { $t = D-Text $l 12.5; $t.TextWrapping = 'Wrap'; [void]$s3.Children.Add((D-Gap $t 8)) }
    [void]$s3.Children.Add((D-Gap (D-Text 'There are no shutdown, restart or delete commands on purpose: a misheard word must never be able to do damage.' 12 'Normal' $dim) 12))
    [void]$page.Children.Add((D-Gap (D-Panel $s3) 12))
    $page
}
function Refresh-DashJarvis {
    $running = $false; try { [void][Threading.EventWaitHandle]::OpenExisting('DeskJarvis.Stop'); $running = $true } catch { }
    $c = Get-JarvisCfg
    $script:dashUi.JvStatus.Text = 'Jarvis HUD: ' + $(if ($running) { 'running' } else { 'not running' })
    $script:dashUi.JvListen.IsChecked = $c.Listen; $script:dashUi.JvSpeak.IsChecked = $c.Speak
}
