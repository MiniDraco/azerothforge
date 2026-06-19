# 00-install-prereqs.ps1
# Installs the BACKGROUND prerequisites the toolkit assumes but does NOT install itself:
#   - A MySQL-compatible database SERVER (the DB editors connect to it, they are not it)
#   - The C++ build prerequisites for a *source* build of AzerothCore/TrinityCore
# Run AFTER install-toolkit.ps1.  Safe to re-run (winget is idempotent).
#
#   powershell -ExecutionPolicy Bypass -File 00-install-prereqs.ps1

Write-Host "== ModKit prerequisites ==" -ForegroundColor Cyan

# --- 1. Database server -------------------------------------------------------
# HeidiSQL / Keira3 are CLIENTS. You still need a server for them to talk to.
# MySQL 8.0 works for both AC and TC. (AzerothCore officially targets MySQL 8.0;
# MariaDB 10.5/10.6 also works for AC. TrinityCore 3.3.5 supports MySQL 5.7/8.0.)
Write-Host "Installing MySQL Server 8.0..." -ForegroundColor Yellow
winget install --id Oracle.MySQL --accept-source-agreements --accept-package-agreements

# Alternatively, MariaDB (uncomment to use instead of MySQL):
# winget install --id MariaDB.Server

# --- 2. Source-build prerequisites (skip if you use Docker) -------------------
# Only needed if you COMPILE a core instead of running the Docker image.
Write-Host "Installing source-build prerequisites (CMake, Git already from toolkit)..." -ForegroundColor Yellow
winget install --id Kitware.CMake --accept-source-agreements --accept-package-agreements

# Visual Studio 2022 Community with the C++ workload.
# The '--add' selects the Desktop C++ workload non-interactively.
Write-Host "Installing Visual Studio 2022 Community (C++ workload)..." -ForegroundColor Yellow
winget install --id Microsoft.VisualStudio.2022.Community --accept-source-agreements --accept-package-agreements `
  --override "--quiet --add Microsoft.VisualStudio.Workload.NativeDesktop --includeRecommended"

# Boost + OpenSSL are also required to compile. Easiest is the prebuilt installers:
#   Boost 1.78+  : https://sourceforge.net/projects/boost/files/boost-binaries/
#   OpenSSL 3.x  : https://slproweb.com/products/Win32OpenSSL.html  (full, 64-bit)
# After install, set the BOOST_ROOT and OPENSSL_ROOT_DIR environment variables
# so CMake can find them. See lesson 01-engine for the exact CMake invocation.
Write-Host @"
Manual steps remaining for a SOURCE build:
  1. Install Boost (x64) and set BOOST_ROOT to its folder.
  2. Install OpenSSL (Win64, full) and set OPENSSL_ROOT_DIR to its folder.
  3. During MySQL setup, choose a root password and KEEP it (you need it in 01-engine).
  4. If you will use Docker instead, you can skip CMake/VS/Boost/OpenSSL entirely.
"@ -ForegroundColor Green
