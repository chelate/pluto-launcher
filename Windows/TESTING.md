# Colleague test checklist

Use synthetic or disposable notebooks for the first pass. This is an unsigned
preview ZIP, not the final Store install. Extract the whole ZIP before opening
`PlutoLauncher.exe`. If organization policy blocks it, report that rather than
changing security settings.

Please report the Windows version, CPU architecture, whether Julia was already
installed, which step failed, and the error text. Avoid including notebook code
or secret session URLs in screenshots.

1. **Fresh setup:** on a machine without Julia, open the launcher. Use **Get Julia
   from Microsoft Store**, install Julia, return and click **Julia setup…**.
   Check that the window remains responsive during setup.
2. **Create:** click **New**, enter `1 + 1` in a cell, and run it. Expect output `2`
   and Ready in the launcher. Save the notebook in a folder whose name includes
   spaces (and, if possible, an accented character).
3. **Open:** close the launcher, then open that file from **Open…**. It should
   appear in the browser and run. Open it a second time; there should still be
   only one session card.
4. **Second launch:** with the launcher running, drag the saved `.jl` file onto
   `PlutoLauncher.exe`. Expect the existing window, not a second server.
5. **Interrupt/stop:** create a disposable notebook with `sleep(60)`. Interrupt
   it while running. Try another run, then Stop. The card should disappear and
   the notebook's Julia worker should exit. Other notebooks should keep running.
6. **Resources:** check RAM and CPU against the notebook worker in Task Manager.
   Minimize the window for 15 seconds, restore it, and check updates resume.
7. **Appearance:** try width 0, margins 0, text/code size and Code | Output in a
   browser window wider than 900 px. Reset defaults. The saved notebook should
   not gain styling cells or change because of these settings.
8. **External edits:** change a saved notebook cell using an editor. Pluto should
   reload it automatically. Use a disposable file to avoid edit conflicts.
9. **Quit:** close the launcher with notebooks open. Check that its Julia server
   and workers disappear. Reopen and confirm setup is reused without installing
   Pluto again.

Do not test MSIX installation yet: the current MSIX uses a placeholder Store
identity and is unsigned. File association and packaged-app behavior must be
retested after identity/signing is configured.
