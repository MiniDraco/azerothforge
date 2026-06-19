# 00-install-first-run.ps1
# The complete "Day 1" walkthrough as a script: install -> prereqs -> verify ->
# prove the client round-trip and the DB connection actually work.
# Run each block deliberately; this is a guided checklist, not a fire-and-forget.
#
#   powershell -ExecutionPolicy Bypass -File 00-install-first-run.ps1
#
# Expected end state: every tool reports OK, you have extracted one .blp,
# round-tripped it through .png, and connected to a live MySQL server.

$Kit = "$PSScriptRoot\.."   # adjust to your WoW-ModKit root if you move this file

# 1. Bulk install (winget apps + portable tools into 00-tools/)
powershell -ExecutionPolicy Bypass -File "$Kit\install-toolkit.ps1"

# 2. Background prerequisites the toolkit does NOT cover (DB server, build deps)
powershell -ExecutionPolicy Bypass -File "$Kit\files\00-install-prereqs.ps1"

# 3. Reopen the shell so PATH refreshes, then prove the PATH tools are live:
git --version          # -> git version 2.x
code --version         # -> 1.x + commit hash
node --version         # -> v20.x   (only if you installed Node for Keira3)
mysql --version        # -> mysql  Ver 8.0.x   (proves the SERVER, not just an editor)

# 4. Prove MySQL accepts your credentials (you set the root password during prereqs):
#    -p with no value will PROMPT for the password (do not put it on the command line).
mysql -u root -p -e "SELECT VERSION(); SHOW DATABASES;"
#    Healthy result: prints the version and the default schemas (information_schema, mysql, ...).

# 5. Full tool verification (green OK / red MISSING per tool):
powershell -ExecutionPolicy Bypass -File "$Kit\files\00-install-verify.ps1"

# --- The remaining steps are manual (GUI tools) — do them in order: ----------
Write-Host @"
NOW DO THESE BY HAND (they prove the client pipeline):

A. MPQ Editor -> Options -> Listfiles -> Add  00-tools\listfiles.zip
B. MPQ Editor -> File -> Open  <WoW>\Data\patch-3.MPQ
   Browse to Interface\Icons\  -> right-click INV_Sword_04.blp -> Extract.
C. Drag that .blp onto BLP2PNG  -> a .png appears beside it.
   Recolor it in any image editor, drag it back onto BLP2PNG -> .blp again.
D. wow.export -> Settings -> set WoW install dir -> export one item model to OBJ.
E. Make patch-Z.MPQ (File -> New MPQ), add a dummy file, drop it in <WoW>\Data\,
   launch the client. No crash = the client loads your patches. Pipeline proven.

When A-E all pass and step 5 is all green, you are ready for 01-engine.
"@ -ForegroundColor Cyan
