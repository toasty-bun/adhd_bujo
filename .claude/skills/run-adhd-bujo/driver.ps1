# adhd_bujo Windows UI driver
#
# Coordinate + screenshot based automation for the adhd_bujo Flutter Windows
# desktop app. Flutter's accessibility/semantics tree does not populate on
# Windows unless a screen reader is active, so this drives the app by
# clicking/typing at known coordinates within the app's client area and
# verifying results via screenshots, rather than by querying a UI
# Automation element tree.
#
# Usage: dot-source this file, then call the functions below.
#   . .\driver.ps1
#   $win = Get-BujoWindow
#   Invoke-BujoScreenshot -Path C:\scratch\shot.png
#   Send-BujoClick -Fx 0.5 -Fy 0.95   # bottom-center, e.g. a nav destination
#   Send-BujoText -Text "Buy milk"
#   Send-BujoKey -Key "{ENTER}"

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

if (-not ("BujoDriverNative" -as [type])) {
  Add-Type @"
using System;
using System.Runtime.InteropServices;

public struct BUJO_RECT { public int Left; public int Top; public int Right; public int Bottom; }
public struct BUJO_POINT { public int X; public int Y; }

public class BujoDriverNative {
    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr hWnd, out BUJO_RECT lpRect);

    [DllImport("user32.dll")]
    public static extern bool GetClientRect(IntPtr hWnd, out BUJO_RECT lpRect);

    [DllImport("user32.dll")]
    public static extern bool ClientToScreen(IntPtr hWnd, ref BUJO_POINT lpPoint);

    [DllImport("user32.dll")]
    public static extern bool SetForegroundWindow(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll")]
    public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

    [DllImport("user32.dll")]
    public static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);

    [DllImport("user32.dll")]
    public static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);

    [DllImport("user32.dll")]
    public static extern bool SetCursorPos(int x, int y);

    [DllImport("user32.dll")]
    public static extern void mouse_event(uint dwFlags, int dx, int dy, uint dwData, UIntPtr dwExtraInfo);
}
"@
}

$script:SW_RESTORE = 9
$script:MOUSEEVENTF_LEFTDOWN = 0x0002
$script:MOUSEEVENTF_LEFTUP = 0x0004
$script:VK_MENU = 0x12
$script:KEYEVENTF_KEYUP = 0x0002
$script:SWP_NOMOVE = 0x0002
$script:SWP_NOSIZE = 0x0001
$script:SWP_SHOWWINDOW = 0x0040

function Get-BujoWindow {
  <#
    Finds the running adhd_bujo.exe window and brings it to the foreground.

    Windows blocks SetForegroundWindow from a background process (like this
    PowerShell automation) unless the caller recently had real keyboard
    input — otherwise it silently no-ops and whatever window actually has
    focus stays on top, which can leave the app partially obscured. A
    synthetic Alt key tap satisfies that check; SetWindowPos to the top of
    the z-order is a belt-and-braces fallback in case focus-stealing
    prevention still blocks true activation.
  #>
  $proc = Get-Process -Name adhd_bujo -ErrorAction Stop
  if ($proc.MainWindowHandle -eq [IntPtr]::Zero) {
    throw "adhd_bujo process found (PID $($proc.Id)) but has no main window handle."
  }
  $hwnd = $proc.MainWindowHandle

  [BujoDriverNative]::ShowWindow($hwnd, $script:SW_RESTORE) | Out-Null

  if ([BujoDriverNative]::GetForegroundWindow() -ne $hwnd) {
    [BujoDriverNative]::keybd_event($script:VK_MENU, 0, 0, [UIntPtr]::Zero)
    [BujoDriverNative]::keybd_event($script:VK_MENU, 0, $script:KEYEVENTF_KEYUP, [UIntPtr]::Zero)
    [BujoDriverNative]::SetForegroundWindow($hwnd) | Out-Null
  }

  $flags = $script:SWP_NOMOVE -bor $script:SWP_NOSIZE -bor $script:SWP_SHOWWINDOW
  [BujoDriverNative]::SetWindowPos($hwnd, [IntPtr]::Zero, 0, 0, 0, 0, $flags) | Out-Null

  Start-Sleep -Milliseconds 200
  return $proc
}

