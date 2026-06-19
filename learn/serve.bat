@echo off
REM View the course locally. Needs Python (or any static server). Opens in your browser.
cd /d "%~dp0"
echo Course at  http://localhost:8080   (Ctrl+C to stop)
start "" http://localhost:8080
python -m http.server 8080
