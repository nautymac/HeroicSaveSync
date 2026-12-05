# Heroic Save Sync - sync window (works like Steam's cloud sync dialog)
#  * No tray icon. One regular window that appears only while a game starts or exits.
#  * Choices are large cards: click/tap anywhere on a card, or use the gamepad (up/down + A).
#  * Keyboard input is ignored (so the key used to launch the game can't dismiss the window).
#    Nothing can be picked during the first second; gamepad buttons held at that moment must be released first.
#  * Always on top, no close (X) button.
#  * With -NoDialog (tests) nothing is shown; the choice comes from $env:HSS_TEST_CHOICE or the default.

$script:Ui = $null
$script:UiChoice = $null
$script:UiFont = if ($script:HssLang -eq 'ko') { 'Malgun Gothic' } else { 'Segoe UI' }

function Initialize-SyncUI {
    if ($NoDialog -or $script:Ui) { return }
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    if (-not ('HSS.Native' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace HSS {
public static class Native {
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int n);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, IntPtr p);
  [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
  [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint a, uint b, bool f);
  [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
}
[StructLayout(LayoutKind.Sequential)] public struct XGamepad { public ushort wButtons; public byte LT; public byte RT; public short LX; public short LY; public short RX; public short RY; }
[StructLayout(LayoutKind.Sequential)] public struct XState { public uint Packet; public XGamepad Pad; }
public static class Pad {
  [DllImport("xinput1_4.dll")] static extern uint XInputGetState(uint i, out XState s);
  // bit: 1=Up 2=Down 0x1000=A 0x2000=B (+ left stick up/down -> Up/Down)
  public static int Buttons() {
    int b = 0;
    try {
      for (uint i = 0; i < 4; i++) {
        XState s;
        if (XInputGetState(i, out s) == 0) {
          b |= s.Pad.wButtons;
          if (s.Pad.LY > 16000) b |= 1;
          if (s.Pad.LY < -16000) b |= 2;
        }
      }
    } catch { }
    return b;
  }
}
}
'@
    }
    try { [void][HSS.Native]::SetProcessDPIAware() } catch {}
    [System.Windows.Forms.Application]::EnableVisualStyles()

    $g = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
    $s = $g.DpiX / 96.0; $g.Dispose()
    $px = { param($v) [int]([double]$v * $s) }.GetNewClosure()

    $f = New-Object System.Windows.Forms.Form
    $f.Text = L 'ui.title'
    $icoPath = Join-Path $ToolDir 'HeroicSaveSync.ico'
    if (Test-Path -LiteralPath $icoPath) { try { $f.Icon = New-Object System.Drawing.Icon($icoPath) } catch {} }
    $f.FormBorderStyle = 'FixedDialog'
    $f.ControlBox = $false
    $f.TopMost = $true
    $f.ShowInTaskbar = $true
    $f.StartPosition = 'CenterScreen'
    $f.AutoScaleMode = 'None'
    $f.AutoSize = $true
    $f.AutoSizeMode = 'GrowAndShrink'
    $f.BackColor = [System.Drawing.Color]::White
    $f.Font = New-Object System.Drawing.Font($script:UiFont, 10)
    $f.Padding = New-Object System.Windows.Forms.Padding((& $px 24), (& $px 18), (& $px 24), (& $px 18))
    $f.KeyPreview = $true
    $f.Add_KeyDown({ $_.Handled = $true; $_.SuppressKeyPress = $true })   # ignore keyboard input

    $t = New-Object System.Windows.Forms.TableLayoutPanel
    $t.ColumnCount = 1; $t.AutoSize = $true; $t.AutoSizeMode = 'GrowAndShrink'; $t.Dock = 'Fill'
    $f.Controls.Add($t)

    $w = & $px 560
    $mk = {
        param($size, $style, $color, $topPad)
        $l = New-Object System.Windows.Forms.Label
        $l.AutoSize = $true
        $l.MaximumSize = New-Object System.Drawing.Size($w, 0)
        $l.MinimumSize = New-Object System.Drawing.Size($w, 0)
        $l.Font = New-Object System.Drawing.Font($script:UiFont, $size, [System.Drawing.FontStyle]$style)
        $l.ForeColor = $color
        $l.Margin = New-Object System.Windows.Forms.Padding(0, (& $px $topPad), 0, 0)
        $t.Controls.Add($l)
        $l
    }
    $game   = & $mk 9.5 'Regular' ([System.Drawing.Color]::FromArgb(110, 110, 110)) 0
    $status = & $mk 14  'Bold'    ([System.Drawing.Color]::FromArgb(30, 30, 30)) 4
    $detail = & $mk 10.5 'Regular' ([System.Drawing.Color]::FromArgb(60, 60, 60)) 10

    $bar = New-Object System.Windows.Forms.ProgressBar
    $bar.Style = 'Marquee'; $bar.MarqueeAnimationSpeed = 30
    $bar.Size = New-Object System.Drawing.Size($w, (& $px 6))
    $bar.Margin = New-Object System.Windows.Forms.Padding(0, (& $px 16), 0, 0)
    $t.Controls.Add($bar)

    $cards = New-Object System.Windows.Forms.FlowLayoutPanel
    $cards.FlowDirection = 'TopDown'; $cards.WrapContents = $false
    $cards.AutoSize = $true; $cards.AutoSizeMode = 'GrowAndShrink'
    $cards.Margin = New-Object System.Windows.Forms.Padding(0, (& $px 16), 0, 0)
    $cards.Visible = $false
    $t.Controls.Add($cards)

    $hint = & $mk 9 'Regular' ([System.Drawing.Color]::FromArgb(140, 140, 140)) 10
    $hint.Text = L 'ui.hint'
    $hint.Visible = $false

    $script:Ui = [pscustomobject]@{ Form = $f; Game = $game; Status = $status; Detail = $detail; Bar = $bar
                                    Cards = $cards; Hint = $hint; Px = $px; W = $w; Shown = $false; CardList = @() }
}

function Update-SyncUI { if ($script:Ui) { [System.Windows.Forms.Application]::DoEvents() } }

function Set-UIForeground {
    $f = $script:Ui.Form; $h = $f.Handle
    [void][HSS.Native]::ShowWindow($h, 5)
    $fg = [HSS.Native]::GetForegroundWindow()
    $t1 = [HSS.Native]::GetWindowThreadProcessId($fg, [IntPtr]::Zero); $t2 = [HSS.Native]::GetCurrentThreadId()
    if ($t1 -and $t1 -ne $t2) { [void][HSS.Native]::AttachThreadInput($t2, $t1, $true) }
    [void][HSS.Native]::BringWindowToTop($h); [void][HSS.Native]::SetForegroundWindow($h); $f.Activate()
    if ($t1 -and $t1 -ne $t2) { [void][HSS.Native]::AttachThreadInput($t2, $t1, $false) }
}

# kind: busy | ok | warn | error | ask
function Set-SyncStatus([string]$status, [string]$detail = '', [string]$kind = 'busy') {
    Write-Log (L 'log.window' ("$status $(if ($detail) { '- ' + ($detail -replace '\r?\n', ' / ') })"))
    if ($NoDialog) { return }
    Initialize-SyncUI
    $u = $script:Ui
    $u.Game.Text = L 'ui.game' $script:CurTitle
    $icon = @{ ok = '✓  '; warn = '⚠  '; error = '✕  '; ask = ''; busy = '' }[$kind]
    $u.Status.Text = $icon + $status
    $u.Status.ForeColor = switch ($kind) {
        'ok'    { [System.Drawing.Color]::FromArgb(20, 130, 60) }
        'warn'  { [System.Drawing.Color]::FromArgb(190, 110, 0) }
        'error' { [System.Drawing.Color]::FromArgb(190, 30, 30) }
        default { [System.Drawing.Color]::FromArgb(30, 30, 30) }
    }
    $u.Detail.Text = $detail
    $u.Detail.Visible = [bool]$detail
    $u.Bar.Visible = ($kind -eq 'busy')
    $u.Cards.Controls.Clear(); $u.Cards.Visible = $false; $u.Hint.Visible = $false
    if (-not $u.Shown) { $u.Form.Show(); $u.Shown = $true; Update-SyncUI; Set-UIForeground }
    Update-SyncUI
    Save-UISnapshot $kind
}

# Tests: when HSS_UI_SNAPSHOT names a folder, save each window state there as PNG
function Save-UISnapshot([string]$tag) {
    if (-not $env:HSS_UI_SNAPSHOT -or -not $script:Ui) { return }
    $f = $script:Ui.Form; Update-SyncUI
    $bmp = New-Object System.Drawing.Bitmap($f.Width, $f.Height)
    $f.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle(0, 0, $f.Width, $f.Height)))
    $script:UiShot = 1 + [int]$script:UiShot
    $bmp.Save((Join-Path $env:HSS_UI_SNAPSHOT ('{0:00}_{1}.png' -f $script:UiShot, $tag)), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
}

