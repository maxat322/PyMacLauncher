#!/usr/bin/env python3
import time

# Этот скрипт завершается успешно без вывода ошибок.
# При запуске через PyMacLauncher вы не увидите никаких окон или терминалов.
# Он просто запишет файл success.log в ту же папку.

import os

current_dir = os.path.dirname(os.path.abspath(__file__))
log_file = os.path.join(current_dir, "success.log")

with open(log_file, "w") as f:
    f.write(f"Script ran successfully at {time.strftime('%Y-%m-%d %H:%M:%S')}\n")
