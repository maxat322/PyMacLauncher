import Cocoa

class AppDelegate: NSObject, NSApplicationDelegate {
    private var activeProcesses = [UUID: Process]()
    private let activeProcessesQueue = DispatchQueue(label: "com.pymaclauncher.processes")
    private var hasOpenedFiles = false
    private var launchedFiles = Set<String>()
    
    private var isRussian: Bool {
        return (Locale.preferredLanguages.first ?? "en").hasPrefix("ru")
    }
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Даем macOS Launch Services немного времени для отправки событий открытия файлов.
        // Если за это время файлы не были открыты, значит приложение запущено пользователем напрямую.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self = self else { return }
            if !self.hasOpenedFiles {
                self.showWelcomeAlert()
                NSApp.terminate(nil)
            }
        }
    }
    
    func application(_ sender: NSApplication, openFile filename: String) -> Bool {
        hasOpenedFiles = true
        if launchedFiles.contains(filename) {
            return true
        }
        launchedFiles.insert(filename)
        runPythonScript(filePath: filename)
        return true
    }
    
    func application(_ sender: NSApplication, openFiles filenames: [String]) {
        hasOpenedFiles = true
        for filename in filenames {
            if !launchedFiles.contains(filename) {
                launchedFiles.insert(filename)
                runPythonScript(filePath: filename)
            }
        }
    }
    
    private func resolvePythonInterpreter(forFile filePath: String) -> String? {
        guard let file = FileHandle(forReadingAtPath: filePath) else {
            return nil
        }
        defer {
            try? file.close()
        }
        
        // Читаем первые 1024 байта, чтобы извлечь shebang
        let data = file.readData(ofLength: 1024)
        guard let content = String(data: data, encoding: .utf8) else {
            return nil
        }
        
        let firstLine = content.components(separatedBy: .newlines).first ?? ""
        var shebangPath: String? = nil
        
        if firstLine.hasPrefix("#!") {
            let shebangContent = firstLine.dropFirst(2).trimmingCharacters(in: .whitespacesAndNewlines)
            if !shebangContent.isEmpty {
                shebangPath = shebangContent
            }
        }
        
        let commonPaths = [
            "/opt/homebrew/bin/python3",
            "/usr/local/bin/python3",
            "/usr/bin/python3",
            "/opt/homebrew/bin/python",
            "/usr/local/bin/python",
            "/usr/bin/python"
        ]
        
        if let shebang = shebangPath {
            // Разбиваем shebang по пробелам, чтобы отделить команду от аргументов
            let parts = shebang.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
            if let firstPart = parts.first {
                if firstPart.hasSuffix("/env") {
                    // Shebang вида `#!/usr/bin/env python3`
                    if parts.count > 1 {
                        let cmd = parts[1]
                        if cmd.contains("python3") || cmd.contains("pythonw3") {
                            for path in commonPaths where path.contains("python3") {
                                if FileManager.default.fileExists(atPath: path) {
                                    return path
                                }
                            }
                        } else if cmd.contains("python") || cmd.contains("pythonw") {
                            for path in commonPaths {
                                if FileManager.default.fileExists(atPath: path) {
                                    return path
                                }
                            }
                        } else {
                            // Если в env указана другая команда с абсолютным путем
                            if cmd.hasPrefix("/") && FileManager.default.fileExists(atPath: cmd) {
                                return cmd
                            }
                        }
                    }
                } else if FileManager.default.fileExists(atPath: firstPart) {
                    // Абсолютный путь из shebang существует
                    return firstPart
                }
            }
        }
        
        // Резервный поиск, если shebang отсутствует или указывает на несуществующий путь
        for path in commonPaths {
            if FileManager.default.fileExists(atPath: path) {
                return path
            }
        }
        
        return nil
    }
    
    private func runPythonScript(filePath: String) {
        guard let pythonPath = resolvePythonInterpreter(forFile: filePath) else {
            let title = isRussian ? "Python-интерпретатор не найден" : "Python Interpreter Not Found"
            let message = isRussian ?
                "Не удалось найти установленный Python для запуска скрипта:\n\(filePath)\n\nБыли проверены следующие стандартные пути:\n- /opt/homebrew/bin/python3\n- /usr/local/bin/python3\n- /usr/bin/python3" :
                "Could not find an installed Python interpreter to run the script:\n\(filePath)\n\nChecked the following standard paths:\n- /opt/homebrew/bin/python3\n- /usr/local/bin/python3\n- /usr/bin/python3"
            showErrorAlert(
                title: title,
                message: message
            )
            checkAndTerminateIfFinished()
            return
        }
        
        let process = Process()
        process.executableURL = URL(fileURLWithPath: pythonPath)
        
        // Флаг `-u` форсирует небуферизованный вывод, что важно для корректного перехвата stdout/stderr
        process.arguments = ["-u", filePath]
        
        let scriptDirectory = URL(fileURLWithPath: filePath).deletingLastPathComponent().path
        process.currentDirectoryURL = URL(fileURLWithPath: scriptDirectory)
        
        // Наследуем и дополняем PATH переменные среды
        var env = ProcessInfo.processInfo.environment
        if let existingPath = env["PATH"] {
            env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + existingPath
        } else {
            env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        }
        process.environment = env
        
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        
        var stdoutData = Data()
        var stderrData = Data()
        let outputQueue = DispatchQueue(label: "com.pymaclauncher.output.\(UUID().uuidString)")
        
        outPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            outputQueue.async {
                stdoutData.append(data)
            }
        }
        
        errPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            outputQueue.async {
                stderrData.append(data)
            }
        }
        
        let processId = UUID()
        activeProcessesQueue.sync {
            activeProcesses[processId] = process
        }
        
        process.terminationHandler = { [weak self] proc in
            // Сбрасываем обработчики чтения для предотвращения утечек памяти
            outPipe.fileHandleForReading.readabilityHandler = nil
            errPipe.fileHandleForReading.readabilityHandler = nil
            
            self?.activeProcessesQueue.sync {
                _ = self?.activeProcesses.removeValue(forKey: processId)
            }
            
            outputQueue.sync {
                let exitCode = proc.terminationStatus
                let stderrStr = String(data: stderrData, encoding: .utf8) ?? ""
                let stdoutStr = String(data: stdoutData, encoding: .utf8) ?? ""
                
                if exitCode != 0 {
                    DispatchQueue.main.async {
                        self?.showScriptErrorAlert(
                            filePath: filePath,
                            exitCode: exitCode,
                            stdout: stdoutStr,
                            stderr: stderrStr
                        )
                    }
                }
            }
            
            DispatchQueue.main.async {
                self?.checkAndTerminateIfFinished()
            }
        }
        
        do {
            try process.run()
        } catch {
            outPipe.fileHandleForReading.readabilityHandler = nil
            errPipe.fileHandleForReading.readabilityHandler = nil
            
            activeProcessesQueue.sync {
                _ = activeProcesses.removeValue(forKey: processId)
            }
            
            let title = isRussian ? "Ошибка запуска" : "Launch Error"
            let message = isRussian ?
                "Не удалось запустить интерпретатор Python по пути '\(pythonPath)' для выполнения '\(filePath)'.\n\nДетали ошибки: \(error.localizedDescription)" :
                "Failed to run the Python interpreter at path '\(pythonPath)' to execute '\(filePath)'.\n\nError details: \(error.localizedDescription)"
            showErrorAlert(
                title: title,
                message: message
            )
            
            checkAndTerminateIfFinished()
        }
    }
    
    private func checkAndTerminateIfFinished() {
        var count = 0
        activeProcessesQueue.sync {
            count = activeProcesses.count
        }
        if count == 0 {
            NSApp.terminate(nil)
        }
    }
    
    private func showScriptErrorAlert(filePath: String, exitCode: Int32, stdout: String, stderr: String) {
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = isRussian ? "Ошибка выполнения Python-скрипта (Код \(exitCode))" : "Python Script Execution Error (Code \(exitCode))"
        
        let fileName = URL(fileURLWithPath: filePath).lastPathComponent
        var info = isRussian ? "Скрипт: \(fileName)\nПуть: \(filePath)\n\n" : "Script: \(fileName)\nPath: \(filePath)\n\n"
        
        let cleanStderr = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanStdout = stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        
        if !cleanStderr.isEmpty {
            info += isRussian ? "Вывод ошибок (stderr):\n\(cleanStderr)" : "Error output (stderr):\n\(cleanStderr)"
        } else if !cleanStdout.isEmpty {
            info += isRussian ? "Стандартный вывод (stdout):\n\(cleanStdout)" : "Standard output (stdout):\n\(cleanStdout)"
        } else {
            info += isRussian ? "Скрипт завершился с ненулевым кодом, но не вывел никакой информации в консоль." : "The script finished with a non-zero exit code but did not output any information to the console."
        }
        
        alert.informativeText = info
        alert.addButton(withTitle: "OK")
        
        alert.window.level = .floating
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
    
    private func showErrorAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        
        alert.window.level = .floating
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
    
    private func showWelcomeAlert() {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "PyMacLauncher"
        
        let ruText = "PyMacLauncher — это легковесное фоновое приложение для тихого запуска Python-скриптов (.py и .pyw) без открытия окон Терминала.\n\nКак использовать:\n1. Кликните правой кнопкой мыши по любому файлу .py или .pyw в Finder.\n2. Выберите пункт меню «Свойства» (Get Info).\n3. В разделе «Открыть в приложении» (Open with) выберите PyMacLauncher.\n4. Нажмите кнопку «Настроить все...» (Change All...), чтобы файлы этого типа всегда открывались через этот лаунчер."
        
        let enText = "PyMacLauncher is a lightweight background application for silently running Python scripts (.py and .pyw) without opening Terminal windows.\n\nHow to use:\n1. Right-click on any .py or .pyw file in Finder.\n2. Choose 'Get Info' from the context menu.\n3. In the 'Open with' section, select PyMacLauncher.\n4. Click the 'Change All...' button so that files of this type always open with this launcher."
        
        alert.informativeText = isRussian ? ruText : enText
        alert.addButton(withTitle: "OK")
        
        alert.window.level = .floating
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}

@main
class NSApplicationMainEntryPoint {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}