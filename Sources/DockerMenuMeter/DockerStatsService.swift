import Foundation

final class DockerStatsService: @unchecked Sendable {
    private let cacheLock = NSLock()
    private var cachedContainerIDs: Set<String> = []
    private var composeProjectCache: [String: String] = [:]

    func loadSnapshot() -> DockerSnapshot {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["docker", "stats", "--no-stream", "--format", "{{json .}}"]

        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return DockerSnapshot(
                generatedAt: Date(),
                containers: [],
                errorMessage: "Could not run Docker. Make sure Docker Desktop is open."
            )
        }

        let output = String(data: outputPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let errorOutput = String(data: errorPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""

        guard process.terminationStatus == 0 else {
            let message = errorOutput.trimmingCharacters(in: .whitespacesAndNewlines)
            return DockerSnapshot(
                generatedAt: Date(),
                containers: [],
                errorMessage: message.isEmpty ? "Docker stats failed." : message
            )
        }

        do {
            let parsedContainers = try DockerStatsParser.parse(output)
            let composeProjects = loadComposeProjects(for: parsedContainers.map(\.id))
            let containers = parsedContainers.map { container in
                container.with(composeProject: composeProjects[container.id])
            }
            return DockerSnapshot(generatedAt: Date(), containers: containers, errorMessage: nil)
        } catch {
            return DockerSnapshot(
                generatedAt: Date(),
                containers: [],
                errorMessage: "Docker returned stats in an unexpected format."
            )
        }
    }

    private func loadComposeProjects(for containerIDs: [String]) -> [String: String] {
        guard !containerIDs.isEmpty else { return [:] }
        let containerIDSet = Set(containerIDs)

        cacheLock.lock()
        if cachedContainerIDs == containerIDSet {
            let cached = composeProjectCache
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [
            "docker",
            "inspect",
            "--format",
            "{{.Id}} {{index .Config.Labels \"com.docker.compose.project\"}}"
        ] + containerIDs

        let outputPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = Pipe()

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return [:]
        }

        guard process.terminationStatus == 0 else { return [:] }

        let output = String(data: outputPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        var projects: [String: String] = [:]

        for line in output.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }

            let fullID = parts[0]
            let project = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)

            guard !project.isEmpty, project != "<no value>" else { continue }

            projects[fullID] = project
            projects[String(fullID.prefix(12))] = project
        }

        cacheLock.lock()
        cachedContainerIDs = containerIDSet
        composeProjectCache = projects
        cacheLock.unlock()

        return projects
    }
}

enum DockerStatsParser {
    struct RawMetric: Decodable {
        let ID: String
        let Name: String
        let CPUPerc: String
        let MemPerc: String
        let MemUsage: String
        let NetIO: String
        let BlockIO: String
        let PIDs: String
    }

    static func parse(_ output: String) throws -> [ContainerMetric] {
        try output
            .split(whereSeparator: \.isNewline)
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .map { line in
                let data = Data(String(line).utf8)
                let raw = try JSONDecoder().decode(RawMetric.self, from: data)
                let memory = parseMemoryUsage(raw.MemUsage)

                return ContainerMetric(
                    id: raw.ID,
                    name: raw.Name,
                    composeProject: nil,
                    cpuPercent: parsePercent(raw.CPUPerc),
                    memoryPercent: parsePercent(raw.MemPerc),
                    memoryUsedBytes: memory.used,
                    memoryLimitBytes: memory.limit,
                    networkIO: raw.NetIO,
                    blockIO: raw.BlockIO,
                    pids: raw.PIDs
                )
            }
    }

    static func parsePercent(_ value: String) -> Double {
        let cleaned = value
            .replacingOccurrences(of: "%", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return Double(cleaned) ?? 0
    }

    static func parseMemoryUsage(_ value: String) -> (used: Double, limit: Double) {
        let parts = value.split(separator: "/", maxSplits: 1).map {
            String($0).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let used = parts.first.map(SizeFormatter.bytes(from:)) ?? 0
        let limit = parts.dropFirst().first.map(SizeFormatter.bytes(from:)) ?? 0
        return (used, limit)
    }
}

enum SizeFormatter {
    static func bytes(from value: String) -> Double {
        let compact = value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")

        let numberPart = compact.prefix { character in
            character.isNumber || character == "."
        }
        let unitPart = compact.dropFirst(numberPart.count).lowercased()

        guard let number = Double(numberPart) else {
            return 0
        }

        let multiplier: Double
        switch unitPart {
        case "b", "":
            multiplier = 1
        case "kb":
            multiplier = 1_000
        case "mb":
            multiplier = 1_000_000
        case "gb":
            multiplier = 1_000_000_000
        case "tb":
            multiplier = 1_000_000_000_000
        case "kib":
            multiplier = 1_024
        case "mib":
            multiplier = 1_048_576
        case "gib":
            multiplier = 1_073_741_824
        case "tib":
            multiplier = 1_099_511_627_776
        default:
            multiplier = 1
        }

        return number * multiplier
    }

    static func short(_ bytes: Double) -> String {
        guard bytes > 0 else { return "0B" }

        let units = ["B", "K", "M", "G", "T"]
        var value = bytes
        var unitIndex = 0

        while value >= 1024, unitIndex < units.count - 1 {
            value /= 1024
            unitIndex += 1
        }

        if unitIndex == 0 {
            return "\(Int(value))\(units[unitIndex])"
        }

        if value >= 10 {
            return "\(Int(value.rounded()))\(units[unitIndex])"
        }

        return String(format: "%.1f%@", value, units[unitIndex])
    }

    static func readable(_ bytes: Double) -> String {
        guard bytes > 0 else { return "0 B" }

        let units = ["B", "KiB", "MiB", "GiB", "TiB"]
        var value = bytes
        var unitIndex = 0

        while value >= 1024, unitIndex < units.count - 1 {
            value /= 1024
            unitIndex += 1
        }

        if unitIndex == 0 {
            return "\(Int(value)) \(units[unitIndex])"
        }

        return String(format: "%.1f %@", value, units[unitIndex])
    }
}
