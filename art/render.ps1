# Renders the HTML drafts to PNGs with Microsoft Edge (no installs needed).
# Run from anywhere:  powershell -File art\render.ps1
$edge = "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
$here = $PSScriptRoot

function Render-Page($name, $width, $height) {
	$page = "file:///" + ((Join-Path $here "$name.html") -replace '\\', '/')
	$out = Join-Path $here "$name.png"
	& $edge --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 `
		--window-size="$width,$height" --virtual-time-budget=2000 --screenshot="$out" $page | Out-Null
	Write-Output "Rendered $out"
}

Render-Page "icon" 512 512
Render-Page "thumbnail" 1920 1080