function Get-BujoClientRect {
  <# Returns the app's client area (content, excluding title bar/borders) in screen coordinates. #>
  param([Parameter(Mandatory)]$Process)

  $rect = New-Object BUJO_RECT
  [BujoDriverNative]::GetClientRect($Process.MainWindowHandle, [ref]$rect) | Out-Null

  $topLeft = New-Object BUJO_POINT
  $topLeft.X = 0; $topLeft.Y = 0
  [BujoDriverNative]::ClientToScreen($Process.MainWindowHandle, [ref]$topLeft) | Out-Null

  [PSCustomObject]@{
    Left   = $topLeft.X
    Top    = $topLeft.Y
    Width  = $rect.Right - $rect.Left
    Height = $rect.Bottom - $rect.Top
    Right  = $topLeft.X + ($rect.Right - $rect.Left)
    Bottom = $topLeft.Y + ($rect.Bottom - $rect.Top)
  }
}

function Invoke-BujoScreenshot {
  <#
    Captures the app's client area (default) or the full virtual desktop
    (-FullDesktop) to a PNG file at -Path.
  #>
  param(
    [Parameter(Mandatory)][string]$Path,
    [switch]$FullDesktop
  )

  if ($FullDesktop) {
    $screens = [System.Windows.Forms.Screen]::AllScreens
    $left   = [int](($screens | ForEach-Object {$_.Bounds.Left} | Measure-Object -Minimum).Minimum)
    $top    = [int](($screens | ForEach-Object {$_.Bounds.Top} | Measure-Object -Minimum).Minimum)
    $right  = [int](($screens | ForEach-Object {$_.Bounds.Right} | Measure-Object -Maximum).Maximum)
    $bottom = [int](($screens | ForEach-Object {$_.Bounds.Bottom} | Measure-Object -Maximum).Maximum)
    $width = $right - $left
    $height = $bottom - $top
  } else {
    $proc = Get-Process -Name adhd_bujo -ErrorAction Stop
    $rect = Get-BujoClientRect -Process $proc
    $left = $rect.Left
    $top = $rect.Top
    $width = $rect.Width
    $height = $rect.Height
  }

  $bitmap = [System.Drawing.Bitmap]::new($width, $height)
  $graphic = [System.Drawing.Graphics]::FromImage($bitmap)
  $graphic.CopyFromScreen($left, $top, 0, 0, $bitmap.Size)
  $bitmap.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
  $graphic.Dispose()
  $bitmap.Dispose()
  return $Path
}

function Send-BujoClick {
  <#
    Clicks inside the app's client area. Give either fractional coordinates
    (-Fx/-Fy, 0.0-1.0 relative to the client area) or absolute pixel offsets
    from the client area's top-left (-PixelX/-PixelY).
  #>
  param(
    [double]$Fx,
    [double]$Fy,
    [int]$PixelX = -1,
    [int]$PixelY = -1,
    [int]$SettleMs = 300
  )

  $proc = Get-BujoWindow
  $rect = Get-BujoClientRect -Process $proc

  if ($PixelX -ge 0 -and $PixelY -ge 0) {
    $x = $rect.Left + $PixelX
    $y = $rect.Top + $PixelY
  } else {
    $x = [int]($rect.Left + $Fx * $rect.Width)
    $y = [int]($rect.Top + $Fy * $rect.Height)
  }

  [BujoDriverNative]::SetCursorPos($x, $y) | Out-Null
  Start-Sleep -Milliseconds 50
  [BujoDriverNative]::mouse_event($script:MOUSEEVENTF_LEFTDOWN, 0, 0, 0, [UIntPtr]::Zero)
  Start-Sleep -Milliseconds 50
  [BujoDriverNative]::mouse_event($script:MOUSEEVENTF_LEFTUP, 0, 0, 0, [UIntPtr]::Zero)
  Start-Sleep -Milliseconds $SettleMs
}

function Send-BujoText {
  <# Types literal text via SendKeys into whichever control currently has focus. #>
  param([Parameter(Mandatory)][string]$Text, [int]$SettleMs = 200)

  Get-BujoWindow | Out-Null
  $escaped = $Text -replace '([+^%~(){}])', '{$1}'
  [System.Windows.Forms.SendKeys]::SendWait($escaped)
  Start-Sleep -Milliseconds $SettleMs
}

function Send-BujoKey {
  <# Sends a raw SendKeys key sequence, e.g. "{ENTER}", "{ESC}", "{TAB}". #>
  param([Parameter(Mandatory)][string]$Key, [int]$SettleMs = 300)

  Get-BujoWindow | Out-Null
  [System.Windows.Forms.SendKeys]::SendWait($Key)
  Start-Sleep -Milliseconds $SettleMs
}
