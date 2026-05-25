# PyMacLauncher

**PyMacLauncher** is a lightweight, native macOS launcher application written in Swift. It is specifically designed to run Python scripts (`.py` and `.pyw`) silently, without opening any Terminal windows, consoles, or settings dialogs.

---

## 🎯 Main Goal

Running a Python script by double-clicking it in macOS should be as seamless as running any other native application.
If a script executes successfully, no unnecessary UI appears. If an execution error occurs (e.g., a crash with an exception), the application displays a native macOS dialog window with the traceback (from `stderr`), making debugging easy.

---

## ✨ Features

*   **Completely Invisible:** The app runs as a background agent (`LSUIElement`). It has no Dock icon, menu bar, or configuration windows.
*   **Smart Shebang Parsing:** The launcher automatically reads the first line of the script (Shebang) like `#!/usr/bin/env python3` or `#!/usr/local/bin/python` to select the correct Python version.
*   **Smart Fallback:** If a Shebang is missing or points to a non-existent path, the launcher checks standard Python installation paths (Homebrew, python.org installer, system Python):
    *   `/opt/homebrew/bin/python3` (Apple Silicon Homebrew)
    *   `/usr/local/bin/python3` (Intel Homebrew / python.org)
    *   `/usr/bin/python3` (System Python)
    *   `/opt/homebrew/bin/python`
    *   `/usr/local/bin/python`
    *   `/usr/bin/python`
*   **Native Error Handling:** If any error occurs or the script exits with a non-zero status code, an `NSAlert` dialog is shown with the `stderr` traceback. This window is floated on top of other windows to grab attention.
*   **Multitasking:** Supports running multiple scripts simultaneously.
*   **Smart Lifecycle:** The launcher automatically terminates when all the scripts it started have finished executing. It doesn't consume memory or CPU resources in the background.
*   **Localization:** Automatically detects system language and shows setup instructions/error alerts in English or Russian.

---

## 🚀 Installation

Installation can be done with a single command. Open Terminal in the project directory and run:

```bash
./install.sh
```

### What the installer does:
1. Compiles the Swift source code `src/Main.swift` into a native optimized executable using `-O`.
2. Creates the `PyMacLauncher.app` application bundle in your local Applications folder (`~/Applications/`). This is safe and does not require administrator privileges (`sudo`).
3. Registers the application in the macOS Launch Services database using the `lsregister` utility so that Finder instantly recognizes the new file handler.

---

## ⚙️ Setting Up File Associations in macOS Finder

To make `.py` and `.pyw` files open with PyMacLauncher by default on double-click:

1. Open **Finder** and locate any file with a `.py` extension.
2. Press **Cmd + I** (or right-click and choose **Get Info**).
3. Find the **"Open with"** section.
4. Select **PyMacLauncher** from the dropdown menu.
    *(If the app is not in the list, choose "Other...", go to the `Applications` folder in your home directory `~/Applications`, and select PyMacLauncher.app)*.
5. Click the **"Change All..."** button below the dropdown.
6. macOS will ask you to confirm your selection — click **Continue**.
7. **Repeat these steps for `.pyw` files** (if you use them).

---

## 🛠 Development & Project Structure

*   `src/Main.swift` — Core Swift application code. Handles application lifecycle, parses shebangs, runs processes, redirects outputs, and shows alerts.
*   `src/Info.plist` — Configuration file describing the app's type (background agent) and registered file associations (`public.python-script` and `public.python-windowed-script`).
*   `install.sh` — Automatic build and installation script.

---

## 📝 Shebang Examples

PyMacLauncher parses the very first line of your script. You can specify virtual environments or specific Python versions:

*   `#!/opt/homebrew/bin/python3` — Force Homebrew's python3.
*   `#!/usr/bin/env python3` — Look for `python3` in standard system paths.
*   `#!/Users/username/project/venv/bin/python` — Run the script inside a specific virtual environment (`venv`) of your project!

---

## 🇷🇺 Russian Documentation / Русская документация

Русская версия документации доступна в файле [README_RU.md](README_RU.md).