function Get-CardOf($ctl) { if ($ctl.Tag -is [System.Windows.Forms.Control]) { return $ctl.Tag } else { return $ctl } }

function Set-CardLook($card, [string]$mode) {
    # mode: normal | hover | focus
    $i = $card.Tag
    $i.Border = if ($mode -eq 'focus') { [System.Drawing.Color]::FromArgb(0, 90, 170) }
                elseif ($i.Primary) { [System.Drawing.Color]::FromArgb(0, 120, 215) }
                else { [System.Drawing.Color]::FromArgb(195, 195, 195) }
    $i.BorderW = & $script:Ui.Px $(if ($mode -eq 'focus') { 3 } elseif ($i.Primary) { 2 } else { 1 })
    $card.BackColor = if ($mode -ne 'normal') { if ($i.Primary) { [System.Drawing.Color]::FromArgb(210, 230, 252) } else { [System.Drawing.Color]::FromArgb(230, 230, 230) } }
                      elseif ($i.Primary) { [System.Drawing.Color]::FromArgb(234, 243, 255) }
                      else { [System.Drawing.Color]::FromArgb(247, 247, 247) }
    $card.Invalidate()
}

# $options: @( @{ id='cloud'; text='Title'; sub='Details'; primary=$true }, ... )  shown top to bottom
# $poll: runs every second; returning a string counts as the choice (e.g. 'ready'). May also update the status.
# Returns the chosen id, or 'timeout'
function Wait-SyncChoice([object[]]$options, [string]$default = '', [int]$timeoutSec = 0, [scriptblock]$poll = $null) {
    $script:UiChoice = $null
    if ($NoDialog) {
        if ($poll) {
            $lim = if ($env:HSS_WAIT_SEC) { [int]$env:HSS_WAIT_SEC } elseif ($timeoutSec) { $timeoutSec } else { 0 }
            for ($i = 0; $i -le $lim; $i++) { $r = & $poll; if ($r) { return $r }; if ($i -lt $lim) { Start-Sleep 1 } }
        }
        $c = if ($env:HSS_TEST_CHOICE) { $env:HSS_TEST_CHOICE } elseif ($default) { $default } else { 'timeout' }
        Write-Log (L 'log.choiceAuto' $c)
        return $c
    }
    $u = $script:Ui; $px = $u.Px
    $u.Cards.Controls.Clear()
    $list = @()
    foreach ($o in $options) {
        $card = New-Object System.Windows.Forms.TableLayoutPanel
        $card.ColumnCount = 1
        $card.AutoSize = $true; $card.AutoSizeMode = 'GrowAndShrink'
        $card.MinimumSize = New-Object System.Drawing.Size($u.W, (& $px 56))
        $card.MaximumSize = New-Object System.Drawing.Size($u.W, 0)
        $card.Padding = New-Object System.Windows.Forms.Padding((& $px 16), (& $px 11), (& $px 16), (& $px 11))
        $card.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, (& $px 10))
        $card.Cursor = [System.Windows.Forms.Cursors]::Hand
        $card.Tag = [pscustomobject]@{ Id = [string]$o.id; Primary = [bool]$o.primary; Border = $null; BorderW = 1 }
        $card.Add_Paint({ param($s, $e)
            $i = $s.Tag; $bw = [Math]::Max(1, [int]$i.BorderW)
            $pen = New-Object System.Drawing.Pen($i.Border, $bw)
            $h = [int][Math]::Floor($bw / 2)
            $e.Graphics.DrawRectangle($pen, $h, $h, $s.Width - $bw, $s.Height - $bw)
            $pen.Dispose() })

        $lw = $u.W - (& $px 32)
        $t1 = New-Object System.Windows.Forms.Label
        $t1.Text = $o.text; $t1.AutoSize = $true; $t1.BackColor = [System.Drawing.Color]::Transparent
        $t1.MaximumSize = New-Object System.Drawing.Size($lw, 0); $t1.MinimumSize = New-Object System.Drawing.Size($lw, 0)
        $t1.Font = New-Object System.Drawing.Font($script:UiFont, 12, [System.Drawing.FontStyle]::Bold)
        $t1.ForeColor = if ($o.primary) { [System.Drawing.Color]::FromArgb(0, 84, 166) } else { [System.Drawing.Color]::FromArgb(40, 40, 40) }
        $t1.Margin = New-Object System.Windows.Forms.Padding(0)
        $t1.Cursor = [System.Windows.Forms.Cursors]::Hand
        $card.Controls.Add($t1)
        $parts = @($card, $t1)
        if ($o.sub) {
            $t2 = New-Object System.Windows.Forms.Label
            $t2.Text = $o.sub; $t2.AutoSize = $true; $t2.BackColor = [System.Drawing.Color]::Transparent
            $t2.MaximumSize = New-Object System.Drawing.Size($lw, 0); $t2.MinimumSize = New-Object System.Drawing.Size($lw, 0)
            $t2.Font = New-Object System.Drawing.Font($script:UiFont, 9.5)
            $t2.ForeColor = [System.Drawing.Color]::FromArgb(90, 90, 90)
            $t2.Margin = New-Object System.Windows.Forms.Padding(0, (& $px 3), 0, 0)
            $t2.Cursor = [System.Windows.Forms.Cursors]::Hand
            $card.Controls.Add($t2); $parts += $t2
        }
        foreach ($c in $parts) {
            if ($c -ne $card) { $c.Tag = $card }   # card Tag = info, label Tag = card
            $c.Add_MouseUp({ param($s, $e) $k = Get-CardOf $s; if ($e.Button -eq 'Left' -and $script:UiArmed) { $script:UiChoice = $k.Tag.Id } })
            $c.Add_MouseEnter({ param($s, $e) $k = Get-CardOf $s; if ($script:UiFocus -ne $k) { Set-CardLook $k 'hover' } })
            $c.Add_MouseLeave({ param($s, $e) $k = Get-CardOf $s; if ($script:UiFocus -ne $k) { Set-CardLook $k 'normal' } })
        }
        Set-CardLook $card 'normal'
        $u.Cards.Controls.Add($card); $list += $card
    }
    $u.CardList = $list
    $u.Cards.Visible = ($list.Count -gt 0); $u.Hint.Visible = ($list.Count -gt 1)
    $u.Form.ActiveControl = $null
    $script:UiArmed = $false; $script:UiFocus = $null
    Update-SyncUI; Set-UIForeground; Save-UISnapshot 'ask'

    # gamepad: focus starts on the recommended (primary) card
    $fi = 0; for ($i = 0; $i -lt $list.Count; $i++) { if ($list[$i].Tag.Primary) { $fi = $i; break } }
    $prevPad = [HSS.Pad]::Buttons(); $padReady = $false
    $sw = [Diagnostics.Stopwatch]::StartNew(); $lastPoll = -1000
    while (-not $script:UiChoice) {
        Update-SyncUI
        if (-not $script:UiArmed -and $sw.ElapsedMilliseconds -ge 1000) { $script:UiArmed = $true }
        if ($script:UiArmed -and $list.Count) {
            $pad = [HSS.Pad]::Buttons()
            if (-not $padReady) { if (($pad -band 0x3003) -eq 0) { $padReady = $true } }   # only after held buttons are released
            else {
                $pressed = $pad -band (-bnot $prevPad)
                if ($pressed -band 0x3) {
                    if ($script:UiFocus) { $fi = [array]::IndexOf($list, $script:UiFocus) + $(if ($pressed -band 1) { -1 } else { 1 }) }
                    $fi = [Math]::Max(0, [Math]::Min($list.Count - 1, $fi))
                    foreach ($c in $list) { Set-CardLook $c 'normal' }
                    $script:UiFocus = $list[$fi]; Set-CardLook $script:UiFocus 'focus'
                }
                if (($pressed -band 0x1000) -and $script:UiFocus) { $script:UiChoice = $script:UiFocus.Tag.Id }
            }
            $prevPad = $pad
        }
        if ($poll -and $sw.ElapsedMilliseconds - $lastPoll -ge 1000) {
            $lastPoll = $sw.ElapsedMilliseconds
            $r = & $poll; if ($r) { $script:UiChoice = $r; break }
        }
        if ($timeoutSec -gt 0 -and $sw.Elapsed.TotalSeconds -ge $timeoutSec) { $script:UiChoice = 'timeout'; break }
        Start-Sleep -Milliseconds 30
    }
    $u.Cards.Controls.Clear(); $u.Cards.Visible = $false; $u.Hint.Visible = $false; Update-SyncUI
    Write-Log (L 'log.choice' $script:UiChoice ([int]$sw.Elapsed.TotalSeconds))
    return $script:UiChoice
}

function Close-SyncWindow([int]$afterMs = 0) {
    if ($NoDialog -or -not $script:Ui) { return }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $afterMs) { Update-SyncUI; Start-Sleep -Milliseconds 30 }
    try { $script:Ui.Form.Close(); $script:Ui.Form.Dispose() } catch {}
    $script:Ui = $null
}
