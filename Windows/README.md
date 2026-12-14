# Windows preview

Native WPF companion to the macOS app, sharing the same Pluto server resources.
This is a development preview, not a Store-certified release.

## Try it

Download the ZIP artifact from the **Windows preview** GitHub Actions workflow,
extract the entire folder, then open `PlutoLauncher.exe`. The .NET runtime is
included. Windows 10 2004 or newer on x64 is required; Windows 11 is recommended.
This unsigned preview may be blocked by SmartScreen or your organization's policy.
The MSIX artifact uses a placeholder publisher identity and is unsigned: it is
for packaging validation, not installation on a colleague's machine.

Existing Julia 1.10–1.x installations are detected. If Julia is missing, choose
**Get Julia from Microsoft Store**, install the official Julia app, then return
and click **Julia setup…**. You can also choose `julia.exe` manually. Pluto setup
runs automatically and preserves notebook paths opened before Julia was ready.
Initial Julia/Pluto downloads can take several minutes.

Use **Open…**, or drag a notebook onto the executable. Subsequent file opens are
forwarded to the existing launcher instance. The MSIX package declares `.jl`
association; users retain control of the default app. Ordinary Julia scripts are
rejected. Closing this preview window stops the server and notebooks.

Controls include Open, Copy link, Interrupt, Stop, current-run progress, and
worker RAM/CPU. CPU includes all threads, with 100% representing one core.
Resource readings update every five seconds while the window is visible and not
minimized; full occlusion by other windows is not detected. Settings include
width, text/code size, cell spacing, margins, two-column layout, and defaults.
Changes apply live without changing notebook files.

## Remaining before Store submission

- Test real first-run Julia installation, GUI layout, second-instance forwarding,
  `.jl` activation, interrupt of a busy notebook, shutdown and resource sampling
  on a fresh Windows 11 PC or VM. CI tests are not a substitute for this.
- Windows font/color pickers and browser selection are not yet ported.
- Complete Microsoft developer identity verification and reserve an available
  app name. Copy the package identity and publisher values from Partner Center.
- Rebuild MSIX with those exact identity fields and provide Store screenshots,
  support information, privacy information, age rating and certification notes.
- Explain `runFullTrust`: launching local Julia worker processes, reading chosen
  notebook files, serving localhost, and measuring child-process resource use.
- Disclose the Julia dependency at the beginning of the Store description.
- Submit for Microsoft review. Approval is not guaranteed.

## Build and package on Windows

Install the .NET 10 SDK and Windows SDK. From the repository root:

```powershell
dotnet run --project Windows/Tests -c Release
dotnet run --project Windows/Tests -c Release -- --integration
dotnet publish Windows/PlutoLauncher -c Release -r win-x64 --self-contained true -o Windows/artifacts/app
./Windows/package.ps1
```

The integration test requires Julia, downloads Pluto into a dedicated launcher
environment, and runs only a temporary synthetic notebook. CI uses Julia 1.11.

For Store packaging, supply values from Partner Center (these are identifiers,
not credentials):

```powershell
./Windows/package.ps1 -IdentityName '<Package/Identity/Name>' -Publisher '<Package/Identity/Publisher>' -PublisherDisplayName '<publisher display name>'
```

The Store signs the submitted MSIX after certification. No private signing key
is included in the repository. The GitHub ZIP remains unsigned.
