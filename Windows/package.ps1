param(
    [string]$IdentityName = 'Chelate.PlutoLauncher.Preview',
    [string]$Publisher = 'CN=PlutoLauncherPreview',
    [string]$PublisherDisplayName = 'chelate'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$app = Join-Path $PSScriptRoot 'artifacts/app'
if (!(Test-Path "$app/PlutoLauncher.exe")) { throw 'Run dotnet publish first.' }
$stage = Join-Path $PSScriptRoot 'artifacts/msix'
New-Item $stage -ItemType Directory -Force | Out-Null
Copy-Item "$app/*" $stage -Recurse -Force
New-Item "$stage/Assets" -ItemType Directory -Force | Out-Null
Add-Type -AssemblyName System.Drawing
$source = [System.Drawing.Image]::FromFile("$PSScriptRoot/Assets/Pluto.png")
try {
    foreach ($size in @(44, 50, 150)) {
        $image = [System.Drawing.Bitmap]::new($size, $size)
        $graphics = [System.Drawing.Graphics]::FromImage($image)
        $graphics.DrawImage($source, 0, 0, $size, $size)
        $image.Save("$stage/Assets/Logo$size.png", [System.Drawing.Imaging.ImageFormat]::Png)
        $graphics.Dispose(); $image.Dispose()
    }
} finally { $source.Dispose() }
# XML-escape Store identity fields supplied by the publisher.
$name = [System.Security.SecurityElement]::Escape($IdentityName)
$pub = [System.Security.SecurityElement]::Escape($Publisher)
$display = [System.Security.SecurityElement]::Escape($PublisherDisplayName)
@"
<?xml version="1.0" encoding="utf-8"?>
<Package xmlns="http://schemas.microsoft.com/appx/manifest/foundation/windows10" xmlns:uap="http://schemas.microsoft.com/appx/manifest/uap/windows10" xmlns:rescap="http://schemas.microsoft.com/appx/manifest/foundation/windows10/restrictedcapabilities" IgnorableNamespaces="uap rescap">
<Identity Name="$name" Publisher="$pub" Version="0.1.0.0" ProcessorArchitecture="x64" />
<Properties><DisplayName>Pluto Launcher</DisplayName><PublisherDisplayName>$display</PublisherDisplayName><Logo>Assets\Logo50.png</Logo></Properties>
<Dependencies><TargetDeviceFamily Name="Windows.Desktop" MinVersion="10.0.19041.0" MaxVersionTested="10.0.26100.0" /></Dependencies>
<Resources><Resource Language="en-us" /></Resources>
<Applications><Application Id="App" Executable="PlutoLauncher.exe" EntryPoint="Windows.FullTrustApplication">
<uap:VisualElements DisplayName="Pluto Launcher" Description="Manage local Pluto notebooks" BackgroundColor="transparent" Square150x150Logo="Assets\Logo150.png" Square44x44Logo="Assets\Logo44.png" />
<Extensions><uap:Extension Category="windows.fileTypeAssociation"><uap:FileTypeAssociation Name="plutonotebook"><uap:DisplayName>Pluto notebook</uap:DisplayName><uap:SupportedFileTypes><uap:FileType>.jl</uap:FileType></uap:SupportedFileTypes></uap:FileTypeAssociation></uap:Extension></Extensions>
</Application></Applications>
<Capabilities><rescap:Capability Name="runFullTrust" /></Capabilities>
</Package>
"@ | Set-Content "$stage/AppxManifest.xml" -Encoding utf8
$makeappx = Get-ChildItem "${env:ProgramFiles(x86)}/Windows Kits/10/bin/*/x64/makeappx.exe" | Sort-Object FullName -Descending | Select-Object -First 1
if (!$makeappx) { throw 'Install the Windows SDK to package MSIX.' }
& $makeappx.FullName pack /d $stage /p "$PSScriptRoot/artifacts/Pluto-Launcher-preview-x64.msix" /o
if ($LASTEXITCODE) { throw 'MSIX validation failed.' }
Copy-Item "$PSScriptRoot/README.md" "$app/README.txt"
Compress-Archive -Path "$app/*" -DestinationPath "$PSScriptRoot/artifacts/Pluto-Launcher-preview-x64.zip" -Force
